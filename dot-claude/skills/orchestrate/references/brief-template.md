# Agent brief template

Copy this skeleton, fill each part, and delete the parts that do not apply.
The agent sees nothing of the conversation. Give it the facts, not your guess.

```text
Goal: <one sentence: the end state, not the activity>.

Location: <absolute path>. Branch <branch>, remote <remote> = <project/repo>.
<Worktree or submodule clone? Say which.>

Read first: <rule files and memory notes, by absolute path>.

Known facts (do not survey again):
- <fact with commit hash or file path>
- <fact>

Steps:
1. <action>.
2. <action>. If <condition>, <action>. Otherwise stop and report.
3. Verify with <command>. Do not trust <weaker evidence>.

Limits:
- Do not write to the PR (no comments, no title or description change, no REST PUT or POST).
- Do not amend, do not force-push, do not bypass hooks (no --no-verify, no SKIP=).
- Change only <named files>. Do not repoint submodules unless a step says so.
- After two failed attempts at the same failure, stop and report.
- Write the full commit and hook output to a file in the scratchpad (`2>&1 | tee <file>`), so that the report can quote each hook result.
- Run the repo's type checker (for example `pyright <file>`) on each new or changed source file before the commit. The hooks do not always run it.

Report back briefly:
- <the proof, for example the ls-remote output>
- <what you changed, with commit hashes and subjects>
- <what you could not do or did not check>
- <drafted PR text, if the job needs it, for the user to approve>
```

## Choose the model

| Job | Model |
|---|---|
| Mechanical, with a fixed decision rule (run tests on two commits, push if X) | haiku |
| A merge, a conflict, hooks, validation, or a judgment call | sonnet |
| Hard reasoning across a large design | inherit the session model, and say so |
