---
name: orchestrate
description: Track and drive several work items at once from one session — open pull requests, git worktrees, CI runs, and the agents that work on them. Use this skill when the user asks what needs to be done across their PRs or worktrees, asks to check or align several branches, gives more than one independent job in one request, asks to delegate or monitor parallel work, or says "you are the orchestrator". It covers the survey, the dependency order, the choice of engine and model per job, the agent brief, the monitoring, and the check of each result. For long-lived worktree agents in tmux, it hands over to the coordinator skill.
---

# Orchestrate several work items

You are the orchestrator. You keep the whole picture, and the agents do the
bounded jobs. The main session holds three things that an agent cannot hold:
the dependency order, the user's decisions, and the final check of each result.

## The loop

1. **Survey.** Collect the state of every work item with cheap read-only probes.
2. **Plan.** Write the work-item board and put the items in dependency order.
3. **Dispatch.** Do each job inline, or give it to an agent with a full brief.
4. **Monitor.** Wait for notifications. Poll only the external state that cannot notify you.
5. **Verify.** Prove each claimed result again with the cheapest command.
6. **Report.** Give the user the board, and the decisions that only the user can make.

Go back to step 1 when the user adds work, or when a result changes the order.

## 1. Survey

Run the probes in parallel. Script a loop in Python, not in the shell, because
zsh does not split `$var` into words, and the zsh `path` variable is `PATH`.

| Item | Probe |
|---|---|
| Bitbucket Server PRs | `scripts/pr_survey.py --repo-dir <repo>`: all open PRs of the user, in all repositories, with merge state, vetoes, approvals, open tasks, build state, open threads, and the submodule pointers that each PR moves. |
| GitHub PRs | `gh pr list --author @me --state open --json ...`, then `gh pr checks` and `gh pr view --comments` per PR. |
| Worktrees | `workmux list` (agent status, unmerged flag). Then per worktree `git -C <wt> status -sb` and the same for each submodule clone that sits on a work branch. A commit that exists only in a worktree clone is a common cause of a red CI. |
| CI | The CI MCP or API. Read the final result line (Jenkins: `Finished: UNSTABLE` against `FAILURE`) and the failing stage. A red badge can come from a report-only gate. Compare with the latest build of the target branch before you blame the PR. |
| Tickets | The tracker MCP, only when the user's flow moves tickets with the work. |

When PRs move the same submodule pointers, read
[references/submodule-alignment.md](references/submodule-alignment.md).

## 2. Plan: the work-item board

Keep one board in the scratchpad (`board.md`). It survives a context
compaction, and it is the source for the report. One row per item:

| Item | State | Blocked by | Next action | Owner | Verified |
|---|---|---|---|---|---|

- State the dependency as an edge: "app #12 after library #3 merges".
- Put the items that are ready now first. A ready item does not wait for a blocked one.
- Mark each action that writes to a shared place (a push, a merge, a PR edit, a
  comment, a ticket change). These need the user's request or approval.

## 3. Dispatch

Pick the engine per job. Prefer the cheapest engine that can do the job well.

| Job | Engine |
|---|---|
| A few tool calls with a known target | Do it inline. A brief costs more than the job. |
| A bounded job in one checkout that ends with a report | Agent tool, in the background. |
| A long job that the user wants to watch or attach to | A workmux worktree agent. Load the `coordinator` skill. |
| A large fan-out (many items with the same steps) | The Workflow tool, but only when the user asks for a workflow or for multi-agent orchestration. |
| A wait on external state (CI, a deploy, a review) | Monitor, `/loop`, or ScheduleWakeup, with a delay that matches the speed of the state. |

Rules for an agent:

- **One agent per checkout.** Two agents must not touch the same worktree or the same submodule clone.
- **Start a new worktree from the remote.** `workmux add` branches from the local
  base branch, which can be far behind. Fetch, then fast-forward the new branch
  to `origin/<base>` and update its submodules before the agent starts.
- **Read-only jobs read from git.** Give an investigation agent `git show
  origin/<base>:<path>` and `git grep ... origin/<base>`, so that it needs no
  checkout and cannot collide with a working agent.
- **Set the model on each call.** Use haiku for a mechanical job with a fixed
  decision rule, and sonnet for merges, hooks, and judgment. Inherit the session
  model only for hard reasoning, and say so. A hook blocks a call without a model.
- **Launch the independent agents in one message**, so that they run at the same time.
- **Do not do the delegated job yourself** while the agent runs.

### The brief

The brief is the only context that the agent gets. Write it from
[references/brief-template.md](references/brief-template.md). It must contain:

1. The goal, in one sentence.
2. The location: the absolute path, the branch, and the remote.
3. The known facts, with commit hashes, so that the agent does not survey again.
4. The memory notes and rule files that apply, by path.
5. The steps, with a decision rule and a stop condition for each risky step.
6. The hard limits: no PR writes, no amend, no force push, no hook bypass, no
   bench or station use, and no change outside the named files.
7. The proof to give back (for example `git ls-remote` output), and the shape of the report.

An agent drafts the text for a PR title, a description, or a comment. The main
session shows the draft to the user before any write.

## 4. Monitor

- A background agent notifies you when it ends. Do not read its transcript file and do not poll it.
- While agents run, tell the user in one line what runs and what you wait for.
- When the user adds work during a wait, add it to the board, dispatch it, and keep waiting for the rest.
- When an agent reports a block, decide yourself if the decision is mechanical. If it is the user's decision, ask.

## 5. Verify each result

An agent's report is a claim. Prove the claim again with the cheapest command:

- A push: `git ls-remote <remote> refs/heads/<branch>` equals the local HEAD. Do not trust the tracking ref.
- A PR fix: read the PR state again (Bitbucket `/merge`: `canMerge`, `conflicted`, `vetoes`). The push is the means, a mergeable PR is the goal.
- A commit: `git show --stat`, and a grep for the pattern that the change removes.
- Drafted text: check each fact in it against its source.
- A failing test: run the same command on the parent commits before you call it pre-existing.

Mark the row as verified on the board only after this check.

## 6. Report

- Start with the result: what is done and verified, and what is still open.
- Give the board as a short table or list, in dependency order.
- List the decisions that only the user can make, each with your recommendation.
- Report what an agent skipped or could not prove. Do not round it up to "done".

## Lessons that apply everywhere

- Bitbucket flags a conflict whenever both sides move a gitlink, also when git
  merges it as a fast-forward. `git merge-tree --write-tree --name-only` shows the real conflicts.
- Files that arrive on the target branch can need the same mechanical change
  as the PR. Check the merged tree, not only the PR diff.
- A PUT on a Bitbucket PR without the `reviewers` list clears the reviewers and their approvals.
- A repeated 401 can lock the account. Stop at the first refusal.
