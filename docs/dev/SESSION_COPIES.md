# A copy of the repositories for each work session

Since 2027-01-01 (owner's decision): when two sessions write code at the same time, each works in its own copy. In one
shared folder the half-finished work of one session breaks the tests of the other. The reasons and measurements are
in `kcl/docs/dev/fm/SPLIT_PLAN.md`, §3.

The script is [`tools/sessioncopy.sh`](../../tools/sessioncopy.sh). It uses the local folders only, never GitHub.

```bash
bash tools/sessioncopy.sh make sftp      # c:\projects\kkbot\kbool-sftp, branch perf-sftp in all five repositories
bash tools/sessioncopy.sh update sftp    # takes the main folder's new commits into the copy
bash tools/sessioncopy.sh land sftp      # gives the copy's commits to the main folder's local main
```

It works from the main folder and from a copy alike.

## The order of work

1. `make`. It starts from the local `main` of each repository, with commits that kbool does not name yet.
2. Work and commit in the copy, a submodule first, then the bump in its kbool.
3. Before the end: `update`. On a conflict, resolve it in the copy, commit, run `update` again. When a submodule got a
   merge, kbool of the copy needs a bump. When anything new came in, run the tests again.
4. `land`. It refuses, before anything moves, when the main folder has newer commits, when the bump is missing, when the
   copy has a file that was never added to git, or when a file it would change is changed and not committed in the main
   folder. It does not know whether the tests were run.
5. Tell the other sessions that `main` has moved. They run `update` when it suits them.

`land` does not push. GitHub `main` needs the owner's own go, as before.

## Rules

- **Start the session in the main folder** and let it work in the copy by full paths. The memory of Claude Code is kept by
  project folder, so a session started in the copy would probably not see the owner's rules.
- **Not in the copy:** what git ignores. `.claude/settings.local.json`, the announce texts, the `.tmp` folders. Copy by hand
  what the work needs.
- **No `strays_win.ps1 -Stop`** while another session runs: it stops every old test process, whatever the folder. Look at
  the folder in the command line, stop only your own.
- **Your own branch for CI** (`perf-NAME`): a new run on a branch cancels the one before it. GitHub runs 20 jobs at
  once for the account, a stage needs 12, so two stages wait for each other in part.
- **The laptop is one:** one test file at a time in each session, at least 8 GB free before a run, one lab VM for all.
- **Different features.** Sessions that change the same function still meet in a merge.
- **Remove a copy** by hand when its work has landed and no process runs in it.
