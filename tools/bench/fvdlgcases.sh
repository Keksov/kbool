#!/usr/bin/env bash
# tools/bench/fvdlgcases.sh ROOT CASE [N] -- one bin/fvdlg bench case
# (kcl/docs/dev/fv/P4_DESIGN.md §6.2; kklass/docs/dev/archive/IMAGE_PLAN.md §11 and
# stage I5: bin/fvdlg through `kk.image --background`; P4 stage 4e), run by
# tools/bench/bench.sh (suite `fvdlg`). Prints `LABEL MICROSECONDS` lines (one
# decimal: the mean of the measurement's starts or calls) and `# TEXT` notes.
#
# A process row spawns `bash ROOT/bin/fvdlg --fv-headless --fv-keys K
# --fv-size 80x24 --fv-out /dev/null --fv-times T WIDGET…` (bash's start
# included); the launcher's EPOCHREALTIME before the spawn and the three marks
# the command appends to T (`loaded` after the load, `frame` after the first
# event read of the dialog's loop = the first paint of the screen holding the
# dialog + one key read from the key file, `exit` just before the command
# returns; an infobox's `frame` is its one paint) give, per start:
#   NAME.loaded   launch -> `loaded`  (bash start + kbool load or image)
#   NAME.frame    launch -> `frame`   (the first frame: the §6.2 target)
#   NAME          launch -> the launcher's mark after the spawn returned
#                 (bash's exit included; the old skeleton's number)
# Every image lives in a temp folder (KBOOL_IMAGE_DIR): under $IMGBENCH_TMP
# when bench.sh set it (one folder per side), else one of its own (mktemp -d,
# removed at exit). The user's image cache is never read or written; every
# background writer is waited for (its marker NAME.bg gone, at most 150 s;
# a writer still there then is stopped and named in a note).
#
# CASE:
#   dlg-proc   dlg1.proc.W.image.frame / dlg1.proc.W.image   a hit (the image
#                                      warmed first: a miss, its writer waited
#                                      for, checked valid)
#              dlg1.proc.W.frame / dlg1.proc.W   the same with KBOOL_IMAGE=off
#                                      (interleaved) — the plain load
#              dlg1.proc.msgbox.image.loaded, dlg1.proc.msgbox.loaded
#              dlg1.proc.load          a fresh bash that sources kbool.sh and
#                                      runs `kk.uses fv.dlg`: launch -> its
#                                      last line (the script's own mark)
#              dlg1.proc.bash          a fresh `bash empty.sh` (the script's
#                                      mark): the reference the ratios use
#              dlg1.proc.msgbox.image.lazy (.frame, .loaded)   the msgbox hit
#                                      through the v2 image (KBOOL_IMAGE_LAZY=on,
#                                      LAZY_PLAN stage L3: classes evaluated at
#                                      their first use), interleaved with the
#                                      rows above; every other row runs with
#                                      KBOOL_IMAGE_LAZY=off (v1). Its image (a
#                                      file of its own in the same folder) is
#                                      warmed like the v1 one, its background
#                                      writer with __KK_IMG_BGLIMIT=600 and
#                                      waited for up to 620 s (the v2 writer's
#                                      simulation loads every lazy class: slow
#                                      on the Windows runtimes); the row only
#                                      when that image says v2 on line 1, and a
#                                      note when it was written again
#              W: msgbox (Enter), menu (Down Enter), inputbox (xy Enter),
#              gauge (stdin 30 / 60 from a file, no keys: stdin's end ends
#              it; its exit row includes that end-of-stdin read — the frame
#              row is the one that matters), textbox (a ~2 KB file, End Enter),
#              textbox.1m (a 1,000,000-byte file of 80-byte lines, End Enter:
#              the load of the text read, D40). Every start of the case runs
#              each row once (interleaved: noise hits all rows alike); a note
#              when the image was written again during the timing
#   dlg-miss   fvdlg.miss              the first call (an empty image folder):
#                                      launch -> exit with the background
#                                      writer started — must be about the
#                                      plain load (dlg1.proc.msgbox), not the
#                                      writer's seconds
#              fvdlg.miss.write        launch -> the writer's end (its marker
#                                      gone): when the image is there
#              (one start each per measurement; N is not used)
#   dlg-inproc dlg1.80x24.W.inproc     ONE fresh bash that loads fv.dlg once
#              dlg1.80x24.W.session    (`kk.uses fv.dlg`): per widget (msgbox,
#                                      inputbox, menu) one uncounted warm-up
#                                      call, then N calls of `fv.dlg.run
#                                      --fv-headless --fv-keys K …` (the
#                                      sourced face: the application made, the
#                                      dialog, the keys, everything deleted:
#                                      .inproc) and N calls inside one
#                                      fv.dlg.begin … fv.dlg.end (.session; the
#                                      key file holds N+1 copies of the keys).
#                                      Mean per call. A stand-in for §6.2's
#                                      fvviews harness: bench.sh divides by the
#                                      same run's 80x24.standin.down when the
#                                      fvviews suite ran with it
# A tree whose fv.dlg has no --fv-times (before 4e) gets the old rows only
# (no .frame / .loaded), one without --gauge / --textbox (before 4d) none of
# those widgets. N (default 5) = starts (calls) per measurement.
set -u
ROOT=${1:?usage: fvdlgcases.sh ROOT CASE [N]}
CASE=${2:?usage: fvdlgcases.sh ROOT CASE [N]}
N=${3:-5}
[[ $N == [1-9]* && $N != *[!0-9]* ]] || { echo "fvdlgcases.sh: N must be a positive count" >&2; exit 2; }
[[ -f $ROOT/kbool.sh && -f $ROOT/bin/fvdlg && -f $ROOT/kcl/fv.dlg/fv.dlg.sh ]] \
    || { echo "fvdlgcases.sh: no kbool.sh, bin/fvdlg or kcl/fv.dlg in '$ROOT'" >&2; exit 2; }
[[ -f $ROOT/kkore/kimgbg.sh ]] || { echo "fvdlgcases.sh: this kbool has no kk.image --background (kkore/kimgbg.sh)" >&2; exit 2; }
case $CASE in dlg-proc|dlg-miss|dlg-inproc) ;; *) echo "fvdlgcases.sh: unknown case '$CASE'" >&2; exit 2 ;; esac
unset -v KBOOL_IMAGE KBOOL_IMAGE_DIR KBOOL_IMAGE_CHECK KBOOL_IMAGE_CHAIN KBOOL_IMAGE_LAZY VERBOSE_KKLASS FVDLG_NOTTY __KK_IMG_BGLIMIT
# KBOOL_IMAGE_LAZY and __KK_IMG_BGLIMIT (empty: kimgbg's 120 s) of every
# fvdlg start: `LZ=on BGL=600 CMD` for the lazy image
LZ=off BGL=''
export KBOOL_IMAGE_LAZY=off    # (and every other start of this script: v1)

side=${ROOT//[!A-Za-z0-9]/_}
(( ${#side} <= 60 )) || side=${side: -60}
if [[ -n ${IMGBENCH_TMP-} && -d ${IMGBENCH_TMP-} ]]; then
    W=$IMGBENCH_TMP/fvdlg.$side
    mkdir -p "$W" || exit 2
else
    W=$(mktemp -d "${TMPDIR:-/tmp}/kbfvdlg.XXXXXX") || exit 2
    trap 'rm -rf -- "$W"' EXIT
fi
D=$W/img
printf '\r' > "$W/enter.keys"
printf '\033[B\r' > "$W/down.keys"
printf 'xy\r' > "$W/xy.keys"
printf '\033[F\r' > "$W/end.keys"   # End (fv.keyboard's CSI F), Enter
: > "$W/none.keys"
printf '30\n60\n' > "$W/gauge.in"
printf '%s\n' 'source "$1/kbool.sh" || exit 2' 'kk.image --path fv.dlg' > "$W/probe.sh"
printf '%s\n' 'printf "%s\n" "$EPOCHREALTIME" > "$1"' > "$W/empty.sh"
printf '%s\n' 'source "$1/kbool.sh" || exit 2' 'kk.uses fv.dlg || exit 3' 'printf "%s\n" "$EPOCHREALTIME" > "$2"' > "$W/load.sh"
# the text files of the textbox rows: 25 lines of 79 characters + a newline
# (2,000 bytes) and 12,500 of them (1,000,000 bytes)
if [[ ! -s $W/small.txt || ! -s $W/big.txt ]]; then
    printf -v line '%79s' ''
    line=${line// /x}$'\n'
    blk=''
    for (( i = 0; i < 25; i++ )); do blk+=$line; done
    printf '%s' "$blk" > "$W/small.txt"
    b100=$blk$blk$blk$blk
    b400=$b100$b100$b100$b100
    : > "$W/big.txt"
    for (( i = 0; i < 31; i++ )); do printf '%s' "$b400" >> "$W/big.txt"; done
    printf '%s' "$b100" >> "$W/big.txt"
    unset -v line blk b100 b400
fi
TIMES=0 WIDGETS=(msgbox menu inputbox)
{ grep -q -e '--fv-times' "$ROOT/kcl/fv.dlg/fv.dlg.sh"; } 2>/dev/null && TIMES=1
{ grep -q -e "\[--gauge\]='w gauge" -e "\[--textbox\]='w textbox" "$ROOT/kcl/fv.dlg/fv.dlg.sh"; } 2>/dev/null && WIDGETS+=(gauge textbox textbox.1m)
echo "# dlg1.proc rows: a spawned bin/fvdlg (headless, 80x24): .loaded / .frame = the command's own marks (--fv-times), no suffix = launch -> exit (bash's exit included)"
(( TIMES )) || echo "# this fv.dlg has no --fv-times: no .frame / .loaded rows"

# widget NAME -> ARGS (the fvdlg arguments after the headless flags), IN (its stdin)
widget() {
    IN=/dev/null
    case $1 in
        msgbox)   ARGS=(--fv-keys "$W/enter.keys" --title T --msgbox 'Hello, world' 0 0) ;;
        menu)     ARGS=(--fv-keys "$W/down.keys" --menu Pick 0 0 0 a Apple b Banana c Cherry) ;;
        inputbox) ARGS=(--fv-keys "$W/xy.keys" --inputbox Name 0 0 ab) ;;
        gauge)    ARGS=(--fv-keys "$W/none.keys" --gauge Wait 0 0); IN=$W/gauge.in ;;
        textbox)  ARGS=(--fv-keys "$W/end.keys" --textbox "$W/small.txt" 0 0) ;;
        textbox.1m) ARGS=(--fv-keys "$W/end.keys" --textbox "$W/big.txt" 0 0) ;;
    esac
}
# run DIR OFF WIDGET -> US (launch -> exit), LOADED_US and FRAME_US (launch ->
# the marks; '' without --fv-times): one spawned fvdlg; rc 1.. when its
# status is not 0, 4 when a mark is missing
run() {
    local t0 t1 rc n t tf=$W/times.out
    local -a ta=()
    widget "$3"
    LOADED_US='' FRAME_US=''
    if (( TIMES )); then ta=(--fv-times "$tf"); : > "$tf"; fi
    t0=$EPOCHREALTIME
    KBOOL_IMAGE_DIR=$1 KBOOL_IMAGE=$2 KBOOL_IMAGE_LAZY=$LZ __KK_IMG_BGLIMIT=$BGL "$BASH" "$ROOT/bin/fvdlg" --fv-headless --fv-size 80x24 --fv-out /dev/null "${ta[@]}" "${ARGS[@]}" \
        <"$IN" >/dev/null 2>&1
    rc=$?
    t1=$EPOCHREALTIME
    US=$(( 10#${t1//[.,]/} - 10#${t0//[.,]/} ))
    if (( TIMES && rc == 0 )); then
        while read -r n t; do
            case $n in
                loaded) LOADED_US=$(( 10#${t//[.,]/} - 10#${t0//[.,]/} )) ;;
                frame)  FRAME_US=$(( 10#${t//[.,]/} - 10#${t0//[.,]/} )) ;;
            esac
        done < "$tf"
        [[ -n $LOADED_US && -n $FRAME_US ]] || return 4
    fi
    return "$rc"
}
# script SCRIPT ARG... -> US: one spawned `bash SCRIPT ARG… MARKFILE`, launch -> the
# mark the script wrote (EPOCHREALTIME at its last line); rc 1 when it failed
script() {
    local t0 m mf=$W/mark.out s=$1
    shift
    t0=$EPOCHREALTIME
    KBOOL_IMAGE=off "$BASH" "$W/$s" "$@" "$mf" </dev/null >/dev/null 2>&1 || return 1
    read -r m < "$mf" || return 1
    US=$(( 10#${m//[.,]/} - 10#${t0//[.,]/} ))
}
# bgwait DIR [S] -> rc 0 when no writer's marker is left in DIR (polled every
# 0.1 s, at most S s, default 150); else the writer is stopped (TERM, then
# KILL, to its process group and pid) and rc 1
bgwait() {
    local n=$(( ${2:-150} * 10 )) f t o p g q any
    while (( n-- > 0 )); do
        any=0
        for f in "$1"/*.bg; do [[ -e $f ]] && any=1; done
        (( any )) || return 0
        sleep 0.1
    done
    for f in "$1"/*.bg; do
        [[ -e $f ]] || continue
        { IFS=' ' read -r t o p g q < "$f"; } 2>/dev/null || continue
        [[ -n $p && $p != *[!0-9]* ]] || continue
        [[ -n $q && $q != *[!0-9]* && $q != 0 ]] && kill -TERM -- "-$q" 2>/dev/null
        kill -TERM "$p" 2>/dev/null
        sleep 1
        [[ -n $q && $q != *[!0-9]* && $q != 0 ]] && kill -KILL -- "-$q" 2>/dev/null
        kill -KILL "$p" 2>/dev/null
    done
    return 1
}
valid() { KBOOL_IMAGE_DIR=$1 KBOOL_IMAGE_LAZY=$LZ "$BASH" "$W/probe.sh" "$ROOT" >"$W/probe.out" 2>/dev/null; }
# nonce DIR [FORMAT] -> NONCE (the plain line's field 7 after #P) of the
# image of FORMAT (v1, the default, or v2: line 1 `# kbool image FORMAT …`;
# a kbool without lazy images writes only v1)
nonce() {
    local - f l1 l2 IFS=$'\x1f' fm=${2:-v1}
    local -a a=() fs=("$1"/fv.dlg-*.img)     # (the glob before set -f)
    set -f
    NONCE=""
    for f in "${fs[@]}"; do [[ -f $f ]] || continue
        { IFS= read -r l1; IFS= read -r l2; } < "$f" || return 1
        [[ $l1 == "# kbool image $fm "* ]] || continue
        a=($l2)
        NONCE=${a[8]-}
    done
}
# dwarm DIR TRIES S -> rc 0 when the image (of $LZ) is valid: up to TRIES
# first calls, each background writer waited for up to S s
dwarm() {
    local i w=""
    [[ $LZ == on ]] && w=" of the lazy image"
    for (( i = 0; i < $2; i++ )); do
        valid "$1" && return 0
        run "$1" "" msgbox || :
        bgwait "$1" "$3" || echo "# dlg-proc: a background writer$w still ran after $3 s (stopped)"
    done
    valid "$1"
}
mean() { printf '%s %d.%d\n' "$1" $(( $2 / $3 )) $(( $2 * 10 / $3 % 10 )); }

case $CASE in
dlg-proc)
    ok=0
    dwarm "$D" 3 150 && ok=1
    (( ok )) || echo "# dlg1.proc.*.image: no valid image after three first calls"
    nonce "$D"; n0=$NONCE
    # the lazy image (v2, its own file in the same folder): its writer gets
    # 600 s (kimgbg's seam) and is waited for up to 620 s, two first calls
    okl=0 nl0=""
    if LZ=on BGL=600 dwarm "$D" 2 620; then
        nonce "$D" v2; nl0=$NONCE
        if [[ -n $nl0 ]]; then okl=1
        else echo "# dlg1.proc.msgbox.image.lazy: no row: KBOOL_IMAGE_LAZY=on gave no v2 image -- a kbool without lazy images"; fi
    else
        echo "# dlg1.proc.msgbox.image.lazy: no valid v2 image after two first calls"
    fi
    declare -A S=()
    SL=0 SB=0
    for (( i = 0; i < N; i++ )); do
        for w in "${WIDGETS[@]}"; do
            if (( ok )); then
                run "$D" "" "$w" || { echo "# dlg1.proc.$w.image: fvdlg failed (rc $?)"; exit 3; }
                S[$w.image]=$(( ${S[$w.image]:-0} + US ))
                if (( TIMES )); then
                    S[$w.image.frame]=$(( ${S[$w.image.frame]:-0} + FRAME_US ))
                    S[$w.image.loaded]=$(( ${S[$w.image.loaded]:-0} + LOADED_US ))
                fi
            fi
            if [[ $w == msgbox ]] && (( okl )); then
                LZ=on run "$D" "" "$w" || { echo "# dlg1.proc.$w.image.lazy: fvdlg failed (rc $?)"; exit 3; }
                S[$w.lazy]=$(( ${S[$w.lazy]:-0} + US ))
                if (( TIMES )); then
                    S[$w.lazy.frame]=$(( ${S[$w.lazy.frame]:-0} + FRAME_US ))
                    S[$w.lazy.loaded]=$(( ${S[$w.lazy.loaded]:-0} + LOADED_US ))
                fi
            fi
            run "$D" off "$w" || { echo "# dlg1.proc.$w: fvdlg failed (rc $?)"; exit 3; }
            S[$w]=$(( ${S[$w]:-0} + US ))
            if (( TIMES )); then
                S[$w.frame]=$(( ${S[$w.frame]:-0} + FRAME_US ))
                S[$w.loaded]=$(( ${S[$w.loaded]:-0} + LOADED_US ))
            fi
        done
        script load.sh "$ROOT" || { echo "# dlg1.proc.load: the load failed"; exit 3; }
        SL=$(( SL + US ))
        script empty.sh || { echo "# dlg1.proc.bash: bash failed"; exit 3; }
        SB=$(( SB + US ))
    done
    for w in "${WIDGETS[@]}"; do
        if (( ok )); then
            (( TIMES )) && mean "dlg1.proc.$w.image.frame" "${S[$w.image.frame]}" "$N"
            mean "dlg1.proc.$w.image" "${S[$w.image]}" "$N"
        fi
        if [[ $w == msgbox ]] && (( okl )); then
            (( TIMES )) && mean "dlg1.proc.$w.image.lazy.frame" "${S[$w.lazy.frame]}" "$N"
            mean "dlg1.proc.$w.image.lazy" "${S[$w.lazy]}" "$N"
        fi
        (( TIMES )) && mean "dlg1.proc.$w.frame" "${S[$w.frame]}" "$N"
        mean "dlg1.proc.$w" "${S[$w]}" "$N"
    done
    if (( TIMES )); then
        (( ok )) && mean dlg1.proc.msgbox.image.loaded "${S[msgbox.image.loaded]}" "$N"
        (( okl )) && mean dlg1.proc.msgbox.image.lazy.loaded "${S[msgbox.lazy.loaded]}" "$N"
        mean dlg1.proc.msgbox.loaded "${S[msgbox.loaded]}" "$N"
    fi
    mean dlg1.proc.load "$SL" "$N"
    mean dlg1.proc.bash "$SB" "$N"
    echo "# dlg1.proc.gauge: its launch -> exit row includes the end-of-stdin read; the frame row is the one that matters"
    # a writer's marker now means a start of the timing missed (its writer may
    # still run: the nonce changes only when it ends), so: the note, the
    # writer waited for, then the nonces
    for f in "$D"/*.bg; do
        [[ -e $f ]] || continue
        echo "# dlg-proc: a background writer ran after the timing (${f##*/}): a start missed"
        break
    done
    bgwait "$D" 150 || echo "# dlg-proc: a background writer still ran 150 s after the timing (stopped)"
    nonce "$D"
    if (( ok )) && [[ $NONCE != "$n0" ]]; then echo "# dlg1.proc.*.image: the image was written again during the timing (not every start was a hit)"; fi
    nonce "$D" v2
    if (( okl )) && [[ $NONCE != "$nl0" ]]; then echo "# dlg1.proc.msgbox.image.lazy: the v2 image was written again during the timing (not every start was a hit)"; fi ;;
dlg-miss)
    M=$W/miss
    rm -rf -- "$M"
    t0=$EPOCHREALTIME
    run "$M" "" msgbox || { echo "# fvdlg.miss: fvdlg failed"; bgwait "$M" 150; exit 3; }
    mean fvdlg.miss "$US" 1
    if bgwait "$M"; then
        t1=$EPOCHREALTIME
        mean fvdlg.miss.write $(( 10#${t1//[.,]/} - 10#${t0//[.,]/} )) 1
        valid "$M" || echo "# fvdlg.miss: no valid image after the background writer ($(< "$W/probe.out"))"
    else
        echo "# fvdlg.miss: the background writer still ran after 150 s (stopped)"
    fi
    rm -rf -- "$M" ;;
dlg-inproc)
    # ONE fresh process: fv.dlg loaded once, the calls timed inside it
    cat > "$W/inproc.sh" <<'EOF'
source "$1/kbool.sh" || exit 2
kk.uses fv.dlg || exit 2
N=$2 W=$3
echo "# dlg-inproc: caller locale LC_ALL=${LC_ALL-} LC_CTYPE=${LC_CTYPE-} LANG=${LANG-}"
mean() { printf '%s %d.%d\n' "$1" $(( $2 / $3 )) $(( $2 * 10 / $3 % 10 )); }
fail() { echo "# $1: fv.dlg.$2 failed (rc $3)"; exit 3; }
for w in msgbox inputbox menu; do
    case $w in
        msgbox)   K=$W/enter.keys A=(--title T --msgbox 'Hello, world' 0 0) ;;
        inputbox) K=$W/xy.keys A=(--inputbox Name 0 0 ab) ;;
        menu)     K=$W/down.keys A=(--menu Pick 0 0 0 a Apple b Banana c Cherry) ;;
    esac
    L=dlg1.80x24.$w
    H=(--fv-headless --fv-size 80x24 --fv-out /dev/null --fv-keys "$K")
    fv.dlg.run "${H[@]}" "${A[@]}" 2>/dev/null || fail "$L.inproc" run "$?"
    t0=$EPOCHREALTIME
    for (( i = 0; i < N; i++ )); do fv.dlg.run "${H[@]}" "${A[@]}" 2>/dev/null || fail "$L.inproc" run "$?"; done
    t1=$EPOCHREALTIME
    mean "$L.inproc" $(( 10#${t1//[.,]/} - 10#${t0//[.,]/} )) "$N"
    # the session: N+1 copies of the keys (the warm-up call and N timed calls)
    IFS= read -r -d '' kc < "$K"
    all=''
    for (( i = 0; i <= N; i++ )); do all+=$kc; done
    printf '%s' "$all" > "$W/$w.sess.keys"
    fv.dlg.begin --fv-headless --fv-size 80x24 --fv-out /dev/null --fv-keys "$W/$w.sess.keys" 2>/dev/null || fail "$L.session" begin "$?"
    fv.dlg.run "${A[@]}" 2>/dev/null || { r=$?; fv.dlg.end; fail "$L.session" run "$r"; }
    t0=$EPOCHREALTIME
    for (( i = 0; i < N; i++ )); do fv.dlg.run "${A[@]}" 2>/dev/null || { r=$?; fv.dlg.end; fail "$L.session" run "$r"; }; done
    t1=$EPOCHREALTIME
    fv.dlg.end
    mean "$L.session" $(( 10#${t1//[.,]/} - 10#${t0//[.,]/} )) "$N"
done
EOF
    KBOOL_IMAGE=off "$BASH" "$W/inproc.sh" "$ROOT" "$N" "$W" </dev/null
    exit $? ;;
esac
exit 0
