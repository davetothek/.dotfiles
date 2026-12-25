# Submodule alignment across pull requests

Use this when two or more PRs move submodule pointers, or when a super-repo PR
waits for a PR in a submodule repository.

`scripts/pr_survey.py --repo-dir <super-repo>` prints the pointer table. It
gives, for each submodule, the pointer on each PR branch, at the merge base,
and on the target branch. It flags a submodule that more than one PR moves,
and a target that moved after the branch started.

## Questions for each moved pointer

Ask these in each submodule clone (`git -C <path> fetch origin` first).

1. **Is the commit on the remote?** `git -C <sub> ls-remote origin | grep <sha>`.
   When it is not, look in the worktree clones
   (`<repo>/.claude/worktrees/*/<sub-path>`). CI fails at the submodule update
   (exit 128) until somebody pushes it.
2. **Is it on the main line of the submodule?**
   `git -C <sub> merge-base --is-ancestor <sha> origin/<main-or-develop>`.
3. **Is it the feature commit or its merge commit?** Compare the trees:
   `git -C <sub> rev-parse <a>^{tree} <b>^{tree}`. The same tree means the
   same content. Pointing at the merge commit on the main line is the clean
   form, but it does not change the build.
4. **Does it contain the target's pointer?**
   `git -C <sub> merge-base --is-ancestor <target-ptr> <branch-ptr>`.
   When it does not, the merge goes back on the target's submodule work, or
   it conflicts.
5. **Does the target already contain the change?** When the target's pointer
   has the same tree, or descends from the PR's pointer, the PR is redundant.
   Decline it, or keep it only to move to the merge commit.

## Order

- The submodule PR merges first. Then the super-repo PR moves the pointer to
  the merge commit on the submodule's main line.
- Two super-repo PRs move the same pointer: merge the PR with the ancestor
  pointer first. The other PR merges the target in and keeps its own pointer,
  because its pointer descends from the first one.
- Leave a BLOCKER task on the super-repo PR that names the submodule PR. Resolve
  the task when you move the pointer.

## Conflicts

- `git merge-tree --write-tree --name-only <target> <branch>` gives the real
  conflicts. A gitlink that both sides moved shows on Bitbucket as a conflict
  even when git merges it.
- To resolve a gitlink conflict, check out the chosen commit in the submodule,
  then `git add <sub-path>`. Do not run a bare `git submodule update`, because it
  detaches each submodule that sits on a work branch.
