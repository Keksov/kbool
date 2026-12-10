# kbool core read audit: plan (CLOSED 2026-12-11)

Status: CLOSED 2026-12-11. R1 inventory, R2-K kklass (af8cb1e), R2-C kkore (47742b5), R2-B root CHANGELOG (f5984a6); CI 48659435824 green on 16 rows. Follow-up: the kcl readonly-LC_ALL pass (kcl/docs/dev/ro-lcall/). Archived per the rule 2026-12-03. Was: R1 (inventory) done 2026-12-10, read-only.
Scope (owner 2026-12-10): kbool.sh, kkore/*.sh, kklass/*.sh (not examples/, bench/, docs/,
tests/), bin/fvdlg, bin/fvserve. Not ktests (later), not kcl (closed:
kcl/docs/dev/archive/read-audit/). Method, classes and fix forms: the kcl audit's.

## 1. The bugs (facts, not re-probed except §1.3)

1. **Lead byte + LF** (bash 5.1/5.2, UTF-8): a lone UTF-8 lead byte (Latin-1 `é` = 0xE9) and
   the LF (or a printable delimiter) after it are one character: the line runs on into the
   next. Not hit: `-d ''`, `-N`, mapfile, IFS splits.
2. **Timed read mid-character** (every bash): bytes after the first are lost.
3. **New in R1 — lead byte + the LAST LF** (5.1/5.2; R1_TABLE §0, repro/eof_lead_lf.sh): with
   no next line, the read runs to EOF: **rc 1** instead of 0, and when IFS holds no LF the
   **LF stays in the value**. Hits every here-string (`<<<` adds an LF) and
   `< <(printf '%s\n' ...)` whose value ends in a lone lead byte. kcl's R0 "a read that ends at
   EOF is not hit" covered only a lead byte at EOF without an LF.

Fix forms: an `LC_ALL=C` prefix; `local LC_ALL=C` in a scope with no caller code, behind the
readonly guard `[[ ${LC_ALL[@]@a} != *r* ]]`; `mapfile` (no locale at all); and for here-string
splits, plain word splitting (`local -; set -f; IFS=/; a=($p)`, not hit, no read) — proved on
5.2 and 5.3 in this session.

## 2. R1 result (R1_TABLE.md)

94 call sites: kkore 60 (all A), kklass 34 (A 23, B 9, D 2), kbool.sh 0, bin/* 0. No C site.
No read on the kklass call / dispatch path.

B sites (all kklass):
- kklass_kkp.sh:52 kkp._prescan_unit, :355 kkp.compile — user `.kkp` lines merge (proved:
  a Latin-1 comment line swallows the next statement, the method silently loses it);
- kklass_serializable.sh:583 loadObjects — string-format records merge (proved: 2 objects of 3);
- kklass_serializable.sh:150/151 generated fromString — §1.3: the last field keeps an LF
  (proved);
- kklass_compiler.sh:60, 77, 78 (low) — §1.3 on a source path / cache folder whose last
  segment ends in a lead byte;
- kklass.sh:428 (cosmetic) — §1.3 in a message path.

D sites: kklass_compiler.sh:28, 321 (compgen function names; theoretical).

Outside reads, item 3 (R1_TABLE §3): kkore's LC_ALL scopes on the **image start** (H1 kimghit.sh
:964 `local LC_ALL=C`, H2 :605-609 `$(LC_ALL=C command stat)`, H3 :1079) print a message on
every start under a readonly LC_ALL (and H1 then never hits when the header holds a non-ASCII
path), and warn + leave the shell in C under a rejected LC_ALL set in the script (proved,
repro/kkore_lcall.sh). The writer's scopes (H4/H5) and ktool._banner (H6/H7) have the same
shape off the start path.

## 3. Stages (each its own commit: separate submodules; worker -> review -> commit -> next)

Order: kklass (all B sites), then kkore (no B site: the LC_ALL hazards and the lint), then the
kbool root (bumps, docs). No push unless asked; CI through a `perf` branch.

### R2-K. kklass (one commit in kklass, then the kbool bump)

| Group | Sites | Fix (default proposal; options in §5) | Cost |
|---|---|---|---|
| K1 | kkp.compile :355, kkp._prescan_unit :52 | `mapfile -t` the file once, loop over the array (CR strip per line stays; a last line without LF is kept by mapfile) | cold; faster than the per-line read (one read vs N) |
| K2 | loadObjects :583 | `mapfile -t` then the same loop; user code (`.new`, `fromString`, `fromJSON`) runs in the caller's locale, untouched | cold |
| K3 | fromString :150/151 (generator) | after the read, strip one trailing LF from every field: `P1=${P1%$'\n'} P2=${P2%$'\n'} ...` (a field cannot hold an LF by the documented contract; locale-free; readonly-safe; a no-op on 5.3) | per `fromString` call: one expansion per property (~1 µs each) |
| K4 | compiler :60/77/78, kklass.sh :428 | replace the `IFS=/ read -r -a X <<< "$p"` splits by word splitting under `local -; set -f` with `IFS=/` (`X=($p)`): same fields (empty ones between `//`, the trailing empty one dropped, as read -a), no read, no here-string temp | cold / messages; faster |
| K5 (opt.) | compiler :28, :321 | `mapfile -t` of the compgen output | cold |

Tests: kklass/tests (runner `kklass/tests/tests.sh` -> `ktests/ktests.sh`; every test file sources
ktests/ktest.sh, which pins `LC_ALL=C.UTF-8`, so the rows reproduce the bug on 5.1/5.2). A new
file `kklass/tests/155_ReadLocale.sh` (rows) — or rows in 063 (kkp), 043/134 (serialization),
137/139 (compiler sites):
- kkp: a body `// ... caf\xe9` line before a statement -> the statement is translated
  (repro/kklass_kkp.sh); a `// ...\xe9` comment before `unit X;` -> the unit header is written;
- loadObjects: `TRec:1:Jos\xe9` + 2 records -> 3 objects, bytes compared;
- fromString: `TRec:9:Jos\xe9` -> name `Jos\xe9` (no LF); also a 16384+ char record (151);
  a multibyte separator still splits (if D3 keeps it allowed);
- compiler: a source file named `c\xe9` (skipped where the file system refuses the byte, e.g.
  NTFS through Git-bash) -> the cache's site reference has no LF;
- each row fails on the old code on Cygwin 5.2.21 (local) and on CI's 5.1/5.2 rows.
Locally: the changed test files only, on Git-bash 5.3 and Cygwin 5.2; the full gate on CI.

### R2-C. kkore (one commit in kkore, then the kbool bump)

| Group | Sites | Fix (default proposal; options in §5 D6) |
|---|---|---|
| C1 | kimghit.sh:964 kk._image__hdr (every image start) | readonly guard: not readonly -> `local LC_ALL=C` as now; readonly and `C`/`POSIX` -> go on without the local (already bytes); readonly and anything else -> a miss with a debug why ("LC_ALL is readonly: the header is byte-counted"), no message |
| C2 | kimghit.sh:605-609 kk._image_stamp | `$( { LC_ALL=C command stat ...; } 2>/dev/null )`: the prefix's own message goes to the group's /dev/null; no fork more |
| C3 | kimghit.sh:1079 | the same group form (or the C1 guard result reused) |
| C4 | the writer (kimage.sh H4/H5) | refuse to write under a readonly LC_ALL that is not C/POSIX, and under a rejected LC_ALL (the writer may fork: one subshell test), with a why and the usual hold |
| C5 | ktool.sh:162/165 ktool._banner | the C1 guard on the local; the exec prefix inside `$( )` in a group with `2>/dev/null` around the assignment only |
| C6 | rejected LC_ALL on the start path (C1/C3) | per D6: document as a limit (as fv L-2 was at first), or port fv's fork-free probe / repair (L-1) |

Tests: kkore/tests (runner `kkore/tests/tests.sh`; image tests 021-029 use
`image_fixture.sh`). New rows (027_ImageGuards or a new 030_LocaleHazards.sh): an image start
under `readonly LC_ALL=C.UTF-8` -> nothing on stderr, a miss with the why (a header with a
UTF-8 path) or a hit (ASCII header, if D6 allows); under `readonly LC_ALL=C` -> a hit, nothing
on stderr; stat mode under readonly -> nothing on stderr; a rejected LC_ALL set in the script ->
per D6 (no warning and the locale kept, or the documented limit pinned). Image tests are slow
(a write is 4-8 s): keep the rows few, one image reused.

### R2-B. kbool root (one commit)

Bump kklass and kkore; kbool.sh and bin/* need no change (no read). README / CHANGELOG lines
for the user-visible fixes (kkp, loadObjects, fromString, image start under a readonly LC_ALL).

### R3. Guard (lint) — per D7

The kcl lint `kcl/tests/016_ReadLocale.sh` (rules P, L, N, Z, R, A; stale ALLOW entries fail)
ported as `kkore/tests/030_ReadLocale.sh` and `kklass/tests/155_ReadLocale.sh` (or 156 if 155
holds the rows), as kkore 018 / kklass 148 Bash51Hazards are per-repo copies today. Scan root:
the repo's `*.sh` outside tests/, docs/, examples/, bench/ (kklass: also kklass_serializable's
generated read line 150/151 is flagged and goes on ALLOW with the K3 reason). Expected ALLOW
size today: kkore 11 functions (kk._img_kid, kk._img_prune, kk._img__forgetmine,
kk._imgbg_marker, _spawn, _watch, _main, _write, kk._image_prep, kk._image_hfile,
kk._image__check); kklass ~14 after K1-K4 (the `<US>` site splits, kk._ckk_file_format,
kk._fn_text_open, compiler compgen loops if K5 is not taken, kkp here-string splits,
_addSerializable_string). New rule to add (from §1.3): a here-string read whose IFS holds no
LF is flagged unless on ALLOW (the default IFS form is fine).

### R4. Close

Ledger entries, a status line here, the memory note bash-read-utf8-lead-lf (the §1.3 fact; the
core audit closed), archive to docs/dev/archive/read-audit-core/ (rule 2026-12-03).

## 4. CI, perf

- CI (16 rows): the bash 5.1 rows (alpine 5.1, ubuntu 22.04) and 5.2 rows (alpine 5.2,
  debian 13, ubuntu 24.04, cygwin) are the ones where the new rows fail on the old code; the
  5.3 rows prove no change there. The gate runs `all` on CI; `.github/ci/readprobe.sh` stays
  the diagnostic (add a §1.3 row: a here-string value ending in a lead byte, `IFS=:` and
  default IFS).
- Perf: the kklass call path has no read, so the `call` / `drift` suites cannot move; one run
  as a sanity check is enough. K3 adds one expansion per property to every `fromString`; a
  micro row in the K3 test (or none) suffices. The image start changes only by C1's one
  `[[ ${LC_ALL[@]@a} ... ]]` test (~1 µs): the `image` suite on the perf branch
  (`tools/bench/ci.conf`: SIDES="old=kkore@<sha before> cur=pointer", SUITES="image") to show
  it is within noise. Timings on CI only (laptop on battery).

## 5. Owner decisions (each with an example per option)

**Taken 2026-12-10 (owner: "берём все восемь советов"):** D1 (a), D2 (a) mapfile, D3 (a) strip one LF per field, D4 (a) word splitting under set -f, D5 (a) mapfile, D6 (a) readonly guard only (a rejected LC_ALL stays a documented limit), D7 (b) a lint copy per submodule, kkore's also scans ../kbool.sh and ../bin/*, plus the last-line rule, D8 (a) the kcl README §1.6 / 016 header doc fix. Stage order: R2-K + kklass lint, then R2-C + kkore lint, then kcl doc, then R2-B (bumps, CHANGELOG), R4.

**D1 — what R2 fixes.**
(a) kklass B sites + kkore's LC_ALL hazards H1-H7 (the latter are not read bugs, but the start
path prints `kimghit.sh: line 964: local: LC_ALL: readonly variable` on every start under
`readonly LC_ALL=C.UTF-8`, e.g. `fvdlg --msgbox hi 0 0` in such a shell prints it every time
and never uses its image). (b) kklass B sites only; H1-H7 go to a ledger for later.
(c) only the proved B sites (K1-K3); the low/cosmetic K4 and the D sites left as documented.

**D2 — the form for whole-file line loops (K1 kkp, K2 loadObjects).**
(a) `mapfile -t` then a loop: no locale switch, readonly-safe, faster; one behaviour change: a
NUL byte ends its line (a line `a\0b` gives `a`; today's read gives `ab`). (b) an `LC_ALL=C`
prefix on the read: NUL handling unchanged; a readonly LC_ALL then prints `LC_ALL: readonly
variable` once per line unless guarded, and a rejected LC_ALL warns per line and leaves C
(tpipe needed `tpipe._rdc` for this); costs ~5-10 µs a line on Linux 5.1/5.2.

**D3 — fromString (K3).**
(a) strip one trailing LF from every field after the read: locale-free, works under any
LC_ALL; a record `TRec:9:Jos\xe9` gives `Jos\xe9` on every bash. (b) an `LC_ALL=C` prefix on the
generated read: also stops bug 1, but a multibyte separator breaks — `addSerializable C "§"`
is accepted today (`${#sep}` is 1 in UTF-8), and in C `§` is two bytes, each a separator, so
`C§a§b` no longer splits right; and a readonly LC_ALL prints a message on every call. (c) (b)
plus a tighter separator rule (ASCII punctuation only): an API change for anyone using `§`.

**D4 — the path splits (K4).**
(a) word splitting under `set -f` (`X=($p)` with `IFS=/`): no read at all, fixes all bashes, a
path `/a//b/` splits as today (`'' a '' b`). (b) an `LC_ALL=C` prefix on each read: fixes it too,
but a readonly LC_ALL prints a message per call, e.g. each `kk._class_site_text` of a
duplicate-class error. (c) leave them (a file name must end in a lone lead byte: `caf\xe9`
without an extension) and document.

**D5 — the D sites (compiler compgen loops, K5).**
(a) `mapfile -t` now (two lines each, also faster). (b) leave: only a function whose name
ends in a raw Latin-1 byte, e.g. `procédure() {...}` saved in Latin-1 inside a class file,
could make the compiler miss a class.

**D6 — LC_ALL on the image start (C1/C3/C6).**
(a) readonly guard only: under `readonly LC_ALL=C.UTF-8` an image start is a quiet miss (a
`VERBOSE_KKLASS=debug` line says why) and a normal load — the script works, just without the
image speed-up; under `readonly LC_ALL=C` it hits as today, without the message. A rejected
LC_ALL set in the script (`LC_ALL=xx_YY.UTF-8` over `LANG=C.UTF-8`) stays a documented limit:
one warning per start and the shell left in C (`${#é}` becomes 2). (b) (a) plus fv's fork-free
repair (L-1): the probe `${#c}` of a 2-byte character before and after the header read; if it
changed, a scope swap puts the UTF-8 locale back, with no warning — more code on the hit path
(about what fv.keyboard._lc is). (c) (a) for readonly, and a rejected LC_ALL makes the start a
quiet miss (detected fork-free by that probe after the read, so the first start still warns
once). (d) nothing; document both in kkore README.

**D7 — the lint.**
(a) a port of kcl 016 into each submodule (`kkore/tests/030_ReadLocale.sh`,
`kklass/tests/155_ReadLocale.sh`), like 018/148 Bash51Hazards today; kbool.sh and bin/* (no
read today) unchecked. (b) as (a), and kkore's copy also scans `../kbool.sh` and `../bin/*`
(kkore's tests already assume the kbool tree: they source ../../ktests), so a future `read` in
bin/fvdlg fails kkore's suite. (c) one kbool-level lint over kkore, kklass, kbool.sh, bin (a
new suite dir at the root, e.g. `tests/lint/tests.sh`; today the root has no suite of its own,
so the gate's discovery and `--changed` map would need a line). (d) no lint; the README rule
only. Plus, in every case: add the §1.3 rule (an `IFS=X read ... <<<` with IFS lacking LF is
flagged)? yes / no.

**D8 — the §1.3 fact in kcl's docs.** kcl README §1.6 says "a read that ends at EOF" is not
hit; with an LF after the lead byte at the last line it is (rc 1, the LF kept when IFS lacks
it). (a) a one-paragraph doc fix in kcl README §1.6 + kcl 016's header comment (kcl's sites
were rechecked in R1: ASCII sources or default-IFS reads, nothing to fix). (b) leave kcl as
closed; only the memory note and this plan carry the fact.

## 6. Results

### R1 (2026-12-10)

R1_TABLE.md: 94 sites; kkore 60 A; kklass A 23 / B 9 / D 2; kbool.sh and bin 0. Proof:
repro/kklass_kkp.sh, repro/kklass_loadobjects.sh (B, fail on Cygwin 5.2.21, pass on Git-bash
5.3.15), repro/kkore_control.sh (kkore's A reasons; the here-string mechanism),
repro/eof_lead_lf.sh (§1.3), repro/kkore_lcall.sh (H1). Strays checked after the runs: none.

### R2-K + kklass lint (2026-12-10, uncommitted in kklass; for review)

Fixes (D2 a, D3 a, D4 a, D5 a; no change on the call / dispatch path — kklass.sh only in
kk._class_site_text, a message helper):
- K1 kklass_kkp.sh: kkp.compile reads the file once (`mapfile -t __kkp_lines`, rc 1 if
  unreadable), its loop and kkp._prescan_unit loop over the array (CR strip per line kept).
- K2 kklass_serializable.sh loadObjects: `mapfile -t __kk_lines` then the same loop; an
  unreadable FILE is rc 1 / RESULT=''; the from* methods now get the caller's stdin, not FILE.
- K3 the generated fromString: `...; fi || :` (rc 1 on 5.1/5.2 no longer aborts under set -e)
  and a generated line `P1=${P1%$'\n'} P2=...` (154's pinned body text still matches).
- K4 kk.compiler._fold, kk.compiler._relpath, kk._class_site_text: `local -; set -f` + `IFS=/`
  word splits; a 17-case table (`''`, `/`, `//`, `/a`, `a/`, `a//b`, `/a//b/`, `a//`, `//a`,
  spaces, tab, `*`, `?`, `[ab]`, `b*`, `C:/x/y`) gives the same fields as `read -a` on 5.2.21
  and 5.3.15 (a path holding an LF now keeps it; read stopped there).
- K5 kk.compiler._collect_classes and the `compgen -A function CLASS.` loop: mapfile (the
  variable-name loops :219/:316 stay reads, on ALLOW).
Tests: kklass/tests/155_ReadLocaleFixes.sh (14 rows: kkp x3, loadObjects, fromString x4,
paths x4, compgen x2) — on a scratch tree with HEAD's four .sh files, Cygwin 5.2.21: all 14
FAIL; working tree: 14 pass on Cygwin 5.2.21 and Git-bash 5.3.15.
Lint: kklass/tests/156_ReadLocale.sh — kcl 016's rules P L N Z R A plus E (a here-string /
same-line `< <(printf` read whose IFS lacks an LF, also via an earlier function-level IFS=),
quoted prose blanked, sample lines and 14 sample functions self-checked; 25 read sites,
ALLOW 17 functions, EALLOW 11; stale entries fail. Planted in scratch copies: a new line
loop (main fails), the old _fold read (main + E fail), an `IFS=:` here-string in an
ALLOW-only function (E fails), a removed read (stale ALLOW fails), the same planted read
with an LC_ALL=C prefix (passes); HEAD's .sh files fail it (5 main, 2 E).
Docs: kklass CHANGELOG (Unreleased), CONTRIBUTING (the read rule), book (loadObjects).
Suites: Git-bash 5.3.15 the whole kklass suite in 4 parts (one 5-min run did not fit):
112 files, 1051 tests, 0 failed; Cygwin 5.2.21 the touched files (043-046, 063, 065, 123,
128, 134, 137, 139-141, 143, 149, 154-156): 209 tests, 0 failed. Strays: none.

Critic fixes (2026-12-10, review of R2-K; seven findings):
1. 156 false negatives: RD_PAT takes `)` and `"` as separators and `builtin` / `command`
   before `read`; blank() keeps a double-quoted string holding `$(` or `read -OPTION`
   (generated code like `eval "IFS=: read -r ..."` is checked) and steps over escaped
   characters and single-quoted strings (a `"` in `'%s"'` no longer pairs with a later
   string). No new hit in the real tree (25 sites, ALLOW 17, EALLOW 11 unchanged).
2. A `}` line ends the function (fn '', pin and function IFS reset).
3. Rule E also flags a here-string / printf-fed read whose rc is used (if, while, until,
   elif, ||, &&), whatever its IFS (rc 1 at the last line on 5.1/5.2); header updated.
4. Rule N: timed also in combined flags (`-rt`).
Each proved with the critic's cases (scratchpad p5/lprobe.sh on the before/after 156: every
case before not flagged, after flagged; prose still not), and as new self-checks in 156
(22 sample functions + 2 scope cases).
5. igncr: docs only (CHANGELOG, book loadObjects): mapfile keeps the CR `read` dropped.
6. 155: +4 rows (kkp NUL, loadObjects NUL, unreadable FILE rc 1 / RESULT='' — SKIP on
   Git-bash/NTFS, runs on Cygwin —, from* get the caller's stdin); K5 rows use
   `TRlK.nev<E9>`, which sorts right before `TRlK.new` in any collation. HEAD's kklass on
   Cygwin 5.2.21: all 18 rows fail; working tree: 18 pass (Cygwin 5.2.21, Git-bash 5.3.15).
7. Wording: CONTRIBUTING's prefix advice names the readonly-LC_ALL case and the guard;
   ALLOW kk.compiler._sweep and EALLOW kkp.compile reasons corrected.
After the fixes: the whole kklass suite, Git-bash 5.3.15 in 4 parts: 1055 tests, 0 failed;
Cygwin 5.2.21 in 8 parts: 1033 tests, 0 failed (154/155/156 included). ShellCheck (the
guard's BASE / STRICT lists on kklass and the two new tests): clean. Strays: none.

### R2-C + kkore lint (2026-12-10, uncommitted in kkore; for review)

Fixes (D6 a; line numbers after the change):
- C1 kimghit.sh:975-977 kk._image__hdr: `if [[ ${LC_ALL[@]@a} != *r* ]]; then local LC_ALL=C
  <the three locals>` — one `local` as before plus the one `[[ ]]` on the hit path; readonly
  C / POSIX: the same locals without LC_ALL; any other readonly: rc 1, why `LC_ALL is
  readonly: the header is byte-counted`. kimghit.sh:795 kk._image__check turns that why into
  rc 2 (a plain kk.uses, no writer, no hold — a hold would also stop a later start of the
  same key without readonly; it is not in the key) instead of the unreadable-header hold.
- C2 kimghit.sh:608-612 kk._image_stamp: `{ __kk_im_so=$(LC_ALL=C command stat ...); } 2>/dev/null`
  — the group OUTSIDE the `$( )`. The card's form `$( { ...; } 2>/dev/null )` was measured
  to cost a fork more (Git-bash 5.3.15 and Cygwin 5.2.21: the tool's PPID is a second
  subshell, the substitution no longer execs the tool itself); the outer group keeps one
  fork (PPID = the shell). Corrected after the critic: this SAVES one fork against the OLD
  code too — the old `$(LC_ALL=C command stat ... 2>/dev/null)` took 2, because bash execs
  a simple command in `$( )` directly only when it has no redirection of its own. A gain
  is expected on the perf branch. The stat output is captured as before (same stamps, 031);
  stat's own stderr still goes to /dev/null (inherited). (Readonly: see "Critic fixes".)
- C3 kimghit.sh:1093 kk._image__fits: `{ LC_ALL=C printf -v ... %q ...; } 2>/dev/null`
  (replaced, see "Critic fixes").
- C4 kimage.sh:1892-1894 kk._img__before2 (first lines): a readonly LC_ALL that is not C /
  POSIX -> `__kk_imw_why="LC_ALL is readonly (VALUE): an image is written in the C locale"`,
  `__kk_imw_nohold=1`, rc 1: the load runs plain, kk._img__after prints the usual `no image
  written: ...` debug line; no hold (same key reason as C1). The writer's nine `local
  LC_ALL=C` scopes (H4/H5: kimage.sh 205, 310, 866, 913, 942, 1315, 1545, 1712, 2647) are
  `[[ ${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C` + the rest of the local (under a readonly
  C / POSIX: no message, bytes already).
- C5 ktool.sh:165 the same guard; ktool.sh:168 `{ __ktool_e=$(LC_ALL=C exec ...); } 2>/dev/null
  || :` (the exec prefix was already silent inside the outer group, probed; grouped for the
  lint and as the card asks).
- C6 README §6 "A rejected LC_ALL" (the `LC_ALL=xx_YY.UTF-8` over `LANG=C.UTF-8` example, one
  warning per start, the shell left in C); README §1 kk.image "When there is no image" names
  the readonly case. No site R1 missed: every LC_ALL assignment in kkore, kbool.sh, bin/* is
  one of H1-H7 (030 counts 18 assignment lines).
Tests: kkore/tests/031_LocaleHazards.sh, 8 rows (1 fixture image write + C1 readonly C.UTF-8
quiet plain load, C4 refusal (no image, no hold), readonly C write + hit, C2 stamps equal,
C5 banner (readonly C.UTF-8 and C), set -u + LC_ALL unset, set -u + `declare -r LC_ALL` incl.
a full kk.image start). Old code: a scratch tree (scratchpad r2c/old: `git -C kkore archive
HEAD | tar -x`, kbool.sh, bin/*, ktests and kklass copied, the two new test files added):
Git-bash 5.3.15 and Cygwin 5.2.21 both fail the 6 fix rows; the fixture row and the plain
set -u row pass there (the latter guards the new guard: with `${LC_ALL@a}` planted in
kimghit/ktool both set -u rows exit, rc 127). Working tree: 8/8 on both.
Lint: kkore/tests/030_ReadLocale.sh (156's rules P L N Z R A E unchanged; scan root kkore
*.sh outside tests/docs/examples/bench + ../kbool.sh + ../bin/* with a bash/sh shebang) plus
rule G: an unguarded `local`/`declare`/`typeset`/`export`/`readonly` LC_ALL= or plain
`LC_ALL=x`, an LC_ALL= prefix outside a `{ ...; } 2>/dev/null` group on its line, and any
`${LC_ALL@a}`; guarded = `${LC_ALL[@]@a}` on the line or an `if/elif [[ ${LC_ALL[@]@a} !=
*r* ...]]; then` head right before. 59 read sites, ALLOW 11 functions (the R3 list), EALLOW
0 (no here-string / printf-fed read in scope), GALLOW 0; stale entries fail; 28 sample
functions + 2 scope cases + G sample lines self-checked. HEAD's kkore files fail G (13
functions: the 9 writer scopes, hdr, stamp, fits, banner). Planted in scratch copies (each
alone; the clean copy passes): a line loop read (main), its grouped LC_ALL=C prefix form
(passes), an `IFS=:` here-string (main + E), a read in bin/fvdlg and in kbool.sh (main), an
unguarded local / a plain LC_ALL=C / `export LC_ALL=` / an ungrouped prefix / a
`${LC_ALL@a}` guard (G each), a grouped prefix and a guarded local + read (pass), a removed
ALLOW read (stale), the C1 guard taken out (G).
Suites: the whole kkore suite, Git-bash 5.3.15 in 3 parts: 1224 tests, 0 failed; Cygwin
5.2.21 in 3 parts: 1226 tests, 0 failed. Docs: kkore CHANGELOG (Unreleased), README (§1
kk.image, §6 limit, §8 tests), CONTRIBUTING (the read / LC_ALL rule). Perf: the hit path
gains the one `[[ ]]`; C2 moves the /dev/null redirection from the stat child to the parent
(a save/restore) and so drops one fork per stamp — the CI `image` suite on a perf branch is
still to run.

#### Critic fixes (2026-12-10, still uncommitted; critic: accept with changes)
Both departures (C2's outer group, C5's exec form) accepted. Probes reused from the critic's
scratchpad critic_r2c (p1/p2, 090/091, lint plants).
- IMPORTANT 1 — under `set -e` a prefix assignment to a readonly LC_ALL ends the shell even
  inside `{ } 2>/dev/null`, inside `if`, before `|| :` (probed; without set -e: a message,
  the command still runs). No prefix under readonly any more; every site branches on the
  guard: C2 kimghit.sh:621-625 (non-readonly: the 1-fork prefix form; readonly:
  `{ X=$(export LC_ALL; exec "${__kk_is_c[@]}" -- "$@"); } 2>/dev/null` — `export` of a
  readonly name is allowed, a never-exported readonly C reaches the tool; still 1 fork),
  C3 kimghit.sh:1112-1113 (`if readonly; then printf -v ...; else LC_ALL=C printf -v ...;
  fi`), C5 ktool.sh:170-174 (the same export/exec branch). kkore, kbool.sh, bin/*: no other
  prefix (030: 14 assignment lines, all guarded). Docs: CONTRIBUTING (no prefix under
  readonly; the branch and the export/exec form), CHANGELOG (the set -e death named; the
  stamp's fork saving), README §1 / §6.
- MEDIUM 1 — a readonly non-C start with no image: kimghit.sh:796-801 kk._image__check
  returns 2 in the no-image branch (why `no image ... yet; LC_ALL is readonly (V): no image
  is written in this shell`): kimage.sh is not loaded, and `--background` starts no child
  (its fresh process is not readonly and would write). kk._img__before2's refusal stays for
  `--rebuild`.
- MEDIUM 2 — lint 030 rewritten for its false negatives: only the exact guard forms count
  (`[[ ${LC_ALL[@]@a} == *r* ]] ||`, `if/elif [[ ${LC_ALL[@]@a} != *r* ...]]; then`, the
  `== *r*` branch's else); any LC_ALL prefix is flagged unless it sits in a guard's
  non-readonly branch (a group no longer protects); `unset`, `printf -v`, `+=`, `eval` are
  detected; rule L counts a guarded pin only for functions on PINOK (one entry:
  kimghit.sh kk._image__hdr, with the reason); the critic's plants are self-check samples
  (47 G sample lines + 4 contexts + 6 heads, 41 sample functions + 3 scope cases).
- NITS — case-pattern and heredoc-body false positives fixed; hdr returns 2 itself
  (kimghit.sh:994; kk._image__check:808 passes rc 2 on; kimage.sh:1293 kk._img__kidfit's
  `|| return 1` still works); 030's flag lines keep `$'...'`; README §1's long line
  wrapped; the stamp comment names the set -x trace going to the group's /dev/null.
- Tests: 031 grows to 13 rows: + no image under readonly C.UTF-8 (quiet, kimage.sh not
  sourced, no image), + `--background` under it (no kimgbg, nothing written), + three rows
  under `readonly LC_ALL=C; set -e; shopt -s inherit_errexit` (stat-mode write + hit, the
  banner, C3's sq branch through a seam: fits=0 / changed=2 / survived), the set -u
  `declare -r` row now expects `hdr=2`. The critic's snapshot of the first version fails
  the 5 new rows + the hdr=2 row; HEAD fails 11 rows (Git-bash 5.3.15, Cygwin 5.2.21). The
  new 030 flags the critic's plants g1-g7, g10-g12 and passes g8/g9 (the clean ones).
- Runs (machine shared with other workers' suites; parts of 1-3 files): the whole kkore
  suite, Git-bash 5.3.15: 1229 tests, 0 failed on the final runs; Cygwin 5.2.21: 1231
  tests, 0 failed. 029 ran last: Git-bash failed once, the L2 row "TERM to the watcher"
  with `before=1` (the inner writer not up yet when TERM was sent: a start race of the
  test under load, not the locale code), then passed; HEAD's 029 (r2c/old) passed under the
  same load; Cygwin 029 passed. ShellCheck BASE + STRICT on kimage/kimghit/ktool and the
  two tests: clean. strays.sh (Git-bash, Cygwin) and strays_win.ps1: none.
- Hazard list for a follow-up (NOT fixed; a readonly LC_ALL caller under `set -e` dies at
  any of the "reachable" sites, without set -e it gets one message per call). kklass: no
  LC_ALL assignment outside comments/bench. kcl prefixes:
  - reachable: fv.dlg.sh:1731, 1786, 1794 (fv.dlg._gPoll / _gSplit gauge reads; the note
    at fv.dlg.sh:1674-1678 counts on "the `2>/dev/null` that wraps every read loop" — that
    holds the message only without set -e); math.sh:935 math._fe_awk_id
    (`$(LC_ALL=C "$1" -W version ...) || :`: the message always; under set -e +
    inherit_errexit the id is lost); thttpmessage.sh:846 (`LC_ALL=C TZ=UTC0 printf -v`, every
    response); tutil.sh:294 (tutil._sedOpts, inside an `if`: still fatal under set -e),
    310 (tutil._crStdin), 622 (the text-CR pipe).
  - guarded (not reachable): fv.serve.sh:312 (RA-1 branch); tpipe.sh:1468, 1559, 1607, 1643
    (behind tpipe._rdc, which returns 1 under readonly).
  kcl unguarded `local LC_ALL=C` (rule L's sibling: `local` fails with a message, and under
  set -e the shell ends): tarray.sh:174, 305, 340, 363, 385, 404 (str mode);
  thttpmessage.sh:266, 421, 860; thttprouter.sh:245; thttpserver.sh:68, 903, 1020;
  tstringhelper.sh:399. Guarded: tfile.sh:231 (case on `${LC_ALL[@]@a}` first), the fv.*
  swaps (fv.video/histlist/keyboard/mouse: RA-1 guards at the function heads, per their
  notes; not re-proved here). thttpserver.sh:839, 850 and math.sh:843, 869 `export
  LC_ALL=C` run in child processes (not checked further).

