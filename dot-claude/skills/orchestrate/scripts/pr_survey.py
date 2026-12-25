#!/usr/bin/env python3
"""Survey open Bitbucket Server pull requests and their submodule pointers.

The script lists the open pull requests of the authenticated user across all
repositories. For each pull request it prints the merge state, the vetoes, the
approvals, the open tasks, the build state of the head commit, and the
changed submodule pointers.

With --repo-dir it also compares, for each pull request of that repository,
the submodule pointers of the branch with the merge base and with the target
branch. Two pull requests that move the same pointer then show side by side.

The credential comes from `git credential fill`. The script never prints it.
"""

import argparse
import base64
import json
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from collections import defaultdict


def git(*args, cwd=None, check=True):
    """Run git and return stripped stdout, or None when check is False and git fails."""
    proc = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)
    if proc.returncode != 0:
        if check:
            sys.exit(f"git {' '.join(args)} failed: {proc.stderr.strip()}")
        return None
    return proc.stdout.strip()


def host_and_context(remote_url):
    """Return (host, context path) from an HTTPS remote such as https://host/bitbucket/scm/key/slug.git."""
    parsed = urllib.parse.urlparse(remote_url)
    match = re.match(r"(.*)/scm/[^/]+/[^/]+?(\.git)?$", parsed.path)
    if parsed.scheme != "https" or not match:
        sys.exit(f"cannot derive the Bitbucket address from {remote_url}. Pass --host and --context.")
    return parsed.hostname, match.group(1)


class Bitbucket:
    def __init__(self, host, context):
        self.base = f"https://{host}{context}/rest"
        cred = subprocess.run(
            ["git", "credential", "fill"],
            input=f"protocol=https\nhost={host}\n\n",
            capture_output=True,
            text=True,
        ).stdout
        fields = dict(line.split("=", 1) for line in cred.splitlines() if "=" in line)
        if "username" not in fields or "password" not in fields:
            sys.exit("git credential fill gave no username and password.")
        token = base64.b64encode(f"{fields['username']}:{fields['password']}".encode()).decode()
        self.headers = {"Authorization": f"Basic {token}", "Accept": "application/json"}

    def get(self, path, attempts=2):
        request = urllib.request.Request(self.base + path, headers=self.headers)
        last_error = None
        for _ in range(attempts):
            try:
                with urllib.request.urlopen(request, timeout=60) as reply:
                    return json.load(reply)
            except urllib.error.HTTPError as error:
                # A repeated 401 can lock the account, so stop at the first refusal.
                if error.code in (401, 403):
                    sys.exit(f"Bitbucket refused the credential ({error.code}). Do not retry.")
                raise
            except (urllib.error.URLError, TimeoutError) as error:
                # A read can time out while the server computes a merge state. A GET is safe to send again.
                last_error = error
        sys.exit(f"Bitbucket did not answer {path} after {attempts} attempts: {last_error}")

    def pages(self, path):
        start = 0
        sep = "&" if "?" in path else "?"
        while True:
            data = self.get(f"{path}{sep}start={start}")
            yield from data.get("values", [])
            if data.get("isLastPage", True):
                return
            start = data["nextPageStart"]


def survey(bb):
    rows = []
    for pr in bb.pages("/api/1.0/dashboard/pull-requests?role=AUTHOR&state=OPEN&limit=100"):
        repo = pr["toRef"]["repository"]
        key, slug, number = repo["project"]["key"], repo["slug"], pr["id"]
        path = f"/api/1.0/projects/{key}/repos/{slug}/pull-requests/{number}"
        merge = bb.get(path + "/merge")
        changes = list(bb.pages(path + "/changes?limit=500"))
        activities = list(bb.pages(path + "/activities?limit=100"))
        head = pr["fromRef"]["latestCommit"]
        try:
            builds = bb.get(f"/build-status/1.0/commits/{head}").get("values", [])
        except urllib.error.HTTPError:
            builds = []
        threads = []
        for act in activities:
            if act["action"] != "COMMENTED":
                continue
            comment = act["comment"]
            replies = comment.get("comments", [])
            last = replies[-1]["author"]["displayName"] if replies else comment["author"]["displayName"]
            threads.append(
                {
                    "severity": comment.get("severity"),
                    "state": comment.get("state"),
                    "author": comment["author"]["displayName"],
                    "last_reply_by": last,
                    "replies": len(replies),
                    "text": " ".join(comment["text"].split())[:200],
                }
            )
        rows.append(
            {
                "repo": f"{key}/{slug}",
                "id": number,
                "title": pr["title"],
                "from": pr["fromRef"]["displayId"],
                "to": pr["toRef"]["displayId"],
                "head": head[:10],
                "can_merge": merge.get("canMerge"),
                "conflicted": merge.get("conflicted"),
                "vetoes": [v["summaryMessage"] for v in merge.get("vetoes", [])],
                "approved_by": [r["user"]["displayName"] for r in pr["reviewers"] if r["status"] == "APPROVED"],
                "needs_work_by": [r["user"]["displayName"] for r in pr["reviewers"] if r["status"] == "NEEDS_WORK"],
                "open_tasks": pr.get("properties", {}).get("openTaskCount", 0),
                "builds": [{"state": b.get("state"), "url": b.get("url")} for b in builds],
                "submodules_changed": [c["path"]["toString"] for c in changes if c.get("nodeType") == "SUBMODULE"],
                "files_changed": sum(1 for c in changes if c.get("nodeType") != "SUBMODULE"),
                "threads": threads,
            }
        )
    return rows


def gitlinks(repo_dir, base, branch):
    """Return {submodule path: new commit} for the gitlinks that branch moves from base."""
    out = git("diff", "--raw", "--no-abbrev", base, branch, cwd=repo_dir) or ""
    moved = {}
    for line in out.splitlines():
        meta, _, sub_path = line.partition("\t")
        fields = meta.split()
        if len(fields) >= 4 and (fields[0] == ":160000" or fields[1] == "160000"):
            moved[sub_path] = fields[3]
    return moved


def pointer_of(repo_dir, rev, sub_path):
    return git("rev-parse", f"{rev}:{sub_path}", cwd=repo_dir, check=False)


def merge_conflicts(repo_dir, target, branch):
    """Return the paths that conflict when branch merges into target, from git merge-tree."""
    proc = subprocess.run(
        ["git", "merge-tree", "--write-tree", "--name-only", target, branch],
        cwd=repo_dir,
        capture_output=True,
        text=True,
    )
    if proc.returncode == 0:
        return []
    # The first line is the tree ID. The conflicted paths follow, up to an empty line.
    return proc.stdout.split("\n\n", 1)[0].splitlines()[1:]


def align(rows, repo_dir, remote):
    """Add a pointer table for the pull requests of the repository at repo_dir."""
    url = git("remote", "get-url", remote, cwd=repo_dir) or ""
    match = re.search(r"/scm/([^/]+)/([^/]+?)(\.git)?$", url)
    if not match:
        return {}
    repo_id = f"{match.group(1)}/{match.group(2)}".upper()
    mine = [r for r in rows if r["repo"].upper() == repo_id]
    if not mine:
        return {}
    refs = sorted({r["from"] for r in mine} | {r["to"] for r in mine})
    git("fetch", "--quiet", remote, *refs, cwd=repo_dir)
    by_path = defaultdict(list)
    for row in mine:
        branch, target = f"{remote}/{row['from']}", f"{remote}/{row['to']}"
        base = git("merge-base", target, branch, cwd=repo_dir) or ""
        row["behind_target"] = int(git("rev-list", "--count", f"{base}..{target}", cwd=repo_dir) or 0)
        row["local_conflicts"] = merge_conflicts(repo_dir, target, branch)
        for sub_path, new in gitlinks(repo_dir, base, branch).items():
            by_path[sub_path].append(
                {
                    "pr": row["id"],
                    "branch": new[:10],
                    "base": (pointer_of(repo_dir, base, sub_path) or "-")[:10],
                    "target": (pointer_of(repo_dir, target, sub_path) or "-")[:10],
                }
            )
    return dict(by_path)


def render(rows, pointers):
    for r in rows:
        state = "MERGEABLE" if r["can_merge"] else ("CONFLICT" if r["conflicted"] else "BLOCKED")
        print(f"\n{r['repo']} #{r['id']}  [{state}]  {r['title']}")
        print(f"  {r['from']} -> {r['to']}  head {r['head']}", end="")
        if "behind_target" in r:
            print(f"  target ahead by {r['behind_target']}", end="")
        print()
        if r["vetoes"]:
            print(f"  vetoes: {'; '.join(r['vetoes'])}")
        print(f"  approved: {', '.join(r['approved_by']) or '-'}   open tasks: {r['open_tasks']}")
        if r["needs_work_by"]:
            print(f"  needs work: {', '.join(r['needs_work_by'])}")
        for b in r["builds"][:2]:
            print(f"  build: {b['state']}  {b['url']}")
        if r["submodules_changed"]:
            print(f"  submodules: {', '.join(r['submodules_changed'])}")
        if r.get("local_conflicts"):
            print(f"  local merge conflicts: {', '.join(r['local_conflicts'])}")
        elif r["conflicted"] and r.get("local_conflicts") == []:
            print("  local merge is clean: Bitbucket flags a gitlink that both sides moved")
        for t in r["threads"]:
            if t["state"] == "OPEN":
                print(f"  thread {t['severity']} by {t['author']} (last: {t['last_reply_by']}): {t['text']}")
    if pointers:
        print("\nSubmodule pointers (branch / merge base / target):")
        for sub_path, entries in sorted(pointers.items()):
            flag = "  <-- moved by more than one PR" if len(entries) > 1 else ""
            print(f"  {sub_path}{flag}")
            for e in entries:
                drift = "  target moved since base" if e["target"] != e["base"] else ""
                print(f"    #{e['pr']}: {e['branch']} / {e['base']} / {e['target']}{drift}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--repo-dir", default=".", help="git checkout whose remote gives the address and the pointer table")
    parser.add_argument("--remote", default="origin")
    parser.add_argument("--host", help="Bitbucket host, if the remote cannot give it")
    parser.add_argument("--context", default=None, help="Bitbucket context path, for example /bitbucket")
    parser.add_argument("--json", action="store_true", help="print JSON instead of text")
    args = parser.parse_args()

    if args.host:
        host, context = args.host, args.context or ""
    else:
        host, context = host_and_context(git("remote", "get-url", args.remote, cwd=args.repo_dir) or "")
        if args.context is not None:
            context = args.context

    rows = survey(Bitbucket(host, context))
    pointers = align(rows, args.repo_dir, args.remote)
    if args.json:
        print(json.dumps({"pull_requests": rows, "pointers": pointers}, indent=2))
    else:
        render(rows, pointers)


if __name__ == "__main__":
    main()
