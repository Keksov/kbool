# kbool launch — task cards for Sonnet 5.5 (effort high)

Companion of [LAUNCH_PLAN.md](LAUNCH_PLAN.md) §3–§4. **An S brief = §0
verbatim + one card verbatim** + the line `SCRATCH=<dir>` (a fresh scratch
dir for this dispatch). Cards marked **draft** are completed by the
supervisor (SV) before dispatch; a ready card has no "TBD".

Card fields: **Goal** · **Read** (the only files needed) · **Write scope**
(the only paths you may create/change) · **Steps** · **Do not** ·
**Acceptance** (commands + expected result; all must hold) · **Stop if**
(→ BLOCKED) · **Timebox**.

---

## §0 — common preamble (paste verbatim into every S brief)

**Project.** kbool is a Free-Pascal-flavoured toolkit for bash (units with
`uses`, classes, ports of FPC classes). Root `C:\projects\kkbot\kbool`
(Git-bash: `/c/projects/kkbot/kbool`), Windows 11. Five git repos: the root
(kbool) and its submodules `kcl`, `kklass`, `kkore`, `ktests`. Two bash
runtimes on this machine: Git-bash 5.2.37 (`C:/bin/Git/usr/bin/bash.exe`,
what the Bash tool runs) and MSYS2 5.3.9 (`C:/bin/msys64/usr/bin/bash.exe`).
Since L0.1 the tree is LF-only (`.gitattributes` `eol=lf`); keep it so.
Check CRs with `git -C R ls-files --eol` (column `w/lf`) or
`tr -cd '\r' < FILE | wc -c` — **not** with `grep -c $'\r'`, which misses CRs
under Git-bash (found 2026-10-21). Python on Windows writes CRLF in text mode:
use `newline='\n'`.

**You execute exactly ONE task card.** Do only what it says. Write only
inside its *Write scope*; a needed change outside it → stop, report BLOCKED.

**You make no design decisions.** If the card does not decide something you
need (a name, a format, a rule, which of two behaviours), stop and report
BLOCKED with the options and their consequences. Never "pick something
reasonable". A card instruction that turns out to be wrong (a command fails,
a path does not exist) is also BLOCKED, not improvised around — unless the
card itself gives the fallback.

**Git.** Never commit, push, tag, stash, reset, checkout, restore, rebase,
clean, amend, or run `gh` commands that write. `git mv` and
`git update-index --chmod` only when the card says so. Other sessions may
have uncommitted work: run `git status --short` in all five repos at the
start and at the end; files dirty at the start that your card does not
name are not yours — never touch or revert them.

**Testing.** The test driver is `ktests/tools/gate.sh`. Before your first
gate read `ktests/docs/GATE_FOR_AGENTS.md` and follow it exactly (calls,
`run_in_background`, reading the `__GATE__` line, hygiene). Never write your
own loops over runtimes or suites. One gate at a time on the machine; no
Windows gate while a lab VM runs.

**Lab VMs.** Only VMs whose name starts with `kb-` and is listed in
`tools/vmlab/vms.conf` (once it exists). Never start, stop, modify, snapshot
or delete any other VM — the owner's "Ubuntu 24.02.2", "OLHCV" and an
`<inaccessible>` entry exist and are off limits. `VBoxManage` is
`"/c/Program Files/Oracle/VirtualBox/VBoxManage.exe"`; it wants Windows
paths (`cygpath -w`). Every VM you start is powered off before you finish.

**Process hygiene.** No `&` job outliving its tool call. Every `timeout` gets
a kill fallback (`timeout -k 30 N …`). A script you write that starts
children traps EXIT/TERM/INT and stops them. Stop only processes you started
(by recorded pid) — **never by a name pattern or regex over the process list**
(L1.2 attempt 2 killed its own tool shells that way; a pattern can just as
well hit another session's work). Record every pid you start at start time.
This includes orphans of your own runs: an orphan you did not record is
REPORTED (pid, cmdline, how it arose) and left for the supervisor — even
when you are sure it is yours (broken twice more in L2.1). At the end list strays in both
runtimes and the running VMs:

```bash
bash ktests/tools/strays.sh list --all
PATH="/c/bin/msys64/usr/bin:$PATH" /c/bin/msys64/usr/bin/bash.exe ktests/tools/strays.sh list --all
"/c/Program Files/Oracle/VirtualBox/VBoxManage.exe" list runningvms
```

Each strays listing must say `strays: none (…)`; no `kb-*` VM may be running.

**Risky probes never on the host.** A probe that may loop or allocate
without bound (awk/engine fuzzing, nan/inf matrices, regex backtracking,
recursion, big generated inputs) runs INSIDE a lab VM under
`ulimit -v 1000000` (≈1 GB) and `timeout -k 5 N`. On the Windows host only
tiny, bounded one-liners under `timeout -k 2 10`. (2026-10-22: a gawk probe
of the math engine grew to ~16 GB on the host and killed the owner's machine.)

**Downloads.** Only from the URLs/hosts the card names, into the folder it
names; verify the checksum the card names before use; never execute a
downloaded file on the host.

**Secrets.** Never print, copy or commit a private key or a password. The lab
key is `~/.ssh/kbool_vmlab` (+ `.pub`).

**Scratch.** Temporary files go to `$SCRATCH` (given in the brief), never
into the tree. Remove what the report does not reference.

**Report** (your final message, English, exactly these headings):

```
STATUS: DONE | PARTIAL | BLOCKED
CARD: <id>
CHANGED: <git status --short of each repo — your files only>
ACCEPTANCE: <each check: the command, its literal output (relevant lines), PASS/FAIL>
DEVIATIONS: <anything done differently from the card, and why — or "none">
BLOCKED ON: <the question, the options, their consequences — or "-">
OPEN: <things noticed outside your scope, not fixed — or "none">
HYGIENE: <the three listings above, literal>
```

Literal command output, not summaries. "Should work" is not evidence.
At the timebox report PARTIAL with what is done and what is left.

---

> The closed cards L0–L2 moved to [archive/LAUNCH_TASKS.md](archive/LAUNCH_TASKS.md) (2026-12-03).

### L*.fix — fix batch template  [S] (filled per batch by O/SV)

```
CARD: L2.6-<n>  (or L3.5-<n>, L4.5-<n>, L5.4-<n>, L8.2-<n>)
Goal: the rows below pass on <targets> and nothing else changes behaviour.
Rows: <paste: vm, suite, file, failing line, repro, cause (from triage)>
Fix rule (decided by triage — apply exactly): <e.g. "replace `stat -c %s F` with
          `wc -c < F` and strip blanks"; "test X assumes C:/ paths: build the path from $TMPDIR">
Write scope: <exact files>
Acceptance:
  - each row's repro passes on its VM (vmlab.sh run, literal output)
  - the suites touched: gate on both Windows runtimes PASS, totals unchanged
  - the suites touched: vmlab.sh gate on each target VM with `-- <suite ids>` PASS
Stop if: a row's fix needs a change outside the write scope, or the rule does
         not fit what you see in the code → BLOCKED with the evidence.
Timebox: <n>
```

---

## L3–L8 — draft cards

These depend on earlier outcomes; SV completes each before dispatch.

- **L3.1 [S] draft** — as L2.4 for kb-alpine and kb-freebsd, each with
  `--snapshot clean` and `--snapshot clean-gnu` → `L3_failures.tsv` (column
  `snapshot` added).
- **L3.4 [S] draft** — call-site list from `tools.tsv` (`class=code`, wrapper
  units) × the helper's API from L3.3; one mechanical replacement rule per
  tool; tests of an absent tool SKIP with the helper's reason.
- **L4.1 [S] draft** — in kb-debian from `clean`: `apt-get install -y build-essential bison`;
  tarballs + `.sig` from `https://ftp.gnu.org/gnu/bash/` (`bash-5.1.16`,
  `bash-5.0.18`… note 5.0/4.4/3.2 need the official patch series from
  `bash-X-patches/` — final list fixed by SV), GNU keyring check with `gpg --verify`;
  `./configure --prefix=/opt/bash-X && make && sudo make install`; 3.2 may need
  `CFLAGS=-std=gnu89`; `bash --version` of each; snapshot `clean-bashes`.
- **L4.2 [S] draft** — `vmlab.sh gate kb-debian --snapshot clean-bashes` with
  `KT_GATE_BASHES=/opt/bash-5.1.16/bin/bash` (vms.conf override via env, to be
  added to vmlab by this card) → `L4_failures.tsv` with a `feature` column
  (from `bashfeatures.tsv`, or `unknown`); `tools/vmlab/checks/guard.sh`:
  for each `/opt/bash-*`, `bash -c 'source ~/kbool/kbool.sh; echo rc=$?'` and
  a unit file sourced directly — expected the two guard lines + rc=2 below
  the floor.
- **L5.0 [S] draft** (DL11) — minimal `.github/workflows/ci.yml` in kbool:
  `on: push` (branch `launch-ci`) + `pull_request` (never `pull_request_target`);
  `permissions: contents: read`; `actions/checkout` with `submodules: recursive`;
  jobs `ubuntu-latest` (system bash) and containers `bash:5.2`, `bash:5.3`
  (Alpine-based: `apk add` the GNU list from `tools/vmlab` apk.sh); each job
  runs gate.sh and uploads `summary.json`; FLAKY/ENV rows do not fail the job;
  actions pinned to a version ≥ 2 weeks old. Write scope: `.github/` only, no
  fixes in library code; validate YAML as in L5.1.
- **L5.1 [S] draft** — extends the L5.0 `ci.yml`; matrix fixed by SV from L2–L4:
  `ubuntu-latest` (system bash) · containers `debian:13`, `fedora:latest`,
  `alpine:latest` (+GNU packages), `ubuntu:26.04` · `macos-latest` (`brew install
  bash coreutils gnu-sed gawk findutils grep` + the netcat choice; plus one step
  running `/bin/bash -c 'source kbool.sh'` expecting the guard) · FreeBSD via
  `vmactions/freebsd-vm` (exact pinned version) · `windows-latest` Git-bash and
  `msys2/setup-msys2`; `actions/checkout` with `submodules: recursive`; each
  job runs gate and uploads `summary.json`; all actions pinned to a version
  ≥ 2 weeks old. Validate: `python -c 'import yaml,sys; yaml.safe_load(open(sys.argv[1]))' .github/workflows/ci.yml` (install PyYAML into `$SCRATCH` venv if absent).
- **L5.6 [S] draft** — `.github/workflows/suite.yml` in kbool with
  `on: workflow_call` (input: submodule name) holding the L5.1 jobs; in each
  submodule repo a thin `ci.yml` (`pull_request` + `push`) that calls it:
  checkout kbool `main` recursive, then that submodule at the PR commit;
  same permissions and pinning rules as L5.0.
- **L5.3 [S] draft** — `gh run list --branch launch-ci`, `gh run view <id> --log-failed`
  → `L5_failures.tsv` (job, step, test file, first fail line); read-only `gh` only.
- **L6.1 [S] draft** — `tools/porting/mdlinks.sh`: every `[..](relative)` and
  `[..](#anchor)` / `(file.md#anchor)` in tracked `*.md` of the five repos is
  checked (file exists; anchor = GitHub slug of a heading in the target);
  output `file:line: broken: <link>`; rc 0/1; tests on a fixture dir.
- **L6.2 [S] draft** — the move list (SV fixes it from `git ls-files`): every
  `PLAN.md`, `*_PLAN.md`, `*_ledger.json`, `REVIEW.md`, `OPTIMIZATION_PLAN.md`,
  `TEST_COVERAGE_NOTES.md`, `kklass/OPTIMIZATION.md`, `kcl/docs/review-2026-09-06/`,
  `ktests/docs/GATE_FOR_AGENTS.md`, `LAUNCH_*.md`, `launch_ledger.json` →
  `<repo>/docs/dev/<same relative dir>/`; precheck `grep -rn` of each moved
  name in `*.sh` (a script that reads one → BLOCKED); `git mv` only; then every
  link fixed until `mdlinks.sh` is clean.
- **L6.3 [S] draft** — the README sections SV lists move verbatim to
  `docs/reference.md`; README keeps a link per moved section; doctest blocks
  still run (the README doctest suite PASS).
- **L6.4 [S] draft** — `numbers.json`: fields and their exact sources (gate
  `summary.json` path, `git rev-list --count`, ledger fields) listed by SV.
- **L6.6 [S] draft** — list of stale strings (`lib/kklass`, …) from a grep SV
  runs; one replacement each.
- **L6.7 [S] draft** — `CHANGELOG.md` per repo from `git log --format='%h %ad %s' --date=short`, grouped by the round/phase prefixes of the subjects; newest first; no invented text.
- **L7.2 / L7.3 / L7.4 [S] draft** — after L7.1 (demo spec), recording script
  (`asciinema rec -c`, `agg`), bench commands and the output table format.
- **L8.1 [S] draft** — literal fresh install: from `clean`, `sync --from-github`,
  then execute only what README says, in its order, with nothing else
  installed; every deviation needed = a row (`step, what README says, what
  happened, what was needed`). No fixes.
- **L8.4 [S] draft** — tag names, release notes source, and the exact
  `git tag -a` / `git push --tags` / `gh release create` lines prepared in a
  file for the owner; executed only after the owner's explicit go, by SV.
