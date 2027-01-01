# tools/bench — kklass call-path and kcl fv screen benchmarks

Measures what one kklass method call costs (plain function, 1 and 14 fields,
a long body, `inherited`, a nested call, a property read, `new` + `delete`),
whether a long process slows down (the drift cases), and what the screen
actions of a kcl `fv` TUI cost (the fv suite: the screen buffer; the fvviews
suite: the application, inside `app.Run`; the kfm suite: the file manager
kfm). Every measurement runs in a
fresh bash process; several kbool trees ("sides") can be measured side by side,
with rounds interleaved over the sides so that machine noise hits all of them
alike.

| file | what |
|---|---|
| `cases.sh ROOT CASE [N]` | one kklass case in this process; prints `NAME MICROSECONDS` lines |
| `fvcases.sh ROOT CASE [N]` | one fv case in this process (ROOT's `kcl/fv.video`); prints `LABEL MICROSECONDS` lines and `# note` lines |
| `fvviewcases.sh ROOT CASE [N]` | one fvviews case in this process (ROOT's `kcl/fv.app`, `fv.views`, `fv.menus`); prints `LABEL MICROSECONDS` lines and `# note` lines (`# calls` / `# writes`) |
| `imgcases.sh ROOT CASE [N]` | one image case (kkore's `kk.image`, ROOT's `kcl/fv.dlg`): starts in fresh processes; prints `LABEL MICROSECONDS` lines and `# note` lines |
| `fvservecases.sh ROOT CASE [N]` | one fvserve case (ROOT's `bin/fvserve`, headless, as a coprocess); prints `LABEL MICROSECONDS` lines and `# note` lines |
| `tpipecases.sh ROOT CASE [N]` | one tpipe case (ROOT's `kcl/tpipe`): microseconds per record of one sink or a bare read loop over a fixed producer; prints `LABEL MICROSECONDS` lines and `# note` lines (locale, bash, whether the `LC_ALL=C` prefix path is taken) |
| `kfmcases.sh ROOT CASE [N]` | one kfm case (ROOT's `bin/kfm`, `kcl/fv.fm`): spawned starts, or keys inside the running kfm in this process; prints `LABEL MICROSECONDS` lines and `# note` lines |
| `bench.sh [opts] NAME=ROOT... -- SUITE...` | the driver: suites `call`, `drift`, `fv`, `fvviews`, `image`, `fvdlg`, `fvserve`, `tpipe`, `kfm`; a Markdown report |
| `prepare.sh DEST SPEC...` | builds sides: kbool copies with kklass, kcl and/or kkore at a ref (`pointer` = as checked out), optionally patched from `variants/` |
| `ci.conf` | what `.github/workflows/bench.yml` runs on a push to the `perf` branch |

Local use, from the kbool root:

```bash
bash tools/bench/bench.sh --rounds 3 cur=. -- call drift
bash tools/bench/prepare.sh /tmp/sides old=main cur=pointer   # prints the side arguments
bash tools/bench/bench.sh old=/tmp/sides/old cur=/tmp/sides/cur -- call
```

`--n N` sets the calls (call, drift), actions (fv, fvviews), records (tpipe) or starts (image) per
measurement; without it call and drift take 2000, fv and fvviews 10, tpipe 20000, image 5
(fvdlg: 5 starts; fvserve: 20 round trips per latency row; kfm: 10 keys or paints, half
as many starts).

## Sides: `prepare.sh` specs

```
SPEC = NAME=PIN[,PIN...]      PIN = [SUB@]REF[+PATCH]
```

* `SUB` is `kklass` (the default: a bare `REF` pins kklass, as before), `kcl` or
  `kkore` (the image suite);
* `REF` is `pointer` (the submodule as checked out here) or any ref of the
  submodule's origin (a commit already present is used without a fetch). A
  short sha works only where that commit is already present: CI's submodules
  are shallow, so there give a branch, a tag or a full 40-character sha;
* `PATCH` is a file under `tools/bench/variants/`, applied to that submodule
  with `patch -p1`;
* a submodule no pin names stays as checked out.

```bash
bash tools/bench/prepare.sh /tmp/sides old=v0.1.1 cur=pointer                 # kklass refs
bash tools/bench/prepare.sh /tmp/sides p1a=kcl@848c725 cur=pointer            # kcl refs (fv; short sha: local only)
bash tools/bench/prepare.sh /tmp/sides both=v0.1.1,kcl@main                   # both pinned
```

Each side's `.bench_rev` names its kklass (line 1), its kcl (line 2,
`kcl <sha> <subject>`) and its kkore (line 3, `kkore <sha> <subject>`); the
report's header shows them (a patched pin ends in ` +PATCH`).

### Variants (`variants/`)

| file | applies to | what |
|---|---|---|
| `lazy_nohints.patch` | kcl | removes every `kk.lazy --eager` line (fv.dlg.sh's two, the `--own` one included, and fv.serve.sh's) and their comments: every class of the fv.dlg / fv.serve images lazy (LAZY_PLAN §7.3, hint set N) |
| `lazy_fullhints.patch` | kcl | fv.dlg.sh's two lines (the plain one and the `--own` one, §7.9) become one plain line naming the classes every fvdlg dialog makes, `kk.lazy --eager TDlgApp TDesktop TBackground TDialog TFrame TWindow` (§7.3, hint set B, option (b); the ancestors follow). A plain directive holds for every image that loads fv.dlg, so fv.serve's image makes them eager too: `srv.start.hello.lazy` shows that cost |

```bash
bash tools/bench/prepare.sh /tmp/sides nohints=kcl@pointer+lazy_nohints.patch cur=pointer full=kcl@pointer+lazy_fullhints.patch
```

## The fv suite

Screen-level scenes on the `kcl/fv.video` screen buffer, fv.video calls only
(rows are formatted before the timing). Frames go to `/dev/null` through
`FV_VIDEO_OUT_FD`; `initVideo` is never called, the terminal is not touched.
The scene is a two-panel file manager: per panel a box-drawing frame with a
title (`writeCStr`) around a list of 400 names, one `writeBuf` per row (name,
size, at 200 columns a date; every sixth name Cyrillic), the active panel's
selected row, and a status line (`writeCStr`).

| action | what is timed (mean of N, one process) |
|---|---|
| `W.paint` | cold first paint: `initScreen` + the whole scene + `updateScreen`; initScreen empties the text caches, and before each run (untimed) the bench also empties the caches initScreen keeps — fv.video's private class cache `__FV_VS_CC`, 16-colour map `__FV_VS_N16` and stored default palette `__FV_VS_CPAL` / `CSG16` / `CSG256` |
| `W.down` | the selection one row down: 2 `writeBuf` + `updateScreen` (partial) |
| `W.scroll` | the selection on the last row, the list moves one name: every row of the panel written again + `updateScreen` |
| `W.tab` | the selection to the other panel: 2 `writeBuf` + `updateScreen` |
| `resize.A-B` | `resizeScreen` to the other size + the whole scene + `updateScreen` (80×24 ↔ 200×50, both painted once before) |
| `wide.W.*` | `paint`, `down`, `scroll` with every other name CJK, Hangul or emoji (2 cells per character) |

`W` is `80x24` or `200x50`. The cases (fresh processes) are `fv-80`, `fv-200`,
`fv-resize`, `fv-wide-80`, `fv-wide-200`. Before the timing each case runs the
scene and every action once in a subshell with fv.video's error output on; an
error stops the case (rc 3, shown as `!!` in the report). A kcl whose fv.video
has no wide characters (before kcl P1b; checked by behaviour: `strWidth` of a
CJK character is not 2) gives `-` and a note for the wide rows. The caller's
locale does not matter (widths come from `fv.video.strWidth`, in fv.video's own
locale); ASCII mode (`FV_ASCII=1` in the environment, or no UTF-8 locale at
all) is measured, every row included, with a note. A caller locale that does
not exist (an uninstalled `LANG`) is replaced by `LANG=C`, with a note: bash
keeps the previous locale when a restore of `LC_ALL` to such a name fails, so
fv.video's own locale switches would leave the shell's locale changing from
call to call. The report shows ms
per action, the median of the rounds (min-max), and every side's ratio to the
first.

Compare kcl refs:

```bash
bash tools/bench/prepare.sh /tmp/sides old=kcl@main cur=pointer
bash tools/bench/bench.sh --rounds 5 old=/tmp/sides/old cur=/tmp/sides/cur -- fv
```

## The fvviews suite

The application layer of the `kcl` `fv` TUI (`fv.views`, `fv.menus`,
`fv.app`; kcl fv P2), headless (`FV_APP_HEADLESS=1`, frames to `/dev/null`).
The scene is the P2 design's (§3.1): `TMyApp` (a `TApplication` whose
`HandleEvent` override calls `inherited`, as FV programs do; it also takes
Ctrl+L as "redraw everything"), the desktop, two windows side by side (half
the screen wide, the desktop's height), each with a list stand-in
`TTestList` (a `TView` with TView's default `EventMask`: `Draw` = one
`fv.views.writeLines` call for its visible rows, as kcl P3's lists draw;
kbDown = two `drawPart`s, kbPgDn = a new page and `drawView`), and the status
line. A kcl without `writeLines` (before kcl fv D21 stage E) gets the old
stand-in, one `writeLine` per row. **Every action runs inside `app.Run`**: its
keys (xterm bytes, SGR mouse reports) are written to a file read through
`FV_KEY_FD` and `fv.drivers.getEvent`, as a program reads its terminal. One
measurement is one Run over the action's keys repeated N times, minus a Run
without them (the Run, Alt-X and any prefix / suffix cancel out), divided by
N.

| action | what is timed |
|---|---|
| `W.paint` | the first paint from `Run` (decision D18): before each Run, untimed, the application's `InitScreen` (a fresh buffer, nothing shown) and its "not shown yet" state (fv.app private state, reached into on purpose) |
| `W.paint+init` | the same with `InitScreen` inside the timed window and fv.video's per-process caches emptied before it (the fv suite's cold paint) |
| `W.redraw` | Ctrl+L → `fv.views.redraw $FV_APP` (every cell sent again) |
| `W.down` | kbDown to the focused stand-in: two rows |
| `W.pgdn` | kbPgDn: every row of the stand-in with new texts |
| `W.tab` | F6 → the status line → `cmNext` → the other window (both frames change; the window brought to the front is repainted where the other's shadow covered it) |
| `W.tab-in` | kbTab between two controls inside the focused window (a one-row second stand-in is inserted for this action only) |
| `W.click` | a mouse press + release on the other window, alternately on each |
| `W.move` | one keyboard drag step: Ctrl+F5 (`cmResize`) once, then Right / Left alternately, Enter after. A mouse drag read from a file is not measured per step: fv.views drains the waiting moves and draws the last (design R10) |
| `W.grow` | the same with Shift+Right / Shift+Left |
| `W.pgdn-cyr`, `W.pgdn-cjk` | `W.pgdn` with non-ASCII names on fresh pages (kcl fv P3 design §8.2): `Отчёт_квартал_N.txt   SIZE`, or 4 CJK characters + `_N.txt   SIZE`, padded with blanks to the row's cells; every PgDn shows rows fv.video's text cache never saw (the P3 levers 10.11 / 10.12). Timed after every other action of the case, so that theirs stay comparable with runs from before these two |
| `overlap.80x24.*` | `tab`, `click`, `move` with the second window over half of the first (the window brought to the front is repainted whole) |
| `resize.A-B` | `cmResizeApp` 80×24 ↔ 200×50 through the real event path: fv.video's resize flag set before the Run, its size source `fv.video.querySize` overridden (the documented hook), one resize per Run |
| `p2.80x24.paint`, `.paint+init` | the P2 scene of D18's first-paint gate: the tests' two overlapping windows (2 1 40 20, 30 5 70 22) with a plain `TView` leaf each, no lists |
| `W.list.down.KIND` | kcl P3 stage 3b's list scene (design P3 §8, §9.2): the application `TListApp` (as `TMyApp`, and F12 / F11 move the list to a **fresh page** — `TopItem` 400 items further than before, the focus on its top / bottom row — rows fv.video's text cache never saw), the left window a `TListViewer` of 60 000 items with its standard vertical bar (FV's file panel; a plain window's palette, D25), the right one the stand-in. KIND = the names: `ascii` `file_report_N.txt   4096`, `cyr` `Отчёт_квартал_N.txt   4096`, `cjk` 4 CJK characters + `_N.txt   4096`. `down`: prefix F12, Down inside the page (rule 4: one `drawPart` over the two rows) |
| `W.list.down-edge.KIND` | prefix F11, Down at the bottom row: a scroll by one (one fresh row; the bar's indicator when it moves) |
| `W.list.pgdn.KIND` | prefix F11, PgDn: every page fresh |
| `W.list.wheel.KIND` | prefix F12, a wheel-down report over the list: a scroll by one |
| `W.list.click.KIND` | prefix F12, a press + release on the list's row 3 / row 8 alternately |
| `W.list.end-home.KIND` | End / Home alternately (the last and the first page, cached) |
| `W.list.pgdn-marks` | prefix F11, PgDn (ascii) with every other item marked (`Marks`, D26: read inline; design §5 wants ≤ 1.05 × `list.pgdn.ascii`) |
| `W.standin.down`, `W.standin.pgdn` | after F6 (untimed) to the stand-in window: its Down / PgDn, the D21 numbers in the list's process (the design's same-process calibration) |
| `W.standin.pgdn-cjk` | the stand-in's PgDn while the list beside it shows the `cjk` names (kcl P3 3v): the stand-in's rows share the screen rows with wide cells, so its writes and the frame take the wide paths (needs a UTF-8 locale, as `cyr` / `cjk`) |
| `dlg.80x24.open-close` | kcl P3 stage 3c's dialog scene (design P3 §8.3, §9.2): the `views-80` scene with `TDlgApp` (as `TMyApp`; F2 runs the pre-built test dialog modally in the desktop, F3 the pre-built paint dialog, F4 builds the 8-control dialog, runs it and destroys it). The test dialog is 60 × 14, the design's 8-control dialog: two input lines (MaxLen 255) with their labels, check boxes (3), OK (default), Cancel, Help (kcl P3 3d; before 3d a static text and radio buttons stood in the input lines' places: the row names stayed, the numbers are not comparable across that change). `open-close`: F2 + Ctrl+F4 (cmCancel), the pre-built dialog opened and closed |
| `dlg.80x24.tab` | prefix F2, Tab between the dialog's controls (the focus, the labels' Light, the default button's look), suffix Ctrl+F4 |
| `dlg.80x24.key` | prefix F2, a plain key nobody takes (`x`: the focused check boxes have no `x` item, the labels and buttons are skipped by the hot-key map), suffix Ctrl+F4 |
| `dlg.80x24.fkey` | the same with F9 (no hot letter at all: every mapped control skipped) |
| `dlg.80x24.paint` | prefix F3, F3 inside the paint dialog (a `TDialog` class whose `HandleEvent` override draws it on F3: `drawView`, the dialog's full draw), suffix Ctrl+F4 |
| `dlg.80x24.build-run-destroy` | F4 + Ctrl+F4: the 8-control dialog built (9 objects), run, closed and destroyed |
| `dlg.80x24.type` | kcl P3 3d (design P3 §8.3's typing rows): prefix F2 with the first input line the dialog's Current, typing `a` / `b`, suffix Ctrl+F4. The line's text is selected as the dialog opens (FV's SelectAll on focus), so each Run's first key replaces it. `# calls` 0, `# writes` 1 (one `writeLine` per key) |
| `dlg.80x24.type-cyr` / `type-cjk` | the same with `ж` / `ы` and `中` / `文` (a UTF-8 locale needed; none: a note, no rows) |
| `dlg.80x24.type-back` | prefix F2, `a` and Backspace alternately |
| `dlg.80x24.type-scrolled` | prefix F2 + End over a 70-character line (set before each measurement): typing `a` / `b` into a scrolled line |
| `dlg.80x24.shift-left` | the same line: Shift+Left, extending the selection (`# writes` 1) |
| `dlg.80x24.tab-20` / `type-20` | kcl P3 3g (design P3 R1): the 20-control dialog (76 × 21: a labelled input line, check boxes, labelled radio buttons, six more labelled input lines, OK / Cancel / Help; pre-built, F12 runs it): prefix F12, Tab between its controls / typing `a` / `b` into its first input line, suffix Ctrl+F4. Compare with `tab` / `type`: the hot-key map keeps keys off the extra controls (kcl `fv.dialogs/tests/013_CallBudget.sh` checks the counts against the 8-control dialog); a focus change still reaches every label (FV's focus broadcasts), without a write |
| `dlg.80x24.history-open-close` | kcl P3 3h (design P3 §15): prefix F7 (the pre-built history dialog: an input line with its `THistory`, 10 strings in its list), Down on the line (the line's text recorded, the history window built — window, frame, two bars, viewer — and run modal), Esc (closed, destroyed), suffix Ctrl+F4. Esc goes in as its CSI u form `ESC [ 27 u` (a bare ESC followed by the next key's ESC reads as Alt + that key). `# calls` 10 (the constructors), `# writes` 16 |
| `dlg.80x24.msgbox.e2e` | kcl P3 3e (design P3 §6, §9.2): F8 makes `TDlgApp` call `fv.msgbox.messageBox` (Error, OK: the 40 × 9 box centred on the desktop, its text and button built, run modal, closed by Ctrl+F4, destroyed) — a real message box end to end. `# calls` 13, `# writes` 15 (design §8.1's limit 16 / 20) |
| `dlg.80x24.msgbox.standin` | F11: the design's stand-in of the same box (M3: the dialog, the text and the OK button built by hand, `execView`, Ctrl+F4, destroyed), kept beside `msgbox.e2e` for comparison: the difference is fv.msgbox's own work (checks, the name, the format) |
| `menu.80x24.open-drop-close` | kcl P3 3f (design P3 §8.4, §9.2): FV's layout with a bar (D23: `fv.menus.menuBar` before the windows, the desktop from row 1), the `views-80` scene's two stand-in windows below it, `TMyApp`. The File box is 28 × 12 with a shadow (10 items, each with a help context and a hint in the status line's table; Exit is Alt+X `cmQuit`, so the Runs' Alt-X quits through the bar as in FV). F9 stands for "the user pauses": the case's event hook turns it into an idle tick (evNothing + the application's Idle, as fv.app's GetEvent does on a timeout), so the status line's hint follows the menu. The unit: F10, F9, Down, F9, Esc (`ESC [ 27 u`), F9 — the status line → `cmMenu` → the bar run modal by the application → the box dropped by the bar's owner and destroyed → Esc closes the box and the bar (FV). `# calls` 22 (2 F10 + 2 `cmMenu` + the focus broadcasts to `TMyApp` + the box's constructor / destructor), `# writes` 11 (design §8.1's limit 24 / 28) |
| `menu.80x24.down` | prefix Alt+F F9 (the File box at once: the bar's Default moves from Run to Run), a highlight move (Down, F9: two one-row `drawPart`s + the status line's new hint), suffix Esc F9. `# calls` 0, `# writes` 3 (limit 2 / 3) |
| `menu.80x24.down-nohint` | the same in the Edit box (prefix Alt+E F9): no hint change, no status line redraw. `# writes` 2 |
| `menu.80x24.idle` | prefix Alt+F F9, an F9 alone: the idle tick's own cost (the key, Idle, the status line's Update without a change), the part of `down` / `down-nohint` that is not the move. `# writes` 0 |
| `paint.80x24.paint`, `.paint+init` | the two-panel scene with a real list in each window (60 000 items, standard bars; the inactive panel's bar hidden: FV ShowSBar) at 80×24: **F-1's P3 number** (design §8.5, D31: ≤ 15 ms on CI; `p2.80x24.paint` with the stand-ins is the "today" number) |
| `paint.200x50.paint`, `.paint+init` | the same scene at 200×50 |

The cases are `views-80` and `views-200` (every `W.*` action at 80×24 /
200×50), `views-overlap-80`, `views-resize`, `views-p2-80`, and (kcl P3
3b) `views-list-80` / `views-list-200` (the `W.list.*` and `W.standin.*`
actions at 80×24 / 200×50; `cyr` / `cjk` need a UTF-8 locale, else a note)
and `views-paint-80` / `views-paint` (`paint.80x24.*` / `paint.200x50.*`),
and (kcl P3 3c) `views-dialog-80` (`dlg.80x24.*`), and (kcl P3 3f)
`views-menu-80` (`menu.80x24.*`).
A kcl without `TListViewer` (before P3 3b) prints a note
and no rows for those four; a kcl without `fv.dialogs` (before P3 3c) a
note and no rows for `views-dialog-80`; a kcl without `TInputLine` (before
P3 3d) no typing rows (nor `tab-20` / `type-20`); a kcl without `THistory` (before P3 3h) no
history row; a kcl without `fv.msgbox` (before P3 3e) no msgbox rows; a kcl
without `TMenuBar` (before P3 3f) a note and no rows for `views-menu-80`. The list actions' check pass counts what follows
the prefix only (F12 / F11 zero the counters: the jump's own draws differ
from run to run, the bar's indicator moving or not). Before the
timing each action runs once with kklass's dispatchers and fv.video's writes
wrapped in counting shims (as `kcl/fv.views/tests/fvw_testlib.sh` does), and
its effect is checked (the focused row moved, the other window focused, the
bounds changed, ...): the report lists `# calls ACTION N` and `# writes
ACTION N` per side under the table (`# writes` counts one write per list a
Draw paints since D21 stage E — `fv.video._wrows`, the call under
`writeLines` — where the old stand-in counted one per row: at 80×24 paint /
redraw 49 → 9, pgdn 21 → 1, move 27 → 7; at 200×50 paint / redraw 101 → 9,
pgdn 47 → 1; `# calls` unchanged; `pgdn-cyr` / `pgdn-cjk` count 1 write
since kcl fv P3 stage 3a-1, where an older kcl adds one `writeBuf` per fresh
non-ASCII row); an error output, a missing effect or a
Run ended by the end of input stops the case (rc 3, `!!` in the report).
Keys waiting in a file leave no idle tick between them, so the Idle work a
window switch causes at the terminal's next pause (the `cmCommandSetChanged`
broadcast, 2 dispatches through `TMyApp`) is not part of `tab` / `click`.

```bash
bash tools/bench/bench.sh --rounds 5 cur=. -- fvviews
bash tools/bench/prepare.sh /tmp/sides old=kcl@main cur=pointer
bash tools/bench/bench.sh --rounds 5 old=/tmp/sides/old cur=/tmp/sides/cur -- fvviews
```

A kcl without `fv.app` (before kcl fv P2) stops each case with rc 2.

## The image suite

kkore's load image (`kk.image`, `kklass/docs/dev/archive/IMAGE_PLAN.md` §11) with
`kcl/fv.dlg` as the request. A **start** is a fresh process, `bash SCRIPT ROOT`,
whose script sources `kbool.sh`, runs the load and prints `$EPOCHREALTIME`:
**launch → return** is that mark minus the time taken before the spawn (bash's
own start included, its exit not). Every image lives in a temp folder
(`KBOOL_IMAGE_DIR`; bench.sh makes one with `mktemp -d` and removes it at the
end, a case run alone makes its own): the user's image cache is never read or
written. The caller's `KBOOL_IMAGE*` and `VERBOSE_KKLASS` are dropped; the
caller's locale is kept and named in a note (the hit path's text work costs
more under a UTF-8 locale). Before timing, an image is warmed (up to three
starts) and checked valid with `kk.image --path`; after a hit row, the image's
nonce shows that no start wrote it again.

| row | what is timed (mean of N, one process each unless said) |
|---|---|
| `image.hit.fvdlg` | `source kbool.sh; kk.image fv.dlg` through a valid image |
| `image.load.fvdlg` | the same with `KBOOL_IMAGE=off`, interleaved with the hits |
| `image.hit.fvdlg.dates` | Linux / macOS / BSD: the hit with `KBOOL_IMAGE_CHECK=dates` beside the default `stat` (the derived row shows the fork's share) |
| `image.bash`, `image.kbool` | references: a bare bash start; a start that only sources `kbool.sh` |
| `image.hit.chain` | `kk.uses tstringlist; kk.image fv.dlg` through a valid chained image |
| `image.load.chain` | the same with `KBOOL_IMAGE=off` |
| `image.load.tstringlist` | `kk.uses tstringlist` alone |
| `image.check` | in a fresh process after `source kbool.sh`: the first `kk.image --path fv.dlg` — the hit path's checks (kimghit.sh parsed, prep, key, header, edges, staleness, the clash and base checks) without the source of the image and the hooks |
| `image.check.warm` | the same call repeated in one process (calls 2..N+1) |
| `image.check.chain` | the first call after `kk.uses tstringlist` |
| `image.check.dates` | Linux / macOS / BSD: `image.check` with `KBOOL_IMAGE_CHECK=dates` |
| `image.miss.fvdlg` | a first start with an empty image folder: the normal load, then the writer (one start per measurement); `image.miss.fvdlg.PART` = the writer's own profile (before, load, delta, simulation, text, write, rename, total; through the `__KK_IMG_PROF` seam of `kkore/kimage.sh`) |
| `image.miss.chain` | the same on top of `kk.uses tstringlist` (`.PART` adds the fresh-process simulation) |
| `image.body.whole` | in a fresh process after `source kbool.sh`: the fv.dlg image sourced in one function as `kk._image_hit` does (no hooks) — an in-process duration, not a start (`imgbody.sh`) |
| `image.body.head`, `.funcs`, `.scalars`, `.arrays`, `.classes`, `.tail` | the same image split by kind, the parts sourced in that order in one process: header + `#V` + undo lists; function texts; scalar variables; arrays that are no class tables; class tables (`<Class>_*`) + kklass's globals; readonly flags + kkore registration + hooks list + end mark |
| `image.body.hooks` | the settings hooks after the parts (`kk._image_hook` per entry) |
| `image.body.arrays.compound`, `image.body.classes.compound` | another process: those two parts with every array folded into `X=([k]=v …)` (non-plain or empty keys and values with `\r` stay per element, on every runtime; the tail never) — what a compound image format would give; notes check that the split and the compound loads equal the whole load (`declare -p` of the `#V` names, `declare -f` of the functions) |
| `image.alt.first`, `image.alt.start` | two scripts in two folders alternate over 10 starts (the second folder holds a copy of `fv.dlg.sh`, so its request is another image): the mean of starts 1–2 (the two misses) and of starts 3–10 (hits); a note counts the images written in starts 3–10 (must be 0) |
| `image.hit.fvdlg.lazy` | `image.hit.fvdlg` through the **lazy image** (`KBOOL_IMAGE_LAZY=on`, format v2: the start creates only the eager classes, the others ride as texts evaluated at their first use), interleaved with the eager hit |
| `image.hit.fvdlg.lazy.msgbox` | the lazy hit, then `kk._lazy_need` of the classes `fvdlg --msgbox` makes that are still lazy (`TDlgApp TDesktop TBackground TDialog TFrame TStaticText TButton`, in that order; ancestors load with their class): the start plus what a msgbox loads later — the row the flip rule reads |
| `image.hit.fvdlg.msgbox` | its eager twin: the same script through the v1 image (nothing lazy, no load), interleaved |
| `image.check.lazy` | `image.check` of the v2 image (its clash check also covers the stub names); the check rows are interleaved |
| `image.miss.fvdlg.lazy` | `image.miss.fvdlg` with `KBOOL_IMAGE_LAZY=on`: the v2 writer, whose simulated start loads every lazy class; `.PART` as above plus `.lazy` (choosing the lazy classes and making their texts; a note says how many of how many classes are lazy) |
| `image.body.lazy` | the v2 image sourced whole in the same loader as `image.body.whole` (no hooks) |
| `image.body.lazy.msgbox` | the same plus `kk._lazy_need` of the classes `fvdlg --msgbox` makes that are still lazy after the source, in the order it makes them (`TDlgApp TDesktop TBackground TDialog TFrame TStaticText TButton`; an eager one is never timed, ancestors load with their class), one process |
| `image.body.lazy.perclass` | `(lazy.msgbox − lazy) / L`, L = the lazy classes those calls loaded (a note names them): one class's lazy load — the eval of its `declare -g` one-statement text plus the loader |
| `image.body.eager.perclass` | the same L classes cut from the v1 image (the variable blocks as the writer wrote them, element lines, and the function texts — exactly the names their lazy texts define), sourced alone in another process, / L: their share of the eager body. The cut is checked like the split (`declare -p` / `declare -f` of those names after the cut and after the whole v1 image) |

Lazy images (`kklass/docs/dev/archive/LAZY_PLAN.md` stage L3): every row of the image,
fvdlg and fvserve suites runs with `KBOOL_IMAGE_LAZY=off` (format v1: the rows
keep their meaning now that kkore's default is on; flipped 2026-12-12), the `.lazy` rows with `on`.
The v2 image has its own key, so both images sit in the same folder and the
lazy row is measured in the same loop as its eager row. A lazy row is printed
only when its image says `# kbool image v2` on line 1 (a kbool without lazy
images writes v1 for both: a note instead); a lazy hit also checks once that a
start through it is a hit that leaves classes lazy (a note: how many), and its
nonce after the timing (written again: a note).

Derived rows (from the medians, per side): `image.hit.fvdlg / image.load.fvdlg`,
`image.hit.chain - image.load.tstringlist` and its ratio to `image.hit.fvdlg`,
and `image.hit.fvdlg - image.hit.fvdlg.dates` (the `stat` fork) where measured;
each lazy row over its eager row (`image.hit.fvdlg.lazy.msgbox /
image.hit.fvdlg.msgbox` — the flip rule's ratio —, `image.hit.fvdlg.lazy / image.hit.fvdlg`,
`image.check.lazy / image.check`, `image.body.lazy / image.body.whole`,
`image.body.lazy.msgbox / image.body.whole`, `image.body.lazy.perclass /
image.body.eager.perclass` — LAZY_PLAN §7.1's question, the shadow-proof
`declare -g` form against the element lines — and `image.miss.fvdlg.lazy /
image.miss.fvdlg`); `image.miss.fvdlg.total / 120 s` and
`image.miss.fvdlg.lazy.total / 120 s`: the writer against kimgbg's hard limit
for a background writer. They time an idle foreground writer; the real background
writer does the same work under nice and under the user's load (the L2 critic saw 72 s
grow to 125 s and be killed), so read ~0.5 as the warning level, not 1.
Notes: `image.forks.MODE` — the forks of one hit per check mode (`dates`,
`stat`, `hash`), counted from an xtrace whose `PS4` holds `$BASHPID` (a traced
line with another pid is a fork; a main-shell command word that is a file on
`PATH` is listed too), as `kkore/tests/023` counts them.

```bash
bash tools/bench/bench.sh --rounds 3 cur=. -- image
bash tools/bench/prepare.sh /tmp/sides i3=kkore@849161d cur=pointer   # kkore refs
bash tools/bench/bench.sh --rounds 5 i3=/tmp/sides/i3 cur=/tmp/sides/cur -- image
bash tools/bench/imgcases.sh . img-check 2                            # one case
bash tools/bench/bench.sh --rounds 3 nohints=/tmp/sides/nohints cur=/tmp/sides/cur full=/tmp/sides/full -- image fvdlg fvserve
```

A kbool without `kk.image` (no `kkore/kimghit.sh`) stops each case with rc 2.

## The fvdlg suite

The rows of `kcl/docs/dev/fv/P4_DESIGN.md` §6.2 (stage 4e); the targets are fixed
from one CI run of this suite. Three cases:

* **`dlg-proc`** — `bin/fvdlg` spawned headless (`bash ROOT/bin/fvdlg
  --fv-headless --fv-keys K --fv-size 80x24 --fv-out /dev/null --fv-times T
  WIDGET…`). The command's own marks (`--fv-times FILE`, `loaded`, `frame`,
  `exit`, each `NAME EPOCHREALTIME`) and the launcher's `EPOCHREALTIME` before
  the spawn and after it returned give the rows. `frame` = right after the
  first event read of the dialog's modal loop: the first paint of the screen
  holding the dialog is done, plus one key read from the key file (an
  infobox: its one paint). Every start of the case runs every row once
  (interleaved, so noise hits all rows alike); the command starts through
  `kk.image --background fv.dlg` (kk.image stage I5, IMAGE_PLAN §11), the
  images live in the image suite's temp folder, every background writer is
  waited for (its marker gone, at most 150 s; one still running then is
  stopped and named in a note).
* **`dlg-miss`** — the first call: `fvdlg.miss`, `fvdlg.miss.write`.
* **`dlg-inproc`** — one fresh bash that loads fv.dlg once and times N calls
  per widget (a stand-in for the fvviews harness, see below).

| row | what is timed (mean of N starts or calls unless said) |
|---|---|
| `dlg1.proc.W.image.frame` | launch → the `frame` mark, a hit (the image warmed first: a first call, its writer waited for, checked valid) — the **first frame**, the §6.2 target |
| `dlg1.proc.W.image` | launch → the launcher's mark after the command returned (bash's exit included): launch → **exit** |
| `dlg1.proc.W.frame`, `dlg1.proc.W` | the same with `KBOOL_IMAGE=off` (the plain load) |
| `dlg1.proc.msgbox.image.loaded`, `dlg1.proc.msgbox.loaded` | launch → `loaded` (bash's start and the load or the image) |
| `dlg1.proc.msgbox.image.lazy` (`.frame`, `.loaded`) | the msgbox hit through the lazy image (`KBOOL_IMAGE_LAZY=on`, v2; every other row runs with `off`), interleaved; its image is warmed by a first call whose background writer gets `__KK_IMG_BGLIMIT=600` and is waited for up to 620 s (the v2 writer is slower: its simulation loads every lazy class); the row only for a v2 image, a note when it was written again |
| `dlg1.proc.load` | a fresh bash that sources `kbool.sh` and runs `kk.uses fv.dlg`: launch → its last line |
| `dlg1.proc.bash` | a fresh `bash empty.sh`: launch → its last line (the reference the ratios use) |
| `fvdlg.miss` | the first call (an empty image folder): the plain load, the background writer started (one spawn per measurement) — IMG-D10: about the plain load, not the writer's seconds |
| `fvdlg.miss.write` | from the same launch until the writer has ended (its marker gone) |
| `dlg1.80x24.W.inproc` | one `fv.dlg.run --fv-headless …` call in the warm process (the application made, the dialog, the keys, everything deleted); one warm-up call first |
| `dlg1.80x24.W.session` | the same call inside one `fv.dlg.begin` … `fv.dlg.end` (the key file holds N+1 copies of the keys) |

W (spawned rows): `msgbox` (Enter), `menu` (Down Enter), `inputbox` (`xy`
Enter), `gauge` (stdin `30` `60` from a file, no keys: stdin's end ends it — its
launch → exit row includes that read, the frame row is the one that matters),
`textbox` (a 2 KB file, End Enter), `textbox.1m` (a 1,000,000-byte file of
80-byte lines, End Enter: the load of the text read). In-process rows: `msgbox`,
`inputbox`, `menu`. A kbool without `--fv-times` (before 4e) gets no `.frame` /
`.loaded` rows, one without `--gauge` / `--textbox` (before 4d) none of those
widgets.

Derived rows (from the medians, per side): per widget `dlg1.proc.W.image /
dlg1.proc.W` and `dlg1.proc.W.image - dlg1.proc.W.image.frame` (ms, first frame
→ exit); `dlg1.proc.msgbox.image.frame - dlg1.proc.bash` (ms: fv.dlg's own cost
over a bare bash); `dlg1.proc.msgbox.image.frame / dlg1.proc.msgbox.frame`;
`fvdlg.miss / dlg1.proc.msgbox`; `dlg1.proc.msgbox.image.lazy / dlg1.proc.msgbox.image`
and the same for `.frame` (not `.loaded`: the lazy classes load after that mark); and,
only when the `fvviews` suite ran in the
same run with `views-list-80` (its `80x24.standin.down` row, the stand-in),
`dlg1.80x24.W.inproc / 80x24.standin.down` and the same for `.session`
(§6.2: ≤ 14× / 17× and ≤ 9× / 12×). Targets (§6.2, CI Linux): the first frame
≤ 0.8 s plain, ≤ 0.3 s with the image.

```bash
bash tools/bench/bench.sh --rounds 3 cur=. -- fvviews fvdlg
bash tools/bench/fvdlgcases.sh . dlg-proc 3                            # one case
bash tools/bench/fvdlgcases.sh . dlg-inproc 3
```

## The fvserve suite

The rows of `kcl/docs/dev/fv/P5_DESIGN.md` §9.2 (stage 5c-3; the targets in
`kcl/fv.serve/README.md` "Cost" are fixed from one CI run of this suite).
`fvservecases.sh` drives `bash ROOT/bin/fvserve --fv-headless …` as a coprocess
(commands on its stdin, events on its stdout), started through `kk.image
--background fv.serve` (the image warmed and checked first; the images in the
image suite's temp folder; every background writer waited for). Where a row
needs the terminal's poll, the server's key input is a pipe held open
(`--fv-keys &5`, fed by a `cat` of a named FIFO the case writes — a FIFO as the
key fd itself is refused on the Windows runtimes, F-P5-3): the server then waits
with the adaptive timeout (0.05 s while active, 0.25 s after 2 s without input);
without keys it waits on stdin with a blocking read. The scene: a 50×10 dialog
with a static text, shown. Pauses are timed reads of a FIFO nobody writes (no
fork). Every session has a watchdog (150 s, `FVSERVE_BENCH_LIMIT`: TERM, then
KILL) and ends by `quit` → `bye` → the server reaped; a session that hangs fails
its case with a note, it is never waited on for ever. Four cases:

| row | case | what is timed (the mean of the measurement's samples) |
|---|---|---|
| `srv.start.hello` | `srv-start` | launch → the hello line read (no keys); then `quit`, untimed. (N + 3) / 4 starts |
| `srv.start.hello.lazy` | `srv-start` | the same through the lazy image (`KBOOL_IMAGE_LAZY=on`, v2; every other start runs with `off`), interleaved; warmed with `__KK_IMG_BGLIMIT=600`, its writer waited for up to 620 s; the row only for a v2 image; a note when either image was written again during the timing |
| `srv.cmd.frame.active` | `srv-active` | keys open, the server active: `set` of the text + `sync` in one write → the `sync` reply (the frame is drawn before it); a random 0–89 ms pause before each (the poll's phase). N round trips |
| `srv.key.event` | `srv-active` | F5 (`ESC [ 15 ~`, no view takes it) into the key FIFO → its `key` line (the `cat`'s hop included). N keys |
| `srv.batch.1000` | `srv-active` | 1000 `set` lines + `sync` in one write → the `sync` reply, per command |
| `srv.cmd.nop` | `srv-active` | 1000 `sync` lines in one write → the last reply, per command: the parse + dispatch floor (the client's reads of the 1000 replies overlap the server's work) |
| `srv.idle.cpu` | `srv-quiet` | keys open, 2.5 s pause (quiet), then the server's own CPU time (utime + stime of its pid: `/proc/PID/stat` on Linux and the Windows runtimes, `ps -o time=` on macOS) over the next 10 s, scaled to 10 s: **CPU ms per 10 s** of quiet (one 10 s period per round) |
| `srv.cmd.frame.quiet` | `srv-quiet` | after that quiet: 3 round trips as `.active`, each after a random 0–249 ms more, the 2nd and 3rd after 3 s of quiet again |
| `srv.python.sync` | `srv-python` | `examples/fvclient.py` (python3, else python, 3.8+; native Windows python gets Windows paths): `sync` → its reply, 10 × N round trips after 20 untimed; no keys, `KBOOL_IMAGE=off` (the start is not timed). No python 3.8+: a note, no row |

N (default 20) = round trips per latency row. Derived rows (from the medians,
per side): `srv.start.hello.lazy / srv.start.hello`; only when the `fvviews`
suite ran in the same run with `views-list-80`: `srv.key.event`,
`srv.batch.1000` and `srv.cmd.nop` / `80x24.standin.down` (§9.2: the key ≤ 2×,
the batch ≤ 0.6×; nop logged). The
latency rows are wall time dominated by the poll and the runner's timer, so
they get absolute targets. One round takes about 30 s on a Linux runner
(`srv-quiet` ~22 s of it), so ROUNDS=5 adds ~2.5 min to a row.

```bash
bash tools/bench/bench.sh --rounds 3 cur=. -- fvviews fvserve
bash tools/bench/fvservecases.sh . srv-active 10                      # one case
```

## The tpipe suite

What the sinks of kcl `tpipe` cost per record, and what the `LC_ALL=C` prefix
adds on bash 5.1 / 5.2 (kcl read audit R2): on those versions `read` in a UTF-8
locale takes a lone UTF-8 lead byte and the delimiter after it as one character,
so tpipe's sinks (`each`, `toList`, `first`, `count`) read under an `LC_ALL=C`
prefix there; on bash 5.3 they never do. Pin kcl in `SIDES` (the commit before
the change as the first side, e.g. `old=kcl@<full sha> cur=pointer`) and read the
5.1 / 5.2 rows against the 5.3 ones. `tpipecases.sh` loads ROOT's
`kcl/tpipe/tpipe.sh`, runs in `LC_ALL=C.UTF-8` (the first UTF-8 locale found when
there is no such one: the prefix is only taken in a UTF-8 locale) and says in its
`#` notes which locale and bash it used and whether this tpipe takes the prefix
path there. One fixed producer serves every row: a function whose single builtin
`printf` writes N short ASCII lines (`r0` .. `rN-1`) through a process
substitution; each case measures one call (or loop) over N records, after one
untimed warm-up call over three records, and divides by N. Four cases:

| row | case | what is timed (microseconds per record) |
|---|---|---|
| `tp.each` | `tp-each` | `TPipe.each` with a no-op plain function callback |
| `tp.count` | `tp-count` | `TPipe.count`: the loop alone, no callback |
| `tp.toList` | `tp-tolist` | `TPipe.toList` into a minimal kklass class whose `Add` does nothing. It adds one kklass instance call per record to the `each` loop: that dispatch (hundreds of microseconds on a slow runner) dwarfs the prefix, so this row shows the prefix as a small share of a big number and carries more noise than the others |
| `tp.bare` | `tp-bare` | the reference: a bare `while IFS= read -r line; do n=$((n+1)); done < <(producer)` in the run's locale, no prefix |
| `tp.bare.C` | `tp-bare` | the same loop with `LC_ALL=C` as a prefix on every `read`: the prefix's price without tpipe |
| `tp.producer` | `tp-bare` | the producer alone, into `/dev/null`: reported, not subtracted (the producer runs in another process, overlapping the reader, so the sink rows do not contain it) |

`--n N` = records per measurement (default 20000: the 5.1 / 5.2 prefix is a few
microseconds per record, a call is above timer noise, a row stays under a few
seconds). Each sink's record count is checked against N (a wrong count fails the
case). The table shows the median of the rounds in microseconds per record
(min-max) per side and each side's ratio to the first; the derived rows (per
side, from the medians) are `tp.each` / `tp.count` / `tp.toList` minus `tp.bare`
(the sink's overhead over a bare loop, microseconds per record), the same
divided by `tp.bare`, and `tp.bare.C - tp.bare` (the prefix itself). What to
read: on bash 5.1 / 5.2 the `cur` / `old` ratio of `tp.each` and `tp.count` is the
prefix's price, on 5.3 it is about 1.00; `tp.bare.C - tp.bare` is the same price
without tpipe's own work. One measurement takes about N x 50 us on a slow
runner (about a second); a row (4 cases x sides x rounds, tpipe loaded in each
process) takes about a minute or two.

```bash
bash tools/bench/bench.sh --rounds 3 --n 5000 old=/tmp/sides/old cur=/tmp/sides/cur -- tpipe
bash tools/bench/tpipecases.sh . tp-each 5000                          # one case
```

## The kfm suite

The file manager `bin/kfm` (kcl `fv.fm`), the numbers for its targets (kcl
`docs/dev/fm/PLAN.md` §9). Pin kcl in `SIDES` (`old=kcl@<full sha> cur=pointer`).
`kfmcases.sh` measures the real kfm — its unit, its two panels, its painter —
headless (`--fv-headless`), 80x24 unless a row says otherwise. The starts are
spawned commands; every other case runs `fv.fm.main` in its own fresh process
(`KBOOL_IMAGE=off`), takes over where kfm starts its application's `Run` and
calls that `Run` once per measurement with the keys in a file: one action = the
Run with N keys minus the least of three Runs with only the quit key (F10), over
N.

| row | what is timed (ms) |
|---|---|
| `fm.start.frame`, `fm.start`, `fm.start.loaded` | launch of `bin/kfm` on two folders of 40 files, through a valid load image, to the first event read (both panels painted), to its exit after F10, to the unit loaded (`--fv-times`) |
| `fm.start.plain.frame`, `.plain`, `.plain.loaded` | the same with `KBOOL_IMAGE=off` |
| `fm.start.bash` | a bare `bash empty.sh`, launch to its own mark |
| `fm.paint`, `fm.paint.200x50` | the first paint, two panels of 100 files (as fvviews' `W.paint`): a repaint in a warm process, fv.video's caches filled; a process's very first paint costs about a tenth more |
| `fm.down`, `fm.scroll` | Down inside the page; Down on the bottom row (a row never shown before) |
| `fm.pgdn.ascii`, `.cyr`, `.cjk` | PgDn, every page never shown before |
| `fm.tab`, `fm.ins` | Tab to the other panel; Ins (mark, one down) |
| `fm.open.1k.first`, `.10k.first` | Enter on a folder of that many files, just made and never opened, to the painted panel: what one meets after unpacking an archive |
| `fm.open.1k`, `.10k` | the same folder again, the mean of 3 opens |
| `fm.open.100k` | one open per side and run (round 1), a first one: to compare with the `.first` rows; Linux only, empty files |
| `fm.open.100k.esc` | a second open, with an Esc typed as the read reaches its middle: from the Esc to the part read shown and the next key asked for. kfm looks for a key only between two slices (2,000 entries) of the read, never while it sorts: the row holds the rest of a slice and the sorting and painting of half the folder |
| `fm.sort.size.10k` | the order by size in the panel of 10,000 files. kfm has no key of its own for it, only its menu: F9 Down s minus F9 Down Esc |
| `fm.copy.1k`, `.10k` | F5, Enter on a folder of 10 x 100 (100 x 100) files of 0-1023 bytes, to the panels read again; not 10k on the Windows runtimes |
| `fm.copy.1k.cp`, `.10k.cp` | `cp -r` of the same folder, the mean of one before kfm's copy and one after it; an untimed `cp -r` comes first, so that all three read files that were read before |
| `fm.arc.open.zip.1k`, `.zip.10k`, `.tgz.1k` | Enter on an archive of that many files to the painted panel: one open, after an untimed one |
| `fm.arc.open.zip.1k.first` | the first archive since kfm's start: its plugin and the archive unit are loaded as well |
| `fm.arc.out.tgz`, `.zip` | F5, Enter on a file of 20,000 bytes in an archive of 50 such (1 MB), to the panels read again: unpacked, compared, in its place |
| `fm.arc.in.tgz`, `.zip` | F5, Enter: a 51st file into that archive, which is written anew and tested |
| `fm.arc.move.tgz` | F6, Enter: the file out of it, and deleted there |
| `fm.idle.cpu` | kfm's own CPU time (`times`) per 10 s without a key |

The derived rows: the first frame minus the bare bash (kfm's own cost), the start
through the image over the plain one, the first frame minus fvdlg's
`dlg1.proc.msgbox.image.lazy.frame` when the `fvdlg` suite ran too, the copy
minus `cp -r` (ms) and over it, the idle CPU over fvserve's `srv.idle.cpu` when
that suite ran.

After every timed Run the case checks kfm's state (folder, focus, top row, marks,
order; a copy's files: count, every size, sample contents, nothing left beside it) and
the screen as it was sent (every name of the page in its row). A key row runs
once untimed first: each time kfm asks for the next key, an update that changed
the screen was sent since the key before and no drawn row is still unsent. What
it timed did not happen, a time came out below that of a Run without the action,
a message box opened, something came on stderr: no rows, a message, rc 3 (a `!!` line in the report). A side without kfm, or with one too old for a
case: `-` and a note.

The `fm.arc` rows need what kfm needs for the archive, and a note says what is not there: GNU tar and gzip for
a tar.gz, 7-Zip for a change of a zip, 7-Zip or unzip to unpack one; a zip is opened without either. Of the runners'
rows the containers have mostly no 7-Zip. The archives are made once per case, before anything is timed: the
zips by the script itself (stored, not packed), the tar.gz by the tar that kfm takes. Each of the copies
is done twice, each time on a fresh copy of the archive just opened, and the second is timed; then the file that came out is
compared, and the archive has to have the file, or not, and as many others as before.

What the numbers do not contain: keys in a file leave no pause, so the idle work
after a window switch is not in `fm.tab`; the copies, the archives and the idle row read their
keys from a FIFO kfm waits on, with timed reads as at a terminal, but it is no
terminal; `fm.start*` have no terminal to set up and read no settings; the files
were made moments before, so the disk itself is not in the numbers, but the
first look at each file is (on Windows several times the price of the next): it
stands in the `.first` rows, `fm.open.1k` / `.10k` and the copies come after it; on
Windows `times` counts whole clock ticks, so `fm.idle.cpu` is coarse there.
There is no `fm.shellout` row: headless, kfm runs the command without handing the
terminal over (`fv.app.dosShell` skips `doneVideo` / `initVideo`), and that
hand-over is the cost; it needs a pseudo-terminal.

`KFM_SETTINGS` is empty in every start and the images live in the run's temp
folder: the user's settings and image cache are never touched. `--n N` = keys and
paints per measurement (default 10), (N + 1) / 2 starts; the folders and copies do
not depend on it. The first start of a side writes the load image in the
background and waits for it.

```bash
bash tools/bench/bench.sh --rounds 3 cur=. -- fvdlg fvserve kfm
bash tools/bench/kfmcases.sh . fm-keys 10                              # one case
```

## CI

On GitHub, `bench.yml` runs the same on Linux (host and containers, bash 5.1 to
5.3, musl and glibc), macOS and Windows (Git-bash, MSYS2, Cygwin). `ci.conf`
holds the default sides and suites (`SUITES` may include `fv`, `fvviews`, `image`, `fvdlg`, `fvserve`, `tpipe` and `kfm`; for kcl
comparisons pin kcl in `SIDES`, e.g. `main=kcl@main cur=pointer`, for the image suite
kkore, e.g. `i3=kkore@<full sha> cur=pointer`); a manual run
overrides them with its inputs. Runner timings vary by 10–30% between machines:
compare the sides of one row (the ratio columns), not absolute numbers across
runs. Benchmarks give no pass/fail verdict. bench.sh writes `--out` before each suite
and at the end, so a job cut by its timeout still uploads the suites it finished (the
artifact; the step summary is appended only when the step ends).
