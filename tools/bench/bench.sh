#!/usr/bin/env bash
# tools/bench/bench.sh -- kklass call-path and kcl fv screen benchmarks, one or
# more kbool trees side by side (A/B), every measurement in a fresh process
# (cases.sh, fvcases.sh, fvviewcases.sh, kfmcases.sh …).
#
#   bash tools/bench/bench.sh [--rounds R] [--n N] [--out FILE] [--title T] \
#        NAME=ROOT [NAME=ROOT...] -- SUITE...
#
# NAME=ROOT  a side: a label and a kbool tree (its kbool.sh is sourced; a
#            `.bench_rev` file in ROOT, written by prepare.sh, names its kklass
#            and its kcl).
# SUITE      call  -- the call cases of cases.sh: per case and side the median
#                     of R rounds (min-max), and every side's ratio to the first
#            drift -- the drift cases: per case and side the median over R rounds
#                     of the s.Short time before and after the stressor batches,
#                     and their ratio (1.00 = no drift)
#            fv    -- the screen actions of fvcases.sh (kcl/fv.video): per action
#                     and side the median of R rounds in ms (min-max), and every
#                     side's ratio to the first
#            fvviews -- the application actions of fvviewcases.sh (kcl fv.views,
#                     fv.menus, fv.app: every action inside app.Run, keys from a
#                     file), reported as fv; its `# calls` / `# writes` notes
#                     follow the table
#            image -- kkore's load image (imgcases.sh: kk.image fv.dlg starts in
#                     fresh processes, the checks alone, misses, alternating
#                     callers, forks): ms per row as fv, then the derived rows
#                     (hit / load, the chained hit minus tstringlist's load) and
#                     the notes (forks, writes); its images live in one temp
#                     folder (mktemp -d), removed at the end; img-body splits
#                     the image's source time (imgbody.sh): image.body.whole /
#                     .head / .funcs / .scalars / .arrays / .classes / .tail /
#                     .hooks and .arrays.compound / .classes.compound (every
#                     array one compound assignment) -- in-process durations,
#                     not starts; lazy images (LAZY_PLAN stage L3): the
#                     `.lazy` rows run with KBOOL_IMAGE_LAZY=on (format v2)
#                     interleaved with their eager rows (every other row runs
#                     with KBOOL_IMAGE_LAZY=off): image.hit.fvdlg.lazy,
#                     image.check.lazy, image.miss.fvdlg.lazy (+ its writer
#                     parts), image.body.lazy / .lazy.msgbox / .lazy.perclass /
#                     .eager.perclass; derived: each over its eager row, the
#                     writer's total over kimgbg's 120 s
#            fvdlg -- bin/fvdlg (fvdlgcases.sh, design §6.2), ms as fv: spawned
#                     headless, per widget dlg1.proc.W.image (a hit) and
#                     dlg1.proc.W (KBOOL_IMAGE=off): launch -> exit, and .frame
#                     (launch -> the first frame, --fv-times); .loaded, the
#                     load alone (dlg1.proc.load) and a bare bash
#                     (dlg1.proc.bash); fvdlg.miss (the first call: the
#                     background writer started) and fvdlg.miss.write (until
#                     it ends); in one process dlg1.80x24.W.inproc / .session;
#                     then the derived rows (exit - frame, frame - bash, hit /
#                     plain, miss / plain, in-process / 80x24.standin.down
#                     when the fvviews suite ran in the same run); images in
#                     the image suite's temp folder; dlg1.proc.msgbox.image.lazy
#                     (/.frame /.loaded): the hit through the v2 image
#                     (KBOOL_IMAGE_LAZY=on), interleaved, and its ratio to the
#                     eager image row
#            fvserve -- bin/fvserve (fvservecases.sh, P5 design §9.2), ms as
#                     fv: a headless server as a coprocess (keys from a pipe
#                     held open where the row needs the poll): srv.start.hello,
#                     srv.cmd.frame.active / .quiet (set + sync round trips),
#                     srv.key.event, srv.batch.1000 and srv.cmd.nop (per
#                     command), srv.idle.cpu (the server's CPU per 10 s of
#                     quiet, shown as ms), srv.python.sync (fvclient.py, where
#                     a python 3.8+ runs), srv.start.hello.lazy (the start
#                     through the v2 image, KBOOL_IMAGE_LAZY=on, interleaved
#                     with srv.start.hello); then the derived rows (key / batch /
#                     nop over 80x24.standin.down when the fvviews suite ran
#                     in the same run; srv.start.hello.lazy / srv.start.hello);
#                     images in the image suite's temp folder
#            tpipe -- kcl tpipe's sinks (tpipecases.sh), microseconds PER RECORD
#                     (one decimal) as the call table: tp.each, tp.count,
#                     tp.toList (TPipe sinks over N records of one fixed
#                     producer), tp.bare (a bare `while IFS= read -r` loop over
#                     the same producer), tp.bare.C (the same under an
#                     LC_ALL=C prefix), tp.producer (the producer alone); then
#                     the derived rows (sink minus bare, sink / bare, the
#                     prefix's own price tp.bare.C - tp.bare). Run in a UTF-8
#                     locale (C.UTF-8 or the first found), where the bash 5.1 /
#                     5.2 sinks read under an LC_ALL=C prefix (kcl read audit
#                     R2): the old / new kcl sides show its price
#            kfm   -- the file manager kfm (kfmcases.sh; the real bin/kfm,
#                     headless): fm.start(.frame, .loaded) through its load
#                     image, fm.start.plain* without it, fm.start.bash; inside
#                     kfm fm.paint(.200x50), fm.down, fm.scroll, fm.pgdn.*,
#                     fm.tab, fm.ins, fm.open.1k / .10k (.first: the first open),
#                     fm.open.100k (.esc: an Esc meanwhile; Linux only, in the
#                     first round only), fm.sort.size.10k, fm.copy.1k / .10k
#                     with `cp -r` beside them (.cp), fm.arc.open.* (Enter on a
#                     zip, a tar.gz), fm.arc.out / .in / .move.* (F5, F6: one
#                     file out of an archive of 1 MB, into it), fm.idle.cpu (CPU
#                     per 10 s without a key); then the derived rows (kfm's own start
#                     over a bare bash, image / plain, copy against cp, and
#                     against fvdlg / fvserve rows of the same run)
# --n N      calls (call, drift), actions (fv, fvviews) or records (tpipe) per
#            measurement; default 2000 for call and drift, 10 for fv and
#            fvviews, 20000 records for tpipe, 5 starts for image and fvdlg,
#            20 round trips per fvserve latency row, 10 keys or paints for kfm
#            (half as many starts; its folders and copies are not repeated by N).
# Rounds interleave the sides (A B A B ...), so machine noise hits all sides alike.
# Output: a Markdown report on stdout and in FILE (FILE written again before each
# suite and at the end: a run cut short keeps the suites it finished). Plain
# bash, no tools but uname (and mktemp / rm for the image suite's temp folder).
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROUNDS=5 N="" OUT="" TITLE=""
CALL_CASES=(plain call1 call14 long inherited nested prop newdel)
DRIFT_CASES=(drift-short drift-helper drift-nest drift-up drift-newdel)
FV_CASES=(fv-80 fv-200 fv-resize fv-wide-80 fv-wide-200)
FVV_CASES=(views-80 views-200 views-overlap-80 views-resize views-p2-80 views-list-80 views-list-200 views-paint-80 views-paint views-dialog-80 views-menu-80)
IMG_CASES=(img-hit img-chain img-check img-miss img-alt img-forks img-body)
FVDLG_CASES=(dlg-proc dlg-miss dlg-inproc)
SRV_CASES=(srv-start srv-active srv-quiet srv-python)
TP_CASES=(tp-each tp-count tp-tolist tp-bare)
KFM_CASES=(fm-start fm-paint-80 fm-paint-200 fm-keys fm-open fm-open-100k fm-copy-1k fm-copy-10k fm-arc-open fm-arc-copy fm-shellout fm-idle)

die() { echo "bench.sh: $*" >&2; exit 2; }

while (( $# )); do
    case $1 in
        --rounds) ROUNDS=${2:?}; shift 2 ;;
        --n)      N=${2:?}; shift 2 ;;
        --out)    OUT=${2:?}; shift 2 ;;
        --title)  TITLE=${2:?}; shift 2 ;;
        --)       shift; break ;;
        *=*)      break ;;
        *)        die "unknown option '$1'" ;;
    esac
done
NAMES=() ROOTS=()
while (( $# )) && [[ $1 != -- ]]; do
    [[ $1 == ?*=?* ]] || die "a side is NAME=ROOT, got '$1'"
    r=${1#*=}
    # a Windows path (D:/a/...) for a Cygwin/MSYS bash
    if [[ $r == [A-Za-z]:[/\\]* ]] && command -v cygpath >/dev/null 2>&1; then r=$(cygpath -u "$r"); fi
    [[ -f $r/kbool.sh ]] || die "no kbool.sh in '$r'"
    NAMES+=("${1%%=*}") ROOTS+=("$r")
    shift
done
[[ ${1-} == -- ]] && shift
SUITES=("$@")
(( ${#NAMES[@]} )) || die "no side given"
(( ${#SUITES[@]} )) || SUITES=(call drift)

REPORT=""
say() { REPORT+="$*"$'\n'; printf '%s\n' "$*"; }

# median VALUES... -> RESULT (decimal strings with one decimal; pure bash)
median() {
    local -a v=() s=()
    local x i j t
    for x in "$@"; do v+=("$(( 10#${x/./} ))"); done
    s=("${v[@]}")
    for (( i = 1; i < ${#s[@]}; i++ )); do
        t=${s[i]}
        for (( j = i - 1; j >= 0 && s[j] > t; j-- )); do s[j+1]=${s[j]}; done
        s[j+1]=$t
    done
    MIN=${s[0]} MAX=${s[${#s[@]}-1]} RESULT=${s[${#s[@]}/2]}
}
dec() { printf -v RESULT '%d.%d' $(( $1 / 10 )) $(( $1 % 10 )); }
ratio() { # A B (tenths) -> RESULT = B/A with two decimals
    local a=$1 b=$2 r
    (( a > 0 )) || { RESULT="-"; return; }
    r=$(( (b * 1000 / a + 5) / 10 ))
    printf -v RESULT '%d.%02d' $(( r / 100 )) $(( r % 100 ))
}

cpu=""
if [[ -r /proc/cpuinfo ]]; then
    while IFS= read -r line; do
        [[ $line == "model name"* ]] && { cpu=${line#*: }; break; }
    done < /proc/cpuinfo
fi
has_kk=0 has_fv=0 has_img=0 has_dlg=0 has_srv=0 has_tp=0 has_kfm=0
for suite in "${SUITES[@]}"; do
    case $suite in
        call|drift) has_kk=1 ;;
        fv|fvviews) has_fv=1 ;;
        image) has_img=1 ;;
        fvdlg) has_dlg=1 ;;
        fvserve) has_srv=1 ;;
        tpipe) has_tp=1 ;;
        kfm) has_kfm=1 ;;
        *) die "unknown suite '$suite'" ;;
    esac
done
if [[ -z $TITLE ]]; then
    TITLE="kklass bench"
    (( has_fv )) && TITLE="fv bench"
    (( has_fv && has_kk )) && TITLE="kklass + fv bench"
    (( has_img && ! has_fv && ! has_kk )) && TITLE="image bench"
    (( has_img && (has_fv || has_kk) )) && TITLE+=" + image"
    (( has_dlg && ! has_img && ! has_fv && ! has_kk )) && TITLE="fvdlg bench"
    (( has_dlg && (has_img || has_fv || has_kk) )) && TITLE+=" + fvdlg"
    (( has_srv && ! has_dlg && ! has_img && ! has_fv && ! has_kk )) && TITLE="fvserve bench"
    (( has_srv && (has_dlg || has_img || has_fv || has_kk) )) && TITLE+=" + fvserve"
    (( has_tp && ! has_srv && ! has_dlg && ! has_img && ! has_fv && ! has_kk )) && TITLE="tpipe bench"
    (( has_tp && (has_srv || has_dlg || has_img || has_fv || has_kk) )) && TITLE+=" + tpipe"
    if (( has_kfm )); then
        if (( has_tp || has_srv || has_dlg || has_img || has_fv || has_kk )); then TITLE+=" + kfm"; else TITLE="kfm bench"; fi
    fi
fi
# the image suite's temp folder (every image of its cases lives there, never
# in the user's cache): made once, removed at the end
if (( has_img || has_dlg || has_srv || has_kfm )); then
    IMGBENCH_TMP=$(mktemp -d "${TMPDIR:-/tmp}/kbimgbench.XXXXXX") || die "cannot make a temp folder for the image suite"
    export IMGBENCH_TMP
    trap 'rm -rf -- "$IMGBENCH_TMP"' EXIT
fi
say "## $TITLE"
say ""
say '```'
say "bash     $BASH_VERSION ($BASH)"
say "system   $(uname -srm 2>/dev/null)"
[[ -n $cpu ]] && say "cpu      $cpu"
(( has_kk )) && say "rounds   $ROUNDS, N=${N:-2000} calls per measurement"
if (( has_fv && has_kk )); then say "fv       N=${N:-10} actions per measurement"
elif (( has_fv )); then say "rounds   $ROUNDS, N=${N:-10} actions per measurement"; fi
if (( has_img && (has_fv || has_kk) )); then say "image    N=${N:-5} starts per measurement"
elif (( has_img )); then say "rounds   $ROUNDS, N=${N:-5} starts per measurement"; fi
(( has_dlg )) && say "fvdlg    N=${N:-5} spawned bin/fvdlg starts per measurement"
(( has_srv )) && say "fvserve  rounds $ROUNDS, N=${N:-20} round trips per latency row, $(( (${N:-20} + 3) / 4 )) starts per measurement"
(( has_tp )) && say "tpipe    rounds $ROUNDS, N=${N:-20000} records per measurement"
(( has_kfm )) && say "kfm      rounds $ROUNDS, N=${N:-10} keys or paints per measurement, $(( (${N:-10} + 1) / 2 )) starts"
for (( k = 0; k < ${#NAMES[@]}; k++ )); do
    revs=()
    [[ -r ${ROOTS[k]}/.bench_rev ]] && { mapfile -t revs < "${ROOTS[k]}/.bench_rev" || true; }
    # line 1: kklass; the lines after it name the other pinned submodules ("kcl ...")
    say "side ${NAMES[k]}   kklass ${revs[0]:-?}"
    for line in "${revs[@]:1}"; do say "side ${NAMES[k]}   $line"; done
done
say '```'

declare -A VAL=()   # [case|side|label] = "v1 v2 ..."
declare -A NOTE=()  # [side: text] = 1: the `# text` lines of fvcases.sh / fvviewcases.sh
NOTEL=()            # the same in the order first seen (per suite)
LABELS=()           # "case|label" in the order first seen (the fv table's rows)
declare -A SEEN=()

run_case() {  # SIDE-INDEX CASE SCRIPT N
    local k=$1 c=$2 line out rc
    out=$("$BASH" "$HERE/$3" "${ROOTS[k]}" "$c" "$4" 2>&1)
    rc=$?
    if (( rc != 0 )); then
        say "!! side ${NAMES[k]} case $c: rc $rc: ${out//$'\n'/ | }"
        return 1
    fi
    while IFS= read -r line; do
        if [[ $line == '# '* ]]; then
            if [[ -z ${NOTE["${NAMES[k]}: ${line#\# }"]-} ]]; then NOTE["${NAMES[k]}: ${line#\# }"]=1; NOTEL+=("${NAMES[k]}: ${line#\# }"); fi
            continue
        fi
        [[ $line == *' '[0-9]*.[0-9] ]] || continue
        VAL["$c|$k|${line% *}"]+="${line##* } "
        if [[ -z ${SEEN["$c|${line% *}"]-} ]]; then SEEN["$c|${line% *}"]=1; LABELS+=("$c|${line% *}"); fi
    done <<< "$out"
}
# ms TENTHS-OF-US -> RESULT = milliseconds with two decimals
ms() { printf -v RESULT '%d.%02d' $(( $1 / 10000 )) $(( $1 / 100 % 100 )); }
# med CASE SIDE-INDEX LABEL -> RESULT = the median (tenths of us), 0 when none
med() {
    # shellcheck disable=SC2086
    set -- ${VAL[$1|$2|$3]-}
    if (( $# )); then median "$@"; else RESULT=0; fi
}
# sms TENTHS-OF-US -> RESULT = signed milliseconds with two decimals
sms() { if (( $1 >= 0 )); then ms "$1"; else ms $(( -$1 )); RESULT="-$RESULT"; fi; }
# fvdlg_derived — the fvdlg suite's derived rows (design §6.2, IMAGE_PLAN §11),
# per side from the medians: per widget the image path's exit - first frame
# (ms) and the hit / the plain load; the first frame minus a bare bash (ms:
# fv.dlg's own cost) and the image / plain first frame (msgbox); the first
# call (the background writer started) / the plain load (IMG-D10: about 1,
# never the writer's seconds); the lazy image's msgbox rows over the eager
# image's (exit, first frame; LAZY_PLAN stage L3); the in-process
# rows / the fvviews suite's 80x24.standin.down of the same run (only when
# that row exists)
fvdlg_derived() {
    local k w h l m x s d r
    say ""
    say "| derived (medians) | side | value |"
    say "|---|---|---|"
    for (( k = 0; k < ${#NAMES[@]}; k++ )); do
        for w in msgbox menu inputbox gauge textbox textbox.1m; do
            med dlg-proc "$k" "dlg1.proc.$w.image"; h=$RESULT
            med dlg-proc "$k" "dlg1.proc.$w"; l=$RESULT
            med dlg-proc "$k" "dlg1.proc.$w.image.frame"; x=$RESULT
            if (( h && l )); then ratio "$l" "$h"; say "| dlg1.proc.$w.image / dlg1.proc.$w | ${NAMES[k]} | $RESULT |"; fi
            if (( h && x )); then sms $(( h - x )); say "| dlg1.proc.$w.image - dlg1.proc.$w.image.frame (ms: first frame -> exit) | ${NAMES[k]} | $RESULT |"; fi
        done
        med dlg-proc "$k" dlg1.proc.msgbox.image.frame; x=$RESULT
        med dlg-proc "$k" dlg1.proc.msgbox.frame; l=$RESULT
        med dlg-proc "$k" dlg1.proc.bash; s=$RESULT
        if (( x && s )); then sms $(( x - s )); say "| dlg1.proc.msgbox.image.frame - dlg1.proc.bash (ms: our own cost over a bare bash) | ${NAMES[k]} | $RESULT |"; fi
        if (( x && l )); then ratio "$l" "$x"; say "| dlg1.proc.msgbox.image.frame / dlg1.proc.msgbox.frame | ${NAMES[k]} | $RESULT |"; fi
        # the lazy image (KBOOL_IMAGE_LAZY=on, v2) over the eager one (LAZY_PLAN
        # stage L3); not .loaded: the lazy classes load after that mark
        for w in "" .frame; do
            med dlg-proc "$k" "dlg1.proc.msgbox.image.lazy$w"; h=$RESULT
            med dlg-proc "$k" "dlg1.proc.msgbox.image$w"; x=$RESULT
            if (( h && x )); then ratio "$x" "$h"; say "| dlg1.proc.msgbox.image.lazy$w / dlg1.proc.msgbox.image$w | ${NAMES[k]} | $RESULT |"; fi
        done
        med dlg-miss "$k" fvdlg.miss; m=$RESULT
        med dlg-proc "$k" dlg1.proc.msgbox; l=$RESULT
        if (( m && l )); then ratio "$l" "$m"; say "| fvdlg.miss / dlg1.proc.msgbox | ${NAMES[k]} | $RESULT |"; fi
        med views-list-80 "$k" 80x24.standin.down; s=$RESULT
        if (( s )); then
            for w in msgbox inputbox menu; do
                for d in inproc session; do
                    med dlg-inproc "$k" "dlg1.80x24.$w.$d"; r=$RESULT
                    if (( r )); then ratio "$s" "$r"; say "| dlg1.80x24.$w.$d / 80x24.standin.down | ${NAMES[k]} | $RESULT |"; fi
                done
            done
        fi
    done
}
# image_derived — the image suite's derived rows (IMAGE_PLAN §11), per side
# from the medians: hit / load, the chained hit minus tstringlist's own load
# and its ratio to the unchained hit, and (where measured) the share of the
# stat fork (the hit in stat mode minus the hit in dates mode); the lazy
# rows over their eager rows (LAZY_PLAN stage L3: the hit with the msgbox
# loads -- the flip rule's row --, the hit, check, body, the
# msgbox body, a class's lazy load over its eager share, the miss) and the
# writer's total over kimgbg's 120 s limit for a background writer
image_derived() {
    local k h l c t d r hd
    say ""
    say "| derived (medians) | side | value |"
    say "|---|---|---|"
    for (( k = 0; k < ${#NAMES[@]}; k++ )); do
        med img-hit "$k" image.hit.fvdlg; h=$RESULT
        med img-hit "$k" image.load.fvdlg; l=$RESULT
        med img-chain "$k" image.hit.chain; c=$RESULT
        med img-chain "$k" image.load.tstringlist; t=$RESULT
        med img-hit "$k" image.hit.fvdlg.dates; hd=$RESULT
        if (( h && l )); then ratio "$l" "$h"; say "| image.hit.fvdlg / image.load.fvdlg | ${NAMES[k]} | $RESULT |"; fi
        if (( c && t )); then
            d=$(( c - t ))
            if (( d >= 0 )); then ms "$d"; r=$RESULT; else ms $(( -d )); r="-$RESULT"; fi
            say "| image.hit.chain - image.load.tstringlist (ms) | ${NAMES[k]} | $r |"
            if (( h && d > 0 )); then ratio "$h" "$d"; say "| (image.hit.chain - image.load.tstringlist) / image.hit.fvdlg | ${NAMES[k]} | $RESULT |"; fi
        fi
        if (( h && hd )); then
            d=$(( h - hd ))
            if (( d >= 0 )); then ms "$d"; r=$RESULT; else ms $(( -d )); r="-$RESULT"; fi
            say "| image.hit.fvdlg - image.hit.fvdlg.dates (ms: the stat fork) | ${NAMES[k]} | $r |"
        fi
        # lazy images (KBOOL_IMAGE_LAZY=on, v2) over their eager (v1) rows, LAZY_PLAN stage L3
        for l in image.hit.fvdlg.lazy.msgbox:image.hit.fvdlg.msgbox:img-hit \
                 image.hit.fvdlg.lazy:image.hit.fvdlg:img-hit image.check.lazy:image.check:img-check \
                 image.body.lazy:image.body.whole:img-body image.body.lazy.msgbox:image.body.whole:img-body \
                 image.body.lazy.perclass:image.body.eager.perclass:img-body image.miss.fvdlg.lazy:image.miss.fvdlg:img-miss; do
            c=${l##*:} r=${l%:*}
            med "$c" "$k" "${r%%:*}"; h=$RESULT
            med "$c" "$k" "${r#*:}"; d=$RESULT
            if (( h && d )); then ratio "$d" "$h"; say "| ${r%%:*} / ${r#*:} | ${NAMES[k]} | $RESULT |"; fi
        done
        # the writer's total against kimgbg's hard limit for a background writer (120 s)
        for l in image.miss.fvdlg.total image.miss.fvdlg.lazy.total; do
            med img-miss "$k" "$l"; h=$RESULT
            if (( h )); then ratio 1200000000 "$h"; say "| $l / 120 s (kimgbg's background writer limit) | ${NAMES[k]} | $RESULT |"; fi
        done
    done
}
# fvserve_derived — the fvserve suite's ratio rows (P5 design §9.2: the work
# rows against the stand-in, as P3 / P4), per side from the medians: srv.key.event,
# srv.batch.1000 and srv.cmd.nop (per command) / the fvviews suite's
# 80x24.standin.down of the same run (only when that row exists); the lazy
# image's start over the eager image's, srv.start.hello.lazy /
# srv.start.hello (LAZY_PLAN stage L3)
fvserve_derived() {
    local k s r l hd=0
    for (( k = 0; k < ${#NAMES[@]}; k++ )); do
        med views-list-80 "$k" 80x24.standin.down; s=$RESULT
        if (( s )); then
            for l in srv.key.event:srv-active srv.batch.1000:srv-active srv.cmd.nop:srv-active; do
                med "${l#*:}" "$k" "${l%%:*}"; r=$RESULT
                (( r )) || continue
                (( hd++ )) || { say ""; say "| derived (medians) | side | value |"; say "|---|---|---|"; }
                ratio "$s" "$r"; say "| ${l%%:*} / 80x24.standin.down | ${NAMES[k]} | $RESULT |"
            done
        fi
        med srv-start "$k" srv.start.hello.lazy; r=$RESULT
        med srv-start "$k" srv.start.hello; s=$RESULT
        if (( r && s )); then
            (( hd++ )) || { say ""; say "| derived (medians) | side | value |"; say "|---|---|---|"; }
            ratio "$s" "$r"; say "| srv.start.hello.lazy / srv.start.hello | ${NAMES[k]} | $RESULT |"
        fi
    done
}

# sdec TENTHS -> RESULT = signed decimal with one decimal
sdec() { if (( $1 >= 0 )); then dec "$1"; else dec $(( -$1 )); RESULT="-$RESULT"; fi; }
# tpipe_derived — the tpipe suite's derived rows, per side from the medians
# (microseconds per record): each sink minus the bare loop and over it (the
# sink's own overhead), and the prefix's own price (the bare loop under an
# LC_ALL=C prefix minus the bare loop: about 0 where the prefix costs nothing)
tpipe_derived() {
    local k l b c d
    say ""
    say "| derived (medians) | side | value |"
    say "|---|---|---|"
    for (( k = 0; k < ${#NAMES[@]}; k++ )); do
        med tp-bare "$k" tp.bare; b=$RESULT
        (( b )) || continue
        for l in tp.each:tp-each tp.count:tp-count tp.toList:tp-tolist; do
            med "${l#*:}" "$k" "${l%%:*}"; c=$RESULT
            (( c )) || continue
            sdec $(( c - b )); d=$RESULT
            ratio "$b" "$c"
            say "| ${l%%:*} - tp.bare (us per record) | ${NAMES[k]} | $d |"
            say "| ${l%%:*} / tp.bare | ${NAMES[k]} | $RESULT |"
        done
        med tp-bare "$k" tp.bare.C; c=$RESULT
        if (( c )); then
            sdec $(( c - b )); say "| tp.bare.C - tp.bare (us per record: the prefix's own price) | ${NAMES[k]} | $RESULT |"
        fi
    done
}

# kfm_derived — the kfm suite's derived rows, per side from the medians: the
# first frame minus a bare bash (ms: kfm's own cost), the start through the
# image over the plain one; the first frame against fvdlg's lazy msgbox, the
# idle CPU against fvserve's (only when those suites ran in the same run);
# kfm's copy minus `cp -r` of the same tree (ms) and over it
kfm_derived() {
    local k l a b
    say ""
    say "| derived (medians) | side | value |"
    say "|---|---|---|"
    for (( k = 0; k < ${#NAMES[@]}; k++ )); do
        med fm-start "$k" fm.start.bash; b=$RESULT
        for l in fm.start.frame fm.start.plain.frame; do
            med fm-start "$k" "$l"; a=$RESULT
            if (( a && b )); then sms $(( a - b )); say "| $l - fm.start.bash (ms: kfm's own cost over a bare bash) | ${NAMES[k]} | $RESULT |"; fi
        done
        for l in '' .frame; do
            med fm-start "$k" "fm.start$l"; a=$RESULT
            med fm-start "$k" "fm.start.plain$l"; b=$RESULT
            if (( a && b )); then ratio "$b" "$a"; say "| fm.start$l / fm.start.plain$l | ${NAMES[k]} | $RESULT |"; fi
        done
        med fm-start "$k" fm.start.frame; a=$RESULT
        med dlg-proc "$k" dlg1.proc.msgbox.image.lazy.frame; b=$RESULT
        if (( a && b )); then sms $(( a - b )); say "| fm.start.frame - dlg1.proc.msgbox.image.lazy.frame (ms) | ${NAMES[k]} | $RESULT |"; fi
        for l in 1k 10k; do
            med "fm-copy-$l" "$k" "fm.copy.$l"; a=$RESULT
            med "fm-copy-$l" "$k" "fm.copy.$l.cp"; b=$RESULT
            if (( a && b )); then
                sms $(( a - b )); say "| fm.copy.$l - fm.copy.$l.cp (ms) | ${NAMES[k]} | $RESULT |"
                ratio "$b" "$a"; say "| fm.copy.$l / fm.copy.$l.cp | ${NAMES[k]} | $RESULT |"
            fi
        done
        med fm-idle "$k" fm.idle.cpu; a=$RESULT
        med srv-quiet "$k" srv.idle.cpu; b=$RESULT
        if (( a && b )); then ratio "$b" "$a"; say "| fm.idle.cpu / srv.idle.cpu | ${NAMES[k]} | $RESULT |"; fi
    done
}

for suite in "${SUITES[@]}"; do
    # (the report so far, after each suite: a job that times out keeps the
    # finished suites in its artifact)
    [[ -n $OUT ]] && printf '%s' "$REPORT" > "$OUT"
    case $suite in
        call)  cases=("${CALL_CASES[@]}") script=cases.sh n=${N:-2000} ;;
        drift) cases=("${DRIFT_CASES[@]}") script=cases.sh n=${N:-2000} ;;
        fv)    cases=("${FV_CASES[@]}") script=fvcases.sh n=${N:-10} ;;
        fvviews) cases=("${FVV_CASES[@]}") script=fvviewcases.sh n=${N:-10} ;;
        image) cases=("${IMG_CASES[@]}") script=imgcases.sh n=${N:-5} ;;
        fvdlg) cases=("${FVDLG_CASES[@]}") script=fvdlgcases.sh n=${N:-5} ;;
        fvserve) cases=("${SRV_CASES[@]}") script=fvservecases.sh n=${N:-20} ;;
        tpipe) cases=("${TP_CASES[@]}") script=tpipecases.sh n=${N:-20000} ;;
        kfm)   cases=("${KFM_CASES[@]}") script=kfmcases.sh n=${N:-10} ;;
    esac
    NOTE=() NOTEL=()
    for (( r = 1; r <= ROUNDS; r++ )); do
        for c in "${cases[@]}"; do
            # (100,000 files are made and read once per side, not once a round)
            [[ $c != fm-open-100k || $r == 1 ]] || continue
            for (( k = 0; k < ${#NAMES[@]}; k++ )); do run_case "$k" "$c" "$script" "$n"; done
        done
    done

    say ""
    if [[ $suite == fv || $suite == fvviews || $suite == image || $suite == fvdlg || $suite == fvserve || $suite == kfm ]]; then
        if [[ $suite == fvserve ]]; then
            say "### fvserve: ms per row (bin/fvserve headless as a coprocess: round trips, per command; srv.idle.cpu: CPU ms per 10 s of quiet), median of $ROUNDS (min-max)"
        elif [[ $suite == kfm ]]; then
            say "### kfm: ms per action (the real kfm, headless; fm.idle.cpu: CPU ms per 10 s without a key; fm.open.100k: round 1 only), median of $ROUNDS (min-max)"
        elif [[ $suite == fvdlg ]]; then
            say "### fvdlg: ms per row (a spawned bin/fvdlg: launch -> first frame / exit; in-process calls), median of $ROUNDS (min-max)"
        elif [[ $suite == image ]]; then
            say "### image: ms per row (a start: launch -> return; image.body.*: in-process source times), median of $ROUNDS (min-max)"
        else
            say "### $suite: ms per action, median of $ROUNDS (min-max)"
        fi
        say ""
        hdr="| action |" sep="|---|"
        for (( k = 0; k < ${#NAMES[@]}; k++ )); do hdr+=" ${NAMES[k]} |"; sep+="---|"; done
        for (( k = 1; k < ${#NAMES[@]}; k++ )); do hdr+=" ${NAMES[k]}/${NAMES[0]} |"; sep+="---|"; done
        say "$hdr"; say "$sep"
        for key in "${LABELS[@]}"; do
            c=${key%%|*}
            [[ " ${cases[*]} " == *" $c "* ]] || continue
            row="| ${key#*|} |"; meds=()
            for (( k = 0; k < ${#NAMES[@]}; k++ )); do
                # shellcheck disable=SC2086
                set -- ${VAL[$c|$k|${key#*|}]-}
                if (( $# )); then
                    median "$@"; meds[k]=$RESULT
                    ms "$RESULT"; m=$RESULT; ms "$MIN"; lo=$RESULT; ms "$MAX"; hi=$RESULT
                    row+=" $m ($lo-$hi) |"
                else row+=" - |"; meds[k]=0
                fi
            done
            for (( k = 1; k < ${#NAMES[@]}; k++ )); do
                if (( meds[k] )); then ratio "${meds[0]}" "${meds[k]}"; else RESULT="-"; fi
                row+=" $RESULT |"
            done
            say "$row"
        done
        [[ $suite != image ]] || image_derived
        [[ $suite != fvdlg ]] || fvdlg_derived
        [[ $suite != fvserve ]] || fvserve_derived
        [[ $suite != kfm ]] || kfm_derived
        if (( ${#NOTEL[@]} )); then
            say ""
            for key in "${NOTEL[@]}"; do say "- side $key"; done
        fi
    elif [[ $suite == tpipe ]]; then
        say "### tpipe: microseconds per record (N=$n records per call), median of $ROUNDS (min-max)"
        say ""
        hdr="| row |" sep="|---|"
        for (( k = 0; k < ${#NAMES[@]}; k++ )); do hdr+=" ${NAMES[k]} |"; sep+="---|"; done
        for (( k = 1; k < ${#NAMES[@]}; k++ )); do hdr+=" ${NAMES[k]}/${NAMES[0]} |"; sep+="---|"; done
        say "$hdr"; say "$sep"
        for key in "${LABELS[@]}"; do
            c=${key%%|*}
            [[ " ${cases[*]} " == *" $c "* ]] || continue
            row="| ${key#*|} |"; meds=()
            for (( k = 0; k < ${#NAMES[@]}; k++ )); do
                # shellcheck disable=SC2086
                set -- ${VAL[$c|$k|${key#*|}]-}
                if (( $# )); then
                    median "$@"; meds[k]=$RESULT
                    dec "$RESULT"; m=$RESULT; dec "$MIN"; lo=$RESULT; dec "$MAX"; hi=$RESULT
                    row+=" $m ($lo-$hi) |"
                else row+=" - |"; meds[k]=0
                fi
            done
            for (( k = 1; k < ${#NAMES[@]}; k++ )); do
                if (( meds[k] )); then ratio "${meds[0]}" "${meds[k]}"; else RESULT="-"; fi
                row+=" $RESULT |"
            done
            say "$row"
        done
        tpipe_derived
        if (( ${#NOTEL[@]} )); then
            say ""
            for key in "${NOTEL[@]}"; do say "- side $key"; done
        fi
    elif [[ $suite == call ]]; then
        say "### call: microseconds per call, median of $ROUNDS (min-max)"
        say ""
        hdr="| case |" sep="|---|"
        for (( k = 0; k < ${#NAMES[@]}; k++ )); do hdr+=" ${NAMES[k]} |"; sep+="---|"; done
        for (( k = 1; k < ${#NAMES[@]}; k++ )); do hdr+=" ${NAMES[k]}/${NAMES[0]} |"; sep+="---|"; done
        say "$hdr"; say "$sep"
        for c in "${cases[@]}"; do
            row="| $c |"; meds=()
            for (( k = 0; k < ${#NAMES[@]}; k++ )); do
                # shellcheck disable=SC2086
                set -- ${VAL[$c|$k|$c]-}
                if (( $# )); then
                    median "$@"; meds[k]=$RESULT
                    dec "$RESULT"; m=$RESULT; dec "$MIN"; lo=$RESULT; dec "$MAX"; hi=$RESULT
                    row+=" $m ($lo-$hi) |"
                else row+=" - |"; meds[k]=0
                fi
            done
            for (( k = 1; k < ${#NAMES[@]}; k++ )); do ratio "${meds[0]}" "${meds[k]}"; row+=" $RESULT |"; done
            say "$row"
        done
    else
        say "### drift: s.Short in microseconds before / after 6x$N stressor calls, median of $ROUNDS"
        say ""
        say "| case | side | before | stressor first -> last | after | after/before |"
        say "|---|---|---|---|---|---|"
        for c in "${cases[@]}"; do
            for (( k = 0; k < ${#NAMES[@]}; k++ )); do
                # shellcheck disable=SC2086
                set -- ${VAL[$c|$k|before2]-}
                (( $# )) || { say "| $c | ${NAMES[k]} | - | - | - | - |"; continue; }
                median "$@"; b=$RESULT
                # shellcheck disable=SC2086
                set -- ${VAL[$c|$k|after2]-}; median "$@"; a=$RESULT
                # shellcheck disable=SC2086
                set -- ${VAL[$c|$k|stress1]-}; median "$@"; s1=$RESULT
                # shellcheck disable=SC2086
                set -- ${VAL[$c|$k|stress6]-}; median "$@"; s6=$RESULT
                ratio "$b" "$a"; q=$RESULT
                dec "$b"; b=$RESULT; dec "$a"; a=$RESULT; dec "$s1"; s1=$RESULT; dec "$s6"; s6=$RESULT
                say "| $c | ${NAMES[k]} | $b | $s1 -> $s6 | $a | $q |"
            done
        done
    fi
done

[[ -n $OUT ]] && printf '%s' "$REPORT" > "$OUT"
exit 0
