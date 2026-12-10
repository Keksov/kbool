# kbool core read audit R1: inventory and classification (read-only, 2026-12-10)

Scope (owner 2026-12-10, "аудит чтений в ядре kbool"): `kbool.sh`, `kkore/*.sh`, `kklass/*.sh`
(not examples/, bench/, docs/, tests/), `bin/fvdlg`, `bin/fvserve` (their own code). Not ktests,
not kcl (audited and closed: kcl/docs/dev/archive/read-audit/).

Method: a loose grep of every `read` / `mapfile` / `readarray` word outside comment lines (107 hits),
minus messages and prose (`echo`, `why=`, `property X read Y`, a trailing comment), gives the call
sites below; each was read in context (function, source of the text, locale at the read, what
uses the value). One row per line (a line with two reads, `{ read l1 && read l2; }`, is one row).

**Count: 94 call sites.**

| unit | sites | A | B | C | D |
|---|---|---|---|---|---|
| kbool.sh | 0 | – | – | – | – |
| bin/fvdlg, bin/fvserve | 0 | – | – | – | – |
| kkore | 60 | 60 | 0 | 0 | 0 |
| kklass | 34 | 23 | 9 | 0 | 2 |

Classes: **A** safe (reason given); **B** bug 1 exposure (a printable / LF delimiter on text that can
end a line in a lone UTF-8 lead byte); **C** bug 2 exposure (a timed read of multibyte text);
**D** other (explained).

## 0. A new fact found in R1: bug 1 at the LAST line (proved, repro/eof_lead_lf.sh)

The kcl R0 matrix ("a read that ends at EOF is not hit") had no row for a lone lead byte right
before the FINAL LF. On bash 5.1/5.2 in UTF-8 the lead byte and that LF become one character,
the read runs on to EOF:
- the read returns **rc 1** (EOF) instead of 0: a `while read` loop without `|| [[ -n $x ]]`
  drops that last line;
- when IFS holds no LF (`IFS=`, `IFS=:`, `IFS=/`, `IFS=$'\x1f'`), **the LF stays in the value**
  (with the default IFS it is trimmed as trailing IFS whitespace).

This hits every here-string (`<<<` always appends an LF) and `< <(printf '%s\n' ...)` whose value
ends in a lone lead byte. Output (Cygwin 5.2.21 / Git-bash 5.3.15, value `Jos\xe9`):

```
bash 5.2.21(1)-release  LC_ALL=C.UTF-8  value=Jos<E9>
  read -r x <<< V                    rc=1 $'Jos\351'
  read -r -a A <<< V                 rc=1 $'Jos\351'
  IFS=: read -r P Q <<< 1:V (Q)      rc=1 $'Jos\351\n'
  read -r x < <(printf '%s\n' V)     rc=1 $'Jos\351'
  read -r x < FILE (V LF)            rc=1 $'Jos\351'
  while read loop, FILE              n=1 $'Jos\351\n'
  mapfile -t, FILE                   n=1 $'Jos\351'
  control: LC_ALL=C read -r x <<< V  rc=0 $'Jos\351'
bash 5.3.15(2)-release: every row rc=0 $'Jos\351'
```

The kcl rows that cite R0 `here` are ASCII sources or default-IFS reads, so the closed kcl audit
is not reopened by this; only kcl README §1.6's wording ("a read that ends at EOF" is not hit)
is too broad (decision D8 in PLAN.md).

## 1. The table

Legend. Form: the read's flags. "pinned(f)" = `local LC_ALL=C` earlier in the same function (line).
Hot: **call** = the kklass method call / dispatch path; **build** = class declaration / build;
**load** = unit load (kuse) or the image start (kimghit) — every start; **write** = the image
writer (kimage, kimgbg; not on a start); **cold** = tools (compiler, kkp translator, serializers).
No read is on the kklass call / dispatch path.

### kkore/kimage.sh (44 sites; the image writer, its fresh processes and prune/forget)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| 209, 222, 242, 259 | kk._img__dump | `read -r -N 268435456 < FILE` | own temp files (compgen lists, declare -p) | pinned(f) 205 | write | A | `-N` untimed (R0) and pinned |
| 316 | kk._img__inv | `-N` whole file | own temp file | pinned(f) 309 | write | A | as above |
| 380, 381 | kk._img_cmp | `-N` whole file | two dump files | caller's | write | A | `-N` untimed |
| 407, 408 | kk._img__xcmp | `-N` whole file | dump sections | caller's | write | A | `-N` untimed |
| 486 | kk._img__records | `-N` whole file | dump | caller's | write | A | `-N` untimed |
| 587 | kk._img__parse | `-N` whole file | dump | caller's | write | A | `-N` untimed |
| 676 | kk._img__split | `-N` whole file | own file | caller's | write | A | `-N` untimed |
| 875, 885 | kk._img__m1scan | `-N` whole file | unit files (scan) | pinned(f) 864 | write | A | `-N`, pinned |
| 916 | kk._img__passigns | `-N` whole file | unit files | pinned(f) 910 | write | A | `-N`, pinned |
| 946 | kk._img__words | `-N` whole file | unit files | pinned(f) 938 | write | A | `-N`, pinned |
| 1061 | kk._img__child | `mapfile -t < OUT` | the fresh process's result lines | caller's | write | A | mapfile is not hit |
| 1132 | kk._img_kid | `IFS= read -r x < OUT.why` | a why text written with `printf '%s'` (no LF) | caller's | write | A | ends at EOF without an LF (R0 eofl); a why text has no LF |
| 1142 | kk._img_kid | `IFS= read -r x < OUT.ht` | `MS MS` numbers | caller's | write | A | ASCII, pattern-checked |
| 1471 | kk._img__chainsim | `-N 4096` | own why file | caller's | write | A | `-N` untimed |
| 1780, 1791 | kk._img__trapset | `-N 1048576` | own `trap -p` files | caller's | write | A | `-N` untimed |
| 1798 | kk._img__trapback | `-N 1048576` | own file | caller's | write | A | `-N` untimed |
| 1839 | kk._img_write | `-N 16777216` | own shell-state file | caller's | write | A | `-N` untimed |
| 1900, 1930, 1932, 1938 | kk._img__before2 | `-N` whole file | own state files (umask, vars, keys, functions) | caller's | write | A | `-N` untimed |
| 2124, 2146, 2165, 2215 | kk._img__build | `-N` whole file | own state files | caller's | write | A | `-N` untimed |
| 2504 | kk._img__sim | `-N 4096` | own diff file | caller's | write | A | `-N` untimed |
| 2585 | kk._img__rwbug | `-N 4096` | own probe file | caller's | write | A | `-N` untimed |
| 2607, 2612, 2622 | kk._img__rwfix | `-N` whole file | own function-text file | caller's | write | A | `-N` untimed |
| 2639, 2678, 2683, 2695 | kk._img__text | `-N` whole file | own function-text file | pinned(f) 2630 | write | A | `-N`, pinned |
| 2852 | kk._img_prune | `{ IFS= read -r l1 && IFS= read -r l2; } < IMG` | an image's line 1 + plain line | caller's | write (prune) | A | line 1 is ASCII; the plain line ends in the last stamped FILE path: a merge with line 3 (`__kk_img_key=%q __kk_img_nonce=%q`, no `<US>`) only lengthens the last file field; prune uses pl[0..7] (proved: repro/kkore_control.sh (1)) |
| 2881 | kk._img_prune | `IFS=' ' read -r t r < NAME.bg` | a writer marker (time, token, pid, tag, pgid) | caller's | write (prune) | A | ASCII fields written by kimgbg |
| 2990 | kk._img__forgetmine | two line reads of IMG | line 1 + plain line | caller's | write (forget) | A | as 2852; uses pl[8] |

Count: 26 rows above cover 44 lines (the grouped cells), all A.

### kkore/kimgbg.sh (6 sites; the background writer)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| 144 | kk._imgbg_marker | `IFS=' ' read -r t o p g q < FILE` | own marker | caller's | write | A | ASCII fields |
| 296 | kk._imgbg_spawn | `read -r x < /proc/$BASHPID/stat` | /proc | caller's | load (miss + --background only) | A | the comm field sits mid-line; the line ends in digits |
| 395, 402 | kk._imgbg_watch | `IFS= read -r -t 1 -u 3 x` (timed) | the inner writer's stdout pipe | caller's | write | A | a 1-second wait slice: the value is never used, only rc (EOF / timeout); bug 2 can only lose bytes nobody reads |
| 424 | kk._imgbg_main | `read -r x < /proc/$$/stat` | /proc | caller's | write | A | as 296 |
| 534 | kk._imgbg_write | two line reads of IMG | line 1 + plain line | caller's | write | A | as kimage 2852; uses pl[0] |

### kkore/kimghit.sh (8 sites; the image start — every start through an image)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| 284 | kk._image_prep | `IFS=' ' read -r fam v < /proc/version` | /proc (MSYS/Cygwin only) | caller's | load | A | ASCII |
| 527 | kk._image_hfile | `IFS=' ' read -r t r < HOLD` | a hold `TIME REASON` (one line) | caller's | load (on a miss / hold check) | A | one line; rc 1 is covered by `\|\| [[ -n $t ]]`; a REASON ending in a lone lead byte (a Latin-1 path at its end) keeps the LF in `__kk_im_hr`, a status text only (cosmetic, no decision) |
| 794 | kk._image__check | two line reads of IMG | line 1 + plain line, only when kk._image__hdr failed | caller's | load (rare) | A | as kimage 2852; uses pl[0] |
| 885 | kk._image__check | `IFS= read -r x < NAME.NONCE.ref` | the nonce (hex) | caller's | load (dates mode) | A | ASCII |
| 965 | kk._image__hdr | `IFS= read -r l1` | line 1 `# kbool image v1 N P V` | pinned(f) 964 | load | A | pinned; ASCII. **LC_ALL hazard, §3 H1** |
| 971 | kk._image__hdr | `IFS= read -r -N N` ×2 | the header and the variables' line (byte counts) | pinned(f) 964 | load | A | `-N`, pinned (the counts are bytes on purpose) |
| 1158 | kk._image__clash | `IFS= read -r -d '' x < FILE` | own clash-check output | caller's | load | A | `-d ''` untimed |
| 1226 | kk._image__fntext | `IFS= read -r -d '' x < FILE` | own function-text file | caller's | load | A | `-d ''` untimed |

### kkore/kuse.sh (2 sites; the unit loader)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| 529 | kk._unit_has_header | `IFS= read -r -N 512 h < FILE` | a unit file's head | caller's | load (each unit file) | A | `-N` untimed; "512 characters" is the documented contract |
| 1814 | kk._cfg_read | `IFS= read -r -d '' -n 65536 all < FILE` | a config file | caller's | load | A | `-d ''` untimed; `-n` and `${#all}` count in the same unit |

kkore's other files (kcfg, kerr, klib, ktool, kvar) have no read.

### kklass/kklass.sh (12 sites)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| 210 | kk._name_in_use | `IFS=$'\x1f' read -r -a A <<< SITE` | a class site: `FILE:LINE` positions | caller's | build (kk.unit hook) | A | one-line here-string; every field ends in `:LINE` digits, never a lead byte; IFS splits are not hit |
| 278, 279 | kk._taken_check | as 210 | raw / absolute positions | caller's | build | A | as 210 |
| 394, 395, 396, 397 | kk._class_site_same | as 210 | two sites | caller's | build (duplicate-class guard) | A | as 210 |
| 419 | kk._class_site_text | as 210 | absolute positions | caller's | build (messages) | A | as 210 |
| **428** | kk._class_site_text | `IFS=/ read -r -a S <<< FILE` | a declaring file's path | caller's | messages only | **B (cosmetic)** | §0: a file name ending in a lone lead byte keeps the here-string's LF in its last part on 5.1/5.2 (proved: repro/kkore_control.sh (2)); the message then shows the path with an LF |
| 712 | kk._ckk_file_format | `while IFS= read -r l` (≤ 40 lines) | a compiled cache's header | caller's | build (autoload: one per cache) | A | the lines before `kk._ckk_format N` are the compiler's own; `# Source: PATH` is followed by an empty line (a merge eats only that); `kk._ckk_begin %q %q %q` ends ASCII (%q writes a lone lead byte as `$'\351'`, checked on 5.2 and 5.3) |
| 945 | kk._fn_text | `IFS= read -r -N 16777216 -u FD` | `declare -f` text, own temp file | caller's | build | A | `-N` untimed |
| 1073 | kk._fn_text_open | `IFS= read -r u < FILE.u` | `umask` output | caller's | build | A | octal digits |

### kklass/kklass_compiler.sh (9 sites; the compiler, a fresh process)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| 28 | kk.compiler._collect_classes | `while IFS= read -r f; do ... done < <(compgen -A function)` | function names | caller's | cold | **D** | a function name ending in a lone lead byte (a raw Latin-1 byte in a name in the class file) would merge two names (5.1/5.2) or, as the last name, end the loop early (rc 1, no `\|\| [[ -n ]]`): a class can be missed. Theoretical (kklass class and method names are identifiers); `mapfile -t` removes it for free |
| **60** | kk.compiler._fold | `IFS=/ read -r -a in <<< PATH` | the source file's absolute path | caller's | cold | **B (low)** | §0: a last segment ending in a lone lead byte (a file name without extension) keeps an LF; the cache's site reference is then wrong |
| **77, 78** | kk.compiler._relpath | `read -r -a d <<< DIR` (IFS=/ local), `... f <<< FILE` | the cache folder, the source path | caller's | cold | **B (low)** | as 60 (the same paths) |
| 92 | kk.compiler._site_part | `IFS=$'\x1f' read -r -a <<< POSITIONS` | `FILE:LINE` positions | caller's | cold | A | as kklass.sh 210 |
| 134 | kk.compiler._sweep | `while IFS= read -r p` < `find -name 'kklass_compiler.*'` | temp dir paths | caller's | cold | A | every line ends in the ASCII `kklass_compiler.XXXX` name |
| 208 | compile_class_file | `while IFS= read -r v` < `compgen -A variable` | variable names | caller's | cold | A | variable names are `[A-Za-z0-9_]` |
| 305 | compile_class_file | as 208, `compgen -A variable CLASS_` | variable names | caller's | cold | A | as 208 |
| 321 | compile_class_file | `while IFS= read -r f` < `compgen -A function CLASS.` | function names | caller's | cold | **D** | as 28 (the suffix after `CLASS.` is the user's) |

### kklass/kklass_kkp.sh (10 sites; the Pascal-like `.kkp` translator)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| **52** | kkp._prescan_unit | `while IFS= read -r raw \|\| [[ -n ]]` | the user's `.kkp` file (until the first statement) | caller's | cold | **B** | a `// comment` line ending in a Latin-1 byte swallows the next line; if that is `unit X;` the merged line starts with `//` and is skipped: the unit is translated as a plain file (no unit header) |
| 129 | kkp._normalize_decl | `read -r -a parts <<< VALUE` (default IFS) | one declaration, LFs already replaced | caller's | cold | A | one line; with the default IFS a kept LF is trimmed (§0 row 2) |
| 146 | kkp._emit_class_var_decl | `IFS=',' read -ra <<< LHS` | field names | caller's | cold | A | identifiers; a kept LF only follows a non-identifier byte, which kklass refuses anyway |
| 172 | kkp._emit_property_decl | `read -r name rest <<< DECL` (default IFS) | a property declaration | caller's | cold | A | default IFS |
| 175 | kkp._emit_property_decl | `read -r -a tokens <<< REST` (default IFS) | property tokens | caller's | cold | A | default IFS |
| 204 | kkp._emit_field_decl | `IFS=',' read -ra <<< LHS` | field names | caller's | cold | A | as 146 |
| 222 | kkp._emit_method_decl | `IFS=';' read -ra <<< DECL` | a signature + directives | caller's | cold | A | the last part is a directive or a signature (ASCII keyword / `)` / identifier) |
| 263 | kkp._begin_method_impl | as 222 | an implementation signature | caller's | cold | A | as 222 |
| **355** | kkp.compile | `while IFS= read -r raw_line \|\| [[ -n ]]` | the user's `.kkp` file | caller's | cold | **B** | proved (repro/kklass_kkp.sh): a body line `// ... caf\xe9` swallows `FValue=$((FValue + 1))`; the method silently loses the statement. Any line ending in a lone lead byte (a Latin-1 string or comment) merges with the next, which can also hide `end;` / `begin` |
| 392 | kkp.compile | `IFS=',' read -ra <<< USES` | a `uses` list | caller's | cold | A | names are regex-checked; a kept LF only follows a byte the check refuses |

### kklass/kklass_serializable.sh (3 sites)

| Site | Function | Form | Source | Locale | Hot | Class | Why |
|---|---|---|---|---|---|---|---|
| **150** | _addSerializable_string (generated `fromString`) | `IFS='SEP' read -r P1 P2 ... <<< ${1#CLASS'SEP'}` | a user record (string format) | caller's (runs in the instance's method) | cold (per call of `fromString`) | **B** | §0: a record whose last field ends in a lone lead byte (a Latin-1 value) keeps the here-string's LF in that field on 5.1/5.2 (proved: `fromString TRec:9:Jos<E9>` -> name `$'Jos\351\n'`) |
| **151** | as 150 (records ≥ 16384 chars) | `IFS='SEP' read -r ... < <(printf '%s\n' ...)` | as 150 | as 150 | cold | **B** | as 150 |
| **583** | loadObjects | `while IFS= read -r line \|\| [[ -n ]]` | a user objects file (one record per line) | caller's; the class's `.new`, `fromString` / `fromJSON` (user code) run inside the loop | cold | **B** | proved (repro/kklass_loadobjects.sh): a string-format record ending in `\xe9` merges with the next: 2 objects instead of 3, the first holds `Jos\xe9\nTRec:2:Ann`. JSON records end in `}` and are never hit |

kklass_decl.sh, kklass_pascal.sh, kklass_autoload.sh: no read (only messages and `property X read Y`).

### kbool.sh, bin/fvdlg, bin/fvserve

No read, no mapfile. (bin/* only parse their arguments and source kbool.sh / kcl units; their
reads live in kcl, audited.)

## 2. B / C / D sites, one line each

- kklass/kklass_kkp.sh:52 kkp._prescan_unit — B, user `.kkp`, a Latin-1 comment hides `unit X;`
- kklass/kklass_kkp.sh:355 kkp.compile — B, user `.kkp`, lines merge (proved)
- kklass/kklass_serializable.sh:150 generated fromString (here-string) — B (§0, EOF form), last field keeps an LF (proved)
- kklass/kklass_serializable.sh:151 generated fromString (printf form, ≥ 16384 chars) — B (§0), as 150
- kklass/kklass_serializable.sh:583 loadObjects — B, string-format records merge (proved)
- kklass/kklass_compiler.sh:60 kk.compiler._fold — B (low, §0), a source file name ending in a lead byte
- kklass/kklass_compiler.sh:77 kk.compiler._relpath (DIR) — B (low, §0)
- kklass/kklass_compiler.sh:78 kk.compiler._relpath (FILE) — B (low, §0)
- kklass/kklass.sh:428 kk._class_site_text — B (cosmetic, §0), a message path with an LF
- kklass/kklass_compiler.sh:28 kk.compiler._collect_classes — D, function names (theoretical)
- kklass/kklass_compiler.sh:321 compile_class_file — D, function names (theoretical)

No C site: the only timed reads (kimgbg 395/402) drop the value.

## 3. LC_ALL assignments in scope (card item 3)

Facts used (probes in this session, Git-bash 5.3.15 and Cygwin 5.2.21, plus RA-1 / L-1 / L-2):
- readonly LC_ALL: `local LC_ALL=C` prints `local: LC_ALL: readonly variable` and returns 1;
  the other names of the same `local` are still made; the function goes on in the caller's
  locale. A prefix `LC_ALL=C cmd` prints `LC_ALL: readonly variable` and runs cmd; the message
  is NOT caught by cmd's own `2>/dev/null` (it goes to the stderr around the command: a
  `{ ...; } 2>/dev/null` group catches it). A plain `LC_ALL=x` aborts up to the nearest eval.
- rejected LC_ALL (a name setlocale refuses): set at start, the shell runs in C; set in the
  script over a UTF-8 LANG, the shell keeps UTF-8 until a `local LC_ALL` / prefix scope ends:
  the restore warns `setlocale: LC_ALL: cannot change locale` and leaves the shell in C (L-1).
  A prefix inside `$( )` on a builtin (`command`) warns too (to the caller's stderr); a prefix
  on `exec` does not (no restore).

| # | Site | Form | Path | Under a readonly LC_ALL | Under a rejected LC_ALL |
|---|---|---|---|---|---|
| H1 | kkore/kimghit.sh:964 kk._image__hdr | `local LC_ALL=C` (byte-counted `read -N` of the header) | load: **every start through an image** | message on the caller's stderr on every start (`kimghit.sh: line 964: local: LC_ALL: readonly variable`); the `-N` counts become characters: a header with a non-ASCII path is misread -> no hit, ever (proved: repro/kkore_lcall.sh) | the restore warns on every start and leaves the shell in C (proved: `${#é}` 1 -> 2) |
| H2 | kkore/kimghit.sh:605-609 kk._image_stamp | `$(LC_ALL=C command stat/cksum ... 2>/dev/null)` | load: every start in `stat` / `hash` mode (the default on Linux, macOS, BSD) | message on the caller's stderr on every start (not caught by the inner `2>/dev/null`); stat runs (in the readonly locale) | warning on every start (the prefix on the builtin `command` restores); the parent's locale is untouched (subshell) |
| H3 | kkore/kimghit.sh:1079 kk._image__fits | `LC_ALL=C printf -v X %q VAL` in the parent | load: only for a base variable whose value holds a CR | message per such variable; %q in the readonly locale (the compare may fail: a miss) | warning, and the shell is left in C |
| H4 | kkore/kimage.sh:205 kk._img__dump, 309 kk._img__inv, 864 kk._img__m1scan, 910 kk._img__passigns, 938 kk._img__words, 1539 kk._img__vdelta, 1705 kk._img__fdelta, 2630 kk._img__text | `local LC_ALL=C` | write (callers run them with `2>/dev/null`) | silent; the function runs in the readonly locale (declare -p / %q quoting, `${#}` counts, patterns): a compare with the fresh processes' C-locale dumps can differ -> a refusal (a hold), not a wrong image as far as R1 can see (not proved) | silent; after kk.image the caller's shell is left in C (foreground writer; the background writer is its own process) |
| H5 | kkore/kimage.sh:1310 kk._img__rbase | `local LC_ALL=C` | write (chained image; caller not redirected) | message on stderr during the write; as H4 | warning; shell left in C |
| H6 | kkore/ktool.sh:162 ktool._banner | `local LC_ALL=C` | `ktool.gnu FAMILY` (the GNU tool resolver; kcl's wrapper units), once per tool path per process | message; the slicing stays consistent (the subshell measures in the same locale): the banner is right | warning; shell left in C |
| H7 | kkore/ktool.sh:165 ktool._banner | `$(LC_ALL=C exec TOOL --version ...)` | as H6 | message on the caller's stderr (not inside the captured stderr: the banner is not polluted); the tool runs in the readonly locale | no warning (exec: no restore) |
| H8 | kkore/kimage.sh:184 kk._img_state | `declare -p IFS LC_ALL > FILE` | write | reads only | reads only |
| H9 | kkore/kuse.sh:1067 kk.localeDefault | `export LC_CTYPE=C.UTF-8` only when LC_ALL, LC_CTYPE, LANG are all empty | load (unit hooks) | not LC_ALL; a readonly empty LC_CTYPE would fail `export` with a message (edge, not LC_ALL) | n/a |

No plain `LC_ALL=` assignment exists in scope (the RA-1 abort cannot happen here). kklass has
none at all (kklass_decl.sh:269 is a message about binding `LANG|LC_*` as a property).

## 4. Proof material (card item 4)

Scripts in `docs/dev/read-audit-core/repro/` (each ends within 30 s; run from the kbool root;
Cygwin: `MSYS_NO_PATHCONV=1 C:/bin/cygwin64/bin/bash.exe -c 'export PATH=/usr/local/bin:/usr/bin;
unset MSYSTEM TMPDIR; cd /cygdrive/c/projects/kkbot/kbool && bash docs/dev/read-audit-core/repro/X.sh'`).

kkore and kbool.sh have **no B site**, so their repros are controls: `kkore_control.sh` shows the
merge happening in the riskiest kkore read and why it is harmless; `kbool.sh` has no read at all
(nothing to run). `kkore_lcall.sh` is the item-3 proof (H1).

### kklass_kkp.sh (B, kkp.compile:355)

```
bash 5.2.21(1)-release  LC_ALL=C.UTF-8
TCnt: Value=1, Increment, GetValue = 1 (want 2)
  translated body lines with the increment: 0 (want 1)
bash 5.3.15(2)-release  LC_ALL=C.UTF-8
TCnt: Value=1, Increment, GetValue = 2 (want 2)
  translated body lines with the increment: 1 (want 1)
```

### kklass_loadobjects.sh (B, loadObjects:583 and fromString:150)

```
bash 5.2.21(1)-release  LC_ALL=C.UTF-8  file: 3 records
loadObjects: 2 objects (want 3)
  TRec_loaded_0 id=1 name=$'Jos\351\nTRec:2:Ann'
  TRec_loaded_1 id=3 name=Bob
fromString TRec:9:Jos<E9>: name=$'Jos\351\n' (want $'Jos\351')
bash 5.3.15(2)-release  LC_ALL=C.UTF-8  file: 3 records
loadObjects: 3 objects (want 3)
  TRec_loaded_0 id=1 name=$'Jos\351'
  TRec_loaded_1 id=2 name=Ann
  TRec_loaded_2 id=3 name=Bob
fromString TRec:9:Jos<E9>: name=$'Jos\351' (want $'Jos\351')
```

### kkore_control.sh (control: kkore's A reasons; kklass here-string splits)

```
bash 5.2.21(1)-release  LC_ALL=C.UTF-8
(1) plain line read: MERGED; pline ok; pl[0]=1765000000 pl[1]=000000012345 pl[3]=/home/u/kbool pl[8]=rh42; last file=$'/home/u/caf\351\n__kk_img_key=k1 __kk_img_nonce=abcd1234'
(2) here-string splits: 2 fields, last=$'/home/u/caf\351\n'; 4 path parts, last=$'caf\351\n'
(3) control, LC_ALL=C prefix: one-line
bash 5.3.15(2)-release  LC_ALL=C.UTF-8
(1) plain line read: one-line; pline ok; pl[0]=1765000000 pl[1]=000000012345 pl[3]=/home/u/kbool pl[8]=rh42; last file=$'/home/u/caf\351'
(2) here-string splits: 2 fields, last=$'/home/u/caf\351'; 4 path parts, last=$'caf\351'
(3) control, LC_ALL=C prefix: one-line
```

(1): the merge is real on 5.2 but only the last file field grows; every field the callers use is
intact. (2): the `<US>` split of a site is safe here only because real sites end in `:LINE`
(this sample has no `:LINE`, to show the mechanism); the `/` split of a path is the B rows
kklass.sh:428 and kklass_compiler.sh:60/77/78.

### eof_lead_lf.sh (the §0 fact) — output in §0.

### kkore_lcall.sh (item 3, H1)

```
bash 5.2.21(1)-release
  normal: rc=0 why=[] last file=/home/u/café.sh; length of e-acute before/after: 1/1
  readonly: kkore/kimghit.sh: line 964: local: LC_ALL: readonly variable
  readonly: rc=1 why=[not an image of format v1, or its header is incomplete] last file=''; length of e-acute before/after: 1/1
  rejected: probe: line 6: warning: setlocale: LC_ALL: cannot change locale (xx_YY.UTF-8): No such file or directory
  rejected: probe: line 14: warning: setlocale: LC_ALL: cannot change locale (xx_YY.UTF-8): No such file or directory
  rejected: rc=0 why=[] last file=/home/u/café.sh; length of e-acute before/after: 1/2
```

Git-bash 5.3.15 gives the same three outcomes (the line-6 warnings are the probe's own `export`;
line 14 is the return of kk._image__hdr).
