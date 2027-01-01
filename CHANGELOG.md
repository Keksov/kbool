# Changelog — kbool

kbool is a Free Pascal flavoured toolkit for bash: units with `uses`, classes
with dot notation, and ports of FPC/Delphi classes. This repository is the
umbrella: `kbool.sh` (the entry point), the master test runner, the lab and
portability tooling, CI, and the four submodules. This file groups the whole history by phase, newest first, and tells the
cross-repo story. Each component has its own changelog:

* kcl (the class library): <https://github.com/Keksov/kcl/blob/main/CHANGELOG.md>
* kklass (the object system): <https://github.com/Keksov/kklass/blob/main/CHANGELOG.md>
* kkore (the system units): <https://github.com/Keksov/kkore/blob/main/CHANGELOG.md>
* ktests (the test framework and gate): <https://github.com/Keksov/ktests/blob/main/CHANGELOG.md>

Phase names such as "launch L5.4" refer to
[docs/dev/LAUNCH_PLAN.md](docs/dev/LAUNCH_PLAN.md). Commit hashes in parentheses
point at the change for readers who want the diff.

## Unreleased

### ktests: a hung start of a test file (2027-01-01)

* On Git-bash a fresh bash sometimes hangs before its first command, and the whole suite stood
  until the gate's time limit. The runner now ends such a shell after 60 s and starts the file
  once more; a second hang is a failure with its reason. A file that has begun is never stopped
  or repeated. The gate's table and the CI summary name the file (`hung start: NAME`).

### CI: no second run for a tested commit (2027-01-01)

* A push to `main` of a commit on which a whole manual run of `ci.yml` is green already ends in
  about a minute and links to that run in its summary. In any doubt it tests everything, as
  before. Pull requests and manual runs are as before.

### CI: long rows in parts (2026-12-31)

* A manual run of at most five rows splits a long row into two to four jobs, by measured
  times; `kcl/fv.fm` is cut by its test files. A last job, `parts`, checks that every suite and
  test file ran exactly once. `rows=stage` names the four rows a stage of the work closes on.
  The whole run (push, pull request, no inputs) is as before.
* More time for the rows: Windows 180 minutes a job and 3000 s a suite, Linux 120 and 2100.

### CI: a run on chosen rows (2026-12-29)

* A manual run of `ci.yml` has an input `rows` beside `suites`: `quick` (five rows), a
  platform or row names; empty = all, an unknown name is a red run. Such a run is marked
  PARTIAL in its title, job names and summaries. The rows are a table in `.github/ci/rows.sh`.
* A push to `main` of a submodule no longer runs the matrix there: kbool's own push tests the
  same commits. Pull requests to the submodules keep their CI.

### kfm, a two-panel file manager (2026-12-14 .. 2026-12-25)

* **`bin/kfm`**: a file manager in the style of Midnight Commander on the `fv.*`
  units: two panels, a command line, view and edit, copy, move and delete with
  progress, cancel and conflicts, a menu and kept settings. The manual is
  [kcl/fv.fm/README.md](kcl/fv.fm/README.md); the unit changes it needed are in
  the [kcl changelog](https://github.com/Keksov/kcl/blob/main/CHANGELOG.md).
* **Bench**: `tools/bench` has a suite `kfm` (start, keys, big folders, copies,
  idle), [tools/bench/README.md](tools/bench/README.md).
* **`kproc`**, a new kkore unit for processes by pid; fv.video, kfm and tpipe stand on it. kklass's compiled caches
  are rebuilt once (format 8).
* **New kcl units out of kfm**, for any script: `tjob` (external tools one after the other in the background, with a
  staging folder, progress and cancel), `ttreecmp` (is the copy of a tree whole), `tformat` (numbers for people);
  tpath and tdirectory took the rest.
* **CI**: the gate's time limit of a suite is 1500 s, 2100 s on the Windows rows
  (it was 900 s).

## 0.2.0 — 2026-12-14

kbool 0.2.0 brings a text user interface to bash: kcl's `fv.*` units port Free
Vision's windows, dialogs and menus, `bin/fvdlg` shows whiptail- and
dialog-compatible dialogs, and `bin/fvserve` lets a program in any language drive
dialogs over a pipe. kkore's load images (`kk.image`) start a script with many
units in about a fifth of the time. It is 0.2.0, not 0.1.2, because some
behaviour changed: a kklass `func` answers by one rule, and load images build
classes at their first use by default.

### Changes you may notice

* **A kklass `func` answers by one rule**: with what `RESULT` holds when its body
  ends, however it ends. A body that ends in `cond && action` now fails when
  `cond` is false, and more bodies print inside `$( )`. The full list is in the
  [kklass changelog](https://github.com/Keksov/kklass/blob/main/CHANGELOG.md).
  kklass's compiled caches are rebuilt once (format 7).
* **Load images are lazy by default**: a start through `kk.image` builds a class at
  its first use. A script that reads a class's tables before any call of it needs
  `kk.lazy --eager CLASS` in the class's unit, or `KBOOL_IMAGE_LAZY=off`. Scripts
  that use `kk.uses` see no change.
* **Images are written once again after the upgrade**: `kbool.sh` now sets
  `KBOOL_VERSION` (0.2.0), and images are keyed on it. The first start of each
  script that uses `kk.image` (`fvdlg`, `fvserve`) after an upgrade is a normal
  load. A variable of that name set by a script before it sources `kbool.sh` is
  replaced and not exported.
* **ktests can fail a test file it passed before**: on bash 5.1 and 5.2, a file
  that died of a bash error right after a line ending in a Latin-1 byte passed
  with one test less; it now fails.

### A text user interface (2026-11-09 .. 2026-12-10)

* **kcl's `fv.*` units** (13 new units): the terminal (keys, mouse, a screen
  buffer with 256 colours and wide characters), Free Vision's views, windows,
  scroll bars and lists, the application and desktop, the status line and menus,
  and the dialog widgets (buttons, labels, check boxes, radio buttons, input
  lines with history, list boxes, message boxes). They run on every CI row,
  including Git-bash, MSYS2 and Cygwin. Details are in the
  [kcl changelog](https://github.com/Keksov/kcl/blob/main/CHANGELOG.md).
* **`bin/fvdlg`**: whiptail- and dialog-compatible dialogs (`--msgbox`,
  `--yesno`, `--inputbox`, `--passwordbox`, `--menu`, `--checklist`,
  `--radiolist`, `--gauge`, `--textbox`, `--infobox`) with their exit codes. A
  msgbox shows its first frame 0.15 s after launch on CI Linux, 0.26–0.31 s on
  the Windows runtimes ([kcl/fv.dlg/README.md](kcl/fv.dlg/README.md)).
* **`bin/fvserve`**: a UI server. A client writes TAB-separated commands to its
  stdin (build a form, run a dialog, set a menu bar) and reads events from its
  stdout. Clients for bash and python are in
  [kcl/fv.serve/examples/](kcl/fv.serve/README.md#clients).
* Both commands check for bash 5.1 in POSIX syntax (an old bash or `sh` gets one
  line and exit 255) and refuse with 255 when there is no terminal, before
  loading anything.

### Load images (2026-11-24 .. 2026-12-14)

* **`kk.image UNIT...`** (kkore) loads the same units as `kk.uses` and saves what
  the load did; later starts source that saved state and run the units' settings
  hooks (`kk.settings`) again. A start of `fv.dlg` takes 0.13–0.15 s instead of
  about 0.6 s on CI Linux. `--background` writes the image in a short-lived
  background process, so the first start is not slower. `KBOOL_IMAGE=off` turns
  images off. Details are in the
  [kkore changelog](https://github.com/Keksov/kkore/blob/main/CHANGELOG.md).
* **Lazy classes** (format v2, the default since 2026-12-12): classes are built at
  their first use. The CI bench showed a `fvdlg --msgbox` start at 0.89–0.94 of
  the time of an image without lazy classes, and an `fvserve` start at about 0.80.

### Reads on bash 5.1 and 5.2, and a readonly `LC_ALL` (2026-12-06 .. 2026-12-11)

On bash 5.1 and 5.2 in a UTF-8 locale, `read` joins a line that ends in a lone
UTF-8 lead byte (a Latin-1 `é`, for example) with the next line; on the last
line it keeps the newline. Bash 5.3 is not affected. Every `read` in kbool was
checked, and a lint test in each repository flags a new unsafe one:

* **kklass**: `.kkp` translation, `loadObjects` and `fromString` no longer lose
  or merge a record holding such a byte.
* **kcl**: `TIniFile` and `TPipe` read such lines correctly; the timed reads of
  `THttpServer` and the `fv.*` units no longer lose a newline under load.
* **ktests**: the false PASS above, and no more hang of the runner on a test
  output of 65,536 to 65,663 bytes on Git-bash, MSYS2 and Cygwin.
* **A readonly `LC_ALL`**: assigning to it ends a `set -e` shell, even through an
  `LC_ALL=C cmd` prefix. No part of kbool assigns `LC_ALL` when it is readonly
  any more; under a readonly `LC_ALL` other than `C` or `POSIX`, `kk.image` is a
  plain `kk.uses`.

### Faster kcl units (2026-12-04)

* `TArray.sort` is 2 to 2.8 times faster on large arrays; `TFile`'s whole-file
  reads on Git-bash and MSYS2 with bash 5.3 take 57 ms instead of 1280 for 1 MB.

### Tools and CI (2026-11-09 .. 2026-12-14)

* **`tools/termcheck/`** records what a terminal sends for about a hundred keys
  and mouse actions, to check the key tables
  ([tools/termcheck/README.md](tools/termcheck/README.md)).
* **`tools/unicode/`** and **`tools/kbdlayout/`** generate `fv.unicode`'s width
  table (Unicode 16.0.0, glibc's rules) and `fv.keyboard`'s keyboard-layout
  tables (from xkeyboard-config).
* **`tools/bench/`** gained suites for the `fv.*` views, `fvdlg`, `fvserve`, load
  images and `TPipe` ([tools/bench/README.md](tools/bench/README.md)).
* **CI**: a manual run can pick the gate suites (a partial run is labelled
  PARTIAL); every row logs its bash's read behaviour and its python.
* **Releasing**: `CONTRIBUTING.md` says how a release bumps `KBOOL_VERSION` with
  this file's heading; kkore's test 020 fails while the two differ.

## 0.1.1 — 2026-11-08

### Faster method calls (2026-11-08, kklass round K)

* **kklass method calls are about 1.8 times faster and `inherited` about 2.2
  times** on every platform CI covers; property reads and `new`/`delete` are
  unchanged. A call takes 61 µs instead of 103 on Debian (bash 5.2) and 105 µs
  instead of 183 on Git-bash. What changed and what code can notice is in the
  [kklass changelog](https://github.com/Keksov/kklass/blob/main/CHANGELOG.md).
* `tools/bench/` measures kklass call paths: each case in a fresh process, two or
  more kbool trees with different kklass commits measured interleaved, a Markdown
  report with medians and ratios ([tools/bench/README.md](tools/bench/README.md)).
  `.github/workflows/bench.yml` runs it on 11 rows: Linux with bash 5.1, 5.2 and
  5.3 (musl and glibc), macOS, and Windows Git-bash, MSYS2 and Cygwin (c0b9ac0).

### CI on 15 platforms (2026-11-01 .. 2026-11-04)

* **Ubuntu 22.04**: bash 5.1.16 on glibc; the 5.1 floor was covered only on musl
  before (5bdc031).
* **Windows (Cygwin)**: the Cygwin runtime itself with its bash 5.2.21; the two
  other Windows rows run MSYS2, a fork of it. The first run found two kcl bugs and
  three test assumptions, all fixed (a6301e3).
* **ShellCheck guard**: a CI job runs ShellCheck 0.11.0 with only the checks that
  report nothing on today's tree, so a finding is new code bringing back a known
  bug pattern (5eb6ddd).

## 0.1.0 — 2026-11-01

### Documentation (2026-10-22 .. 2026-10-31, launch L6)

* README rewritten as the front door: the Pascal DSL first, requirements,
  platforms, the portability layer, a comparison with other projects and how
  kbool is built; the reference part moved to [docs/reference.md](docs/reference.md)
  (bbfc86d, 2306958).
* Internal plans, ledgers and reviews moved to `docs/dev/` in every repository
  ([docs/dev/README.md](docs/dev/README.md)) (56180c6).
* `tools/porting/mdlinks.sh` checks markdown links and anchors (bcdaf0f);
  `numbers.sh` produces the project's numbers as data (14ae044).

### CI on 13 platforms (2026-10-29 .. 2026-10-30, launch L5)

* **CI**: every push to `main` runs the full test suite on 13 rows: Linux (host
  Ubuntu, Ubuntu 24.04, Debian 13, Fedora 44, Alpine with bash 5.1, 5.2 and 5.3),
  macOS (BSD tools and GNU tools with Homebrew bash), FreeBSD 15.1 (clean and with
  GNU tools) and Windows (Git-bash and MSYS2). One verdict script reads all rows
  ([.github/workflows/ci.yml](.github/workflows/ci.yml)).
* The first runs failed on 5 rows with 72 failing cases in 14 causes; they were fixed
  in the components and the matrix was green twice in a row on all 13 rows
  (cf02408). The fixes include: bounded FIFO waits on macOS, a word-edge rewrite for
  regexes where the C library lacks `\b`, session ids and pipe identity on macOS,
  suspend handling on Windows runners, a start probe that cannot kill its caller.
* The CI workflow is reusable (`workflow_call`): each submodule has a workflow that
  runs this matrix with its own commit (9e894d7).
* README: CI badge, tested bash versions and platforms; `CONTRIBUTING.md` in all five
  repositories; `diag.yml`, a manual read-only diagnostics workflow.

### Minimum bash is 5.1 (2026-10-29 .. 2026-10-30, launch L4)

* kbool was measured on bash 5.1.16, 5.0.18 and 4.4.23 (built from signed GNU
  sources in a lab VM) and its guard on 3.2 to 5.2. The cost report named three
  causes for 5.1 incompatibility and a ten-line prototype passed the full suite on
  5.1.16 and 5.2.37.
* **The minimum bash is 5.1** (was 5.2): `kbool.sh` refuses non-bash, POSIX-mode
  bash and bash older than 5.1 with rc 2; fixes landed in kcl, kklass, kkore and
  ktests, with static checks that keep 5.1 hazards out (2b0ad7f).
* The lab driver's gate honours `KT_GATE_BASHES`, and phases touching the core run a
  5.1 "bash-floor" gate (efa12ee).

### Alpine, FreeBSD and the GNU-tool policy (2026-10-26 .. 2026-10-29, launch L3)

* Gate runs on Alpine (musl, busybox) and FreeBSD, each with and without GNU tools
  installed (240 failing rows), triaged into 14 clusters and nine fix batches.
* **GNU tools are resolved, not assumed**: the wrapper units (`TGrep`, `TSed`, `TAwk`,
  `TFind`, `THead`, `TTail`) find a real GNU tool through `ktool`, including the
  `g`-prefixed names on FreeBSD; with none they answer rc 2 with the reason. uutils
  coreutils `head` and `tail` from 0.2.2 are accepted.
* `TFile.encrypt` moved to an authenticated format; `TPipe` recovers exit statuses
  that bash loses; `TPath` has portable time and path helpers; `math` runs on BSD awk;
  `thttpserver` runs on socat where GNU netcat is missing.
* Lab: a kernel-parameter fix for timer stalls in the Alpine VM, with `tools/vmlab/checks/timer.sh`.
* Closing gates: 8 of 8 configurations pass (five VMs including both Alpine/FreeBSD
  snapshots, and Windows with two runtimes).

### Linux: first gate runs and fixes (2026-10-20 .. 2026-10-28, launch L2)

* The first Linux gate (Ubuntu, Debian, Fedora, and Debian under `de_DE`) found 111
  failing rows; triage turned them into decisions and fixes (b4ca088, b144365).
* The test harness runs on Linux and busybox (ktests); wrapper tests run on Linux
  tool versions; `#!/usr/bin/env bash` and exec bits in all five repositories.
* **`kbool.sh` has a bash guard**: not bash, POSIX mode, or too old: rc 2 and a
  message instead of an obscure error.
* One CR contract for the wrappers, `TPipe.stop` stops a whole process tree, a
  portable `math` engine, `TSed` literal-replace helpers.
* Comma-locale fix: `EPOCHREALTIME` splits are safe under `ru_RU`/`de_DE`.
* Closing gates for Linux passed (b3a8374).

### The VM lab (2026-10-20 .. 2026-10-26, launch L1)

* **`tools/vmlab/vmlab.sh`** drives dedicated lab VMs from Git-bash: `status`, `up`,
  `down`, `reset`, `snapshot`, `run`, `sync`, `fetch` and `gate`. See
  [tools/vmlab/README.md](tools/vmlab/README.md).
* Five VMs created by script: Ubuntu, Debian, Fedora, Alpine, FreeBSD, each with a
  `clean` snapshot (no GNU tools) and a `clean-gnu` snapshot where it applies; a
  Debian snapshot with extra bash builds (5.1, 5.0, 4.4, 3.2).

### Portability inventory and repository basics (2026-10-20 .. 2026-10-22, launch L0)

* MIT `LICENSE` in all five repositories; `.gitattributes` with LF line endings.
* A portability scanner, an external-tool table per unit and a bash-feature map by
  version ([tools/porting/README.md](tools/porting/README.md)), feeding the ranked
  hazard list in [docs/dev/PORTING.md](docs/dev/PORTING.md).

### The test gate (2026-10-17 .. 2026-10-20)

* **`ktests/tools/gate.sh`**: one command runs the suites on both bash runtimes in
  hermetic cells and prints one verdict; the master sweep checks for stray processes.
* Rounds 5 and 6: class building forks nothing (loading a class-heavy unit is 17 to
  32 times faster) and method bodies are isolated from their caller's variables.

### `kbool.sh` and `uses` (2026-10-06 .. 2026-10-15)

* **`kbool.sh`**, the loader entry point: it loads the system units, reads the
  configuration chain, declares the namespaces and boots the headered system
  units. `kk.uses tlist` loads a unit by name; `KBOOL_HOME` names the loaded tree.
* All 26 kcl unit folders became kbool units.
* The design is [kklass/docs/dev/archive/USES_PLAN.md](kklass/docs/dev/archive/USES_PLAN.md).

### Review rounds 2 to 4 (2026-10-01 .. 2026-10-05)

* kklass: the `$this.NAME` text rewrite was removed, serialization and declaration
  checks hardened, instance/static property clashes refused, one shared identifier
  rule; ktests: an aborted test file can no longer report green. See the component
  changelogs for the breaking changes.

### New units and the CLI-tool wrappers (2026-09-09 .. 2026-09-30)

* kcl grew `THashSet`, `TPipe`, `TUtil` and the GNU-tool wrappers `TGrep`, `THead`,
  `TTail`, `TFind`, `TSed`, `TAwk`, then the `thttpserver` package (a small HTTP
  server on kklass).
* Timing tests no longer fork inside timed windows (8854319).

### Reviews of kklass and kcl (2026-09-05 .. 2026-09-09)

* kklass: 12 review findings closed; `.new` 4.8 times faster, `.delete` no longer
  scans every shell function.
* kcl: a deep review of all units and a ten-phase fix plan (P0-P10) produced the
  kcl contract (results in `RESULT`, silent rc 1, no forks in hot paths); `fpjson`
  was re-planned.

### FPC/Delphi ports (2026-07-11 .. 2026-07-18)

* kcl gained `dateutils`, `math`, `tdictionary`, `tstopwatch`, `tregex`, `tarray`,
  `tobjectlist`, `tinifile` and `tqueuestack`; kklass got a Pascal DSL front-end.

### Hardening and first documentation (2026-07-08 .. 2026-07-09)

* A security hardening and performance pass over the whole tree (02cc5fa); kklass
  JSON escaping and the kklass book corrected.

### Origin (2025-12-01 .. 2026-06-01)

* The repository was created on 2025-12-01 with kkore, kklass, kcl and ktests as
  submodules; the next months were prototype work in the components (the oldest
  components date from October and November 2025).
