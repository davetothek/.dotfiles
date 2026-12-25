#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Block private identifiers from this public repo: work project names, internal
# hosts, user IDs, and similar. The patterns are not in the repo, because a
# tracked list would publish the names that it protects. They are in
# $PUBLIC_DENY_LIST (default ~/.secrets/public-deny.txt): one extended regular
# expression per line, matched without case, with '#' comment lines.
#
#   deny-list.sh --staged         added lines and paths of the staged diff, and
#                                 the author and committer identities
#   deny-list.sh --message FILE   the commit message
#
# A commit that must pass anyway: SKIP=public-deny-list,public-deny-list-msg git commit
set -euo pipefail

DENY="${PUBLIC_DENY_LIST:-$HOME/.secrets/public-deny.txt}"

if [[ ! -r "$DENY" ]]; then
  echo "deny-list: $DENY is missing. Create it before you commit to this repo." >&2
  exit 1
fi
patterns=$(grep -v -E '^[[:space:]]*(#|$)' "$DENY" || true)
if [[ -z "$patterns" ]]; then
  echo "deny-list: $DENY has no patterns." >&2
  exit 1
fi

# Text on stdin; $1 names where the text comes from. Returns 1 on a match.
# Each check ends a pipeline and runs in a subshell, so the caller collects
# the status in $found.
check() {
  local hits
  # tr drops control characters, so a hit in a binary file prints safely.
  hits=$(grep -a -n -i -E -f <(printf '%s\n' "$patterns") | tr -d '\000-\010\013-\037' || true)
  if [[ -n "$hits" ]]; then
    printf 'deny-list: private identifier in %s:\n%s\n' "$1" "$hits" >&2
    return 1
  fi
}

found=0

case "${1:-}" in
  --staged)
    git diff --cached --name-only | check "the staged paths" || found=1
    git var GIT_AUTHOR_IDENT | check "the author identity" || found=1
    git var GIT_COMMITTER_IDENT | check "the committer identity" || found=1
    # --text and grep -a include binary files. sed drops the diff header, which
    # ends at the first hunk line.
    while IFS= read -r -d '' f; do
      { git diff --cached -U0 --no-color --text -- "$f" | sed '1,/^@@/d' | grep -a -E '^\+' || true; } \
        | check "$f" || found=1
    done < <(git diff --cached --name-only -z --diff-filter=ACMR)
    ;;
  --message)
    { grep -v '^#' "$2" || true; } | check "the commit message" || found=1
    ;;
  *)
    echo "usage: deny-list.sh --staged | --message FILE" >&2
    exit 2
    ;;
esac

exit "$found"
