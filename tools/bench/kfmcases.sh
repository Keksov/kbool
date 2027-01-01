#!/usr/bin/env bash
# tools/bench/kfmcases.sh ROOT CASE [N] -- one bench case of the file manager
# kfm (bin/kfm, kcl/fv.fm), run in this (fresh) process by tools/bench/bench.sh
# (suite `kfm`). ROOT is a kbool tree. Prints `LABEL MICROSECONDS` lines (one
# decimal: the mean of one action) and `# TEXT` notes. Everything is measured on
# the real kfm: its unit, its two panels, its painter, its keys. Headless
# (--fv-headless): the frames go to /dev/null, no terminal is touched.
#
# INSIDE kfm (every case but fm-start): `fv.fm.main --fv-headless …` in this
# process (KBOOL_IMAGE=off); when it comes to the application's Run, the case
# takes over and calls that Run itself, once per measurement, with the keys (the
# bytes a terminal sends) in a file of their own that ends with F10, kfm's quit.
# One action = the Run with N keys minus the least of 3 Runs with F10 alone,
# over N. Keys waiting in a file leave no pause between them: the work kfm does
# in an idle tick is not part of a key's row.
#
# WHAT IS CHECKED. After every timed Run the case looks at kfm's own state (the
# folder, the focus, the top row, the marks, the order) and at the screen as it
# was sent (fv.video's copy of what the terminal shows: every name of the page
# in its row); key rows also run once untimed first: each time kfm asks for
# the next key, something was sent since the key before, and nothing drawn is
# still unsent. A key file that ends before F10 was taken, a message box
# or anything on stderr is a failure too, and so is a mean below 0. A failure: no rows of the case, a
# message, rc 3.
#
# CASE (80x24 unless named):
#   fm-start      a spawned `bash ROOT/bin/kfm DIR1 DIR2` (40 files each), F10:
#                 fm.start.frame   launch -> the first event read returned (both
#                                  panels painted, one key read: --fv-times)
#                 fm.start         launch -> the launcher's mark after its exit
#                 fm.start.loaded  launch -> the unit loaded
#                 through a valid load image (warmed first, its background
#                 writer waited for); fm.start.plain(.frame, .loaded): the same
#                 with KBOOL_IMAGE=off; fm.start.bash: a fresh `bash empty.sh`
#                 (the script's own mark). Interleaved, (N + 1) / 2 starts each.
#                 The images live under $IMGBENCH_TMP (bench.sh's: one folder
#                 per side) or a temp folder of its own. Not in these rows:
#                 the terminal's set-up (headless) and the reading of the
#                 settings (none are)
#   fm-paint-80   fm.paint         the first paint of two panels of 100 files
#   fm-paint-200  fm.paint.200x50  (as fvviews' W.paint: before each Run,
#                 untimed, the application's InitScreen and its "not shown yet"
#                 state; also the panels' texts of size, date and name emptied).
#                                  A repaint in a warm process: fv.video's own
#                                  caches (colours, rows) stay filled, a
#                                  process's very first paint costs more
#   fm-keys       fm.down          Down inside the page
#                 fm.scroll        Down on the bottom row, a row never shown before
#                 fm.pgdn.ascii, fm.pgdn.cyr, fm.pgdn.cjk
#                                  PgDn, every page never shown before (names
#                                  `report00001.txt`, Cyrillic, CJK; the last two
#                                  need a UTF-8 locale)
#                 fm.tab           Tab, the other panel
#                 fm.ins           Ins: the row marked, the focus one down
#   fm-open       fm.open.1k, fm.open.10k
#                                  Enter on a folder of that many files -> the
#                                  panel painted: the mean of 3 opens after
#                 fm.open.1k.first, fm.open.10k.first
#                                  the first open since the files were made
#                                  (on Windows the first stat of a file is far
#                                  slower than the next)
#                 fm.sort.size.10k the order by size, in that panel. kfm has no
#                                  key of its own for it: F9 Down s (the menu)
#                                  minus F9 Down Esc
#   fm-open-100k  fm.open.100k     one open, the first one; Linux only, empty files
#                 fm.open.100k.esc a second open, an Esc typed as the read
#                                  comes to the slice in the middle (2,000
#                                  entries a slice) -> kfm shows the part it has
#                                  and asks for the next key. kfm looks for a
#                                  key between two slices of the read only: the
#                                  row holds the rest of that slice and the
#                                  sorting and painting of the half read
#   fm-copy-1k    fm.copy.1k       F5, Enter on a folder of 10 x 100 files of
#                                  0-1023 bytes -> the copy done and the panels
#                                  read again (one `cp -r` of it, in no row,
#                                  comes first: every copy timed reads files
#                                  that were read before)
#                 fm.copy.1k.cp    `cp -r` of the same folder: the mean of one
#                                  before kfm's and one after it
#   fm-copy-10k   fm.copy.10k, .cp the same with 100 x 100 files; not on the
#                                  Windows runtimes (a note)
#   fm-arc-open   fm.arc.open.zip.1k, fm.arc.open.tgz.1k, fm.arc.open.zip.10k
#                                  Enter on an archive of that many files -> the
#                                  panel painted: one open, after an untimed one
#                 fm.arc.open.zip.1k.first
#                                  the first archive since kfm's start: its
#                                  plugin and the archive unit are loaded too
#   fm-arc-copy   an archive of 50 files of 20,000 bytes, kfm told of one (an
#                 untimed round of each first) -> the job done, the panels read:
#                 fm.arc.out.tgz, .zip    F5, Enter: out of it
#                 fm.arc.in.tgz, .zip     F5, Enter: a 51st file into it
#                 fm.arc.move.tgz         F6, Enter: out of it, and deleted there
#                                  The archive is a fresh copy of the first one
#                                  before each (fm-arc-*: the keys from a FIFO)
#   fm-shellout   no row: a note saying what a headless run cannot measure
#   fm-idle       fm.idle.cpu      kfm's CPU time (user + system, `times`) in
#                                  10 s without a key (fm-copy-*, fm-idle: the
#                                  keys come from a FIFO this process holds
#                                  open, so kfm waits for keys as it does at a
#                                  terminal: timed reads)
# A tree without bin/kfm and kcl/fv.fm, or whose unit lacks a function a case
# needs: a note and no rows (rc 0). N (default 10): keys, paints per measurement.
#
# KFM_SETTINGS is empty in every start (no settings read or written), the user's
# image cache is never used. The fixtures are made in one temp folder without a
# process per file and removed at the end.
set -u
ROOT=${1:?usage: kfmcases.sh ROOT CASE [N]}
CASE=${2:?usage: kfmcases.sh ROOT CASE [N]}
N=${3:-10}
[[ $N == [1-9]* && $N != *[!0-9]* && ${#N} -le 4 ]] || { echo "kfmcases.sh: N must be a positive count (at most 9999)" >&2; exit 2; }
[[ -f $ROOT/kbool.sh ]] || { echo "kfmcases.sh: no kbool.sh in '$ROOT'" >&2; exit 2; }
KB_W=80 KB_H=24
case $CASE in
    fm-paint-200) KB_W=200 KB_H=50 ;;
    fm-start|fm-paint-80|fm-keys|fm-open|fm-open-100k|fm-copy-1k|fm-copy-10k|fm-arc-open|fm-arc-copy|fm-shellout|fm-idle) ;;
    *) echo "kfmcases.sh: unknown case '$CASE'" >&2; exit 2 ;;
esac
if [[ ! -f $ROOT/bin/kfm || ! -f $ROOT/kcl/fv.fm/fv.fm.sh ]]; then
    echo "# note: no kfm in this tree (bin/kfm, kcl/fv.fm): no rows"
    exit 0
fi
KB_WIN=0
case $OSTYPE in cygwin*|msys*|win32*) KB_WIN=1 ;; esac

case $CASE in
    fm-shellout)
        echo "# fm.shellout: no row. Headless, kfm runs the command but skips the hand-over of the terminal (doneVideo and initVideo with their stty calls, the alternate screen, the full repaint: fv.app.dosShell only does them with a real screen), and that is the cost; it needs a pseudo-terminal (script(1) is not on every runner)"
        exit 0 ;;
    fm-open-100k)
        [[ $OSTYPE == linux* ]] || { echo "# fm.open.100k: measured on Linux only"; exit 0; } ;;
    fm-copy-10k)
        (( ! KB_WIN )) || { echo "# fm.copy.10k: not measured on the Windows runtimes (the fixture, four copies and their removal are 50,000 files; fm.copy.1k is)"; exit 0; } ;;
esac

# (kfm is one file in older trees, several since 2027-01)
if [[ $CASE == fm-arc-* ]] && { [[ ! -f $ROOT/kcl/fv.fmarc/fv.fmarc.sh ]] || ! cat "$ROOT"/kcl/fv.fm/fv.fm*.sh | grep -c '^fv\.fm\._unOut()' >/dev/null; }; then
    echo "# note: this kfm does not know archives, or cannot copy out of them (an older one): $CASE not measured"
    exit 0
fi

ROOT=$(cd "$ROOT" && pwd) || exit 2
unset -v KBOOL_IMAGE KBOOL_IMAGE_DIR KBOOL_IMAGE_CHECK KBOOL_IMAGE_CHAIN KBOOL_IMAGE_LAZY VERBOSE_KKLASS __KK_IMG_BGLIMIT \
    KFM_JAIL KFM_FORCE FV_APP_HEADLESS FV_SCREEN_W FV_SCREEN_H FV_VIDEO_ASCII FV_VIDEO_OUT_FD FV_KEY_FD GLOBSORT CDPATH GLOBIGNORE
export KFM_SETTINGS='' FV_COLORS=256
loc=${LC_ALL:-${LC_CTYPE:-${LANG:-}}}
if [[ -n $loc ]] && [[ -n $( { LC_ALL=$loc; } 2>&1 ) ]]; then
    echo "# the caller's locale '$loc' does not exist: measured with LANG=C"
    { unset LC_ALL LC_CTYPE; export LANG=C; } 2>/dev/null
fi

# ---- the temp folder, failures, rows ---------------------------------------------
KB_T=$(mktemp -d "${TMPDIR:-/tmp}/kfmbench.XXXXXX") || exit 2
KB_PID=$BASHPID KB_SLP='' KB_IMG='' KB_ROWS=()
# kb_bgstop -- the background image writers this script's starts left in KB_IMG
# (fm-start's image folder, only its own: a marker NAME.bg each) stopped: TERM,
# then KILL, to the process group and the pid (fvdlgcases.sh's rule)
kb_bgstop() {
    local f t o p g q i
    [[ -n $KB_IMG ]] || return 0
    for f in "$KB_IMG"/*.bg; do
        [[ -e $f ]] || continue
        { IFS=' ' read -r t o p g q < "$f"; } 2>/dev/null || continue
        [[ -n $p && $p != *[!0-9]* ]] || continue
        [[ -n $q && $q != *[!0-9]* && $q != 0 ]] && kill -TERM -- "-$q" 2>/dev/null
        kill -TERM "$p" 2>/dev/null
        sleep 1
        [[ -n $q && $q != *[!0-9]* && $q != 0 ]] && kill -KILL -- "-$q" 2>/dev/null
        kill -KILL "$p" 2>/dev/null
        # (until they are gone, at most 5 s: one still dying may make a file)
        for (( i = 0; i < 50; i++ )); do
            kill -0 "$p" 2>/dev/null || { [[ -n $q && $q != *[!0-9]* && $q != 0 ]] && kill -0 -- "-$q" 2>/dev/null; } || break
            sleep 0.1
        done
    done
}
# cleanup -- in this process only (a subshell inherits the function): a writer
# still at work and the idle case's timer stopped, the temp folder removed
cleanup() {
    [[ $BASHPID == "$KB_PID" ]] || return 0
    kb_bgstop
    if [[ -n $KB_SLP ]]; then kill "$KB_SLP" 2>/dev/null; wait "$KB_SLP" 2>/dev/null; KB_SLP=''; fi
    [[ -n $KB_T ]] || return 0
    chmod -R u+rwx "$KB_T" 2>/dev/null
    rm -rf -- "$KB_T" 2>/dev/null || { sleep 1; rm -rf -- "$KB_T"; }
    KB_T=''
}
trap cleanup EXIT
trap 'exit 143' TERM
trap 'exit 130' INT
KB_T=$(cd "$KB_T" && pwd -P) || exit 2
KB_ERR=$KB_T/stderr KB_KF=$KB_T/keys
: > "$KB_ERR"
exec {KB_E}>&2
# kb_die TEXT -- the case ends without rows
kb_die() {
    local s='' l y
    if [[ -s $KB_ERR ]]; then s=$(< "$KB_ERR"); s="; stderr: ${s:0:600}"; fi
    printf 'kfmcases.sh: %s: %s%s\n' "$CASE" "$1" "$s" >&"$KB_E"
    # (the screen as last sent: what kfm was showing instead)
    if [[ -n ${__FV_VS_OCH[1]+x} ]]; then
        for (( y = 0; y < KB_H; y++ )); do l=${__FV_VS_OCH[y]-}; printf '  |%s|\n' "${l//$'\x01'/}" >&"$KB_E"; done
    fi
    cleanup
    exit 3
}
# kb_row LABEL TOTAL-US COUNT -- a row, printed at the end (kb_done). A total below 0
# (less than the Run without the action) is no measurement
kb_row() {
    local d=$(( $2 * 10 / $3 )) r
    (( $2 >= 0 )) || kb_die "$1: the time is below that of a Run without it ($2 us)"
    printf -v r '%s %d.%d' "$1" $(( d / 10 )) $(( d % 10 ))
    KB_ROWS+=("$r")
}
kb_done() {
    [[ ! -s $KB_ERR ]] || kb_die 'something was written to stderr'
    if (( ${#KB_ROWS[@]} )); then printf '%s\n' "${KB_ROWS[@]}"; fi
}
kb_now() { REPLY=${EPOCHREALTIME/[.,]/}; REPLY=$(( 10#$REPLY )); }

# ---- the fixtures -----------------------------------------------------------------
printf -v KB_PAD '%1024s' ''
KB_PAD=${KB_PAD// /x}
# kb_files DIR FORMAT COUNT [empty] -- COUNT files `printf FORMAT 1…COUNT` of
# 0-1023 bytes (no two neighbours the same size)
kb_files() {
    local i n k
    mkdir -p "$1" || kb_die "cannot make $1"
    for (( i = 1; i <= $3; i++ )); do
        # shellcheck disable=SC2059
        printf -v n "$2" "$i"
        k=$(( i * 7919 % 1024 ))
        if [[ ${4-} == empty ]]; then : > "$1/$n" || kb_die "cannot write $1/$n"
        else printf '%s' "${KB_PAD:0:k}" > "$1/$n" || kb_die "cannot write $1/$n"; fi
    done
}

# kb_le N BYTES -> REPLY = N, the lowest byte first, as `\xHH` for printf
kb_le() {
    local n=$1 i h
    REPLY=''
    for (( i = 0; i < $2; i++ )); do printf -v h '\\x%02x' $(( n & 255 )); REPLY+=$h n=$(( n >> 8 )); done
}
# kb_zip FILE FORMAT COUNT BODY CRC -- a zip written here, for no tool is on every
# host: COUNT files `printf FORMAT 1…COUNT` (all names of one length), not
# packed, each with the text BODY, whose CRC-32 is CRC
kb_zip() {
    local i n o=0 c a z nl
    local -a dir=()
    # shellcheck disable=SC2059
    printf -v n "$2" 1
    nl=${#n}
    kb_le "$5" 4; c=$REPLY; kb_le "${#4}" 4; c+=$REPLY$REPLY; kb_le "$nl" 2; c+=$REPLY
    # (version 2.0, no flags, stored, 2026-07-01 08:00)
    a='\x14\x00\x00\x00\x00\x00\x00\x40\xe1\x5c'$c'\x00\x00'
    z='PK\x01\x02\x14\x03'$a'\x00\x00\x00\x00\x00\x00\x00\x00\xa4\x81'
    {
        for (( i = 1; i <= $3; i++ )); do
            # shellcheck disable=SC2059
            printf -v n "$2" "$i"
            # shellcheck disable=SC2059
            printf 'PK\x03\x04'"$a"
            printf '%s%s' "$n" "$4"
            kb_le "$o" 4
            dir+=("$z$REPLY$n")
            o=$(( o + 30 + nl + ${#4} ))
        done
        # shellcheck disable=SC2059
        for i in "${dir[@]}"; do printf "$i"; done
        kb_le "$3" 2; c='PK\x05\x06\x00\x00\x00\x00'$REPLY$REPLY
        kb_le $(( $3 * (46 + nl) )) 4; c+=$REPLY; kb_le "$o" 4
        # shellcheck disable=SC2059
        printf "$c$REPLY"'\x00\x00'
    } > "$1" || kb_die "cannot write $1"
}
# kb_text [crc] -> KB_TX = 20,000 hex digits, no two texts alike (packed they
# are half of it); with crc KB_CRC = its CRC-32
kb_text() {
    local i j h c=$(( 0xffffffff )) k
    local -a w=() t=()
    for (( i = 0; i < 2500; i++ )); do printf -v h '%08x' "$SRANDOM"; w+=("$h"); done
    printf -v KB_TX '%s' "${w[@]}"
    [[ -n ${1-} ]] || return 0
    for (( i = 0; i < 256; i++ )); do
        k=$i
        for (( j = 0; j < 8; j++ )); do k=$(( k & 1 ? (k >> 1) ^ 0xedb88320 : k >> 1 )); done
        t+=("$k")
    done
    for h in "${w[@]}"; do
        for (( j = 0; j < 8; j++ )); do
            k=$(( 16#${h:j:1} ))
            c=$(( (c >> 8) ^ t[(c ^ (k < 10 ? 48 + k : 87 + k)) & 255] ))
        done
    done
    KB_CRC=$(( c ^ 0xffffffff ))
}

# ---- fm-start -----------------------------------------------------------------------
if [[ $CASE == fm-start ]]; then
    [[ -f $ROOT/kkore/kimgbg.sh ]] || { echo "# note: this kbool has no kk.image --background: fm-start not measured"; exit 0; }
    side=${ROOT//[!A-Za-z0-9]/_}
    (( ${#side} <= 60 )) || side=${side: -60}
    D=$KB_T/img
    if [[ -n ${IMGBENCH_TMP-} && -d ${IMGBENCH_TMP-} ]]; then D=$IMGBENCH_TMP/kfm.$side; fi
    mkdir -p "$D" || exit 2
    KB_IMG=$D
    TIMES=0
    grep -q -e '--fv-times' "$ROOT/kcl/fv.fm/fv.fm.sh" && TIMES=1
    (( TIMES )) || echo "# this fv.fm has no --fv-times: no .frame / .loaded rows"
    kb_files "$KB_T/left" 'left%03d.txt' 40
    kb_files "$KB_T/right" 'right%03d.txt' 40
    printf '\e[21~' > "$KB_KF"
    printf '%s\n' 'source "$1/kbool.sh" || exit 2' 'kk.image --path fv.fm' > "$KB_T/probe.sh"
    printf '%s\n' 'printf "%s\n" "$EPOCHREALTIME" > "$1"' > "$KB_T/empty.sh"
    # start OFF [LIMIT [OUT]] -> US, LOADED_US, FRAME_US: one kfm; OFF is its
    # KBOOL_IMAGE, LIMIT its __KK_IMG_BGLIMIT (empty: kimgbg's own), OUT the
    # frames' file; rc not 0 when it failed (4: a mark is missing)
    start() {
        local t0 t1 rc n t
        local -a ta=()
        LOADED_US='' FRAME_US=''
        if (( TIMES )); then ta=(--fv-times "$KB_T/times"); : > "$KB_T/times"; fi
        kb_now; t0=$REPLY
        KBOOL_IMAGE_DIR=$D KBOOL_IMAGE=$1 __KK_IMG_BGLIMIT=${2-} "$BASH" "$ROOT/bin/kfm" --fv-headless --fv-size 80x24 \
            --fv-out "${3:-/dev/null}" --fv-keys "$KB_KF" ${ta[@]+"${ta[@]}"} "$KB_T/left" "$KB_T/right" </dev/null >/dev/null 2>>"$KB_ERR"
        rc=$?
        kb_now; t1=$REPLY
        US=$(( t1 - t0 ))
        if (( TIMES && rc == 0 )); then
            while read -r n t; do
                t=${t/[.,]/}
                case $n in loaded) LOADED_US=$(( 10#$t - t0 )) ;; frame) FRAME_US=$(( 10#$t - t0 )) ;; esac
            done < "$KB_T/times"
            [[ -n $LOADED_US && -n $FRAME_US ]] && (( 0 < LOADED_US && LOADED_US < FRAME_US && FRAME_US < US )) || return 4
        fi
        return "$rc"
    }
    # shown OFF -- an untimed start whose frames hold both panels' files and the key bar
    shown() {
        local s x
        start "$1" '' "$KB_T/frames" || kb_die "kfm failed (rc $?, KBOOL_IMAGE='$1')"
        s=$(< "$KB_T/frames")
        for x in left001 left010 right001 right010 1Help; do
            # (`1Help`: the digit and the word have colours of their own)
            [[ $x != 1Help ]] || x=Help
            [[ $s == *"$x"* ]] || kb_die "no '$x' in kfm's frames (KBOOL_IMAGE='$1')"
        done
    }
    # valid -> rc 0 when the image kfm would load is there and valid
    valid() { KBOOL_IMAGE_DIR=$D "$BASH" "$KB_T/probe.sh" "$ROOT" >/dev/null 2>&1 </dev/null; }
    # stamps -> REPLY = the images' second lines (each holds its writer's nonce)
    stamps() {
        local f l
        REPLY=''
        for f in "$D"/*.img; do [[ -f $f ]] || continue; { IFS= read -r l; IFS= read -r l; } < "$f"; REPLY+="$l|"; done
    }
    # bgwait S -> rc 0 when no background writer's marker is left (polled every
    # 0.2 s, at most S s); else the writer is stopped, rc 1
    bgwait() {
        local n=$(( $1 * 5 )) f any
        while (( n-- > 0 )); do
            any=0
            for f in "$D"/*.bg; do [[ -e $f ]] && any=1; done
            (( any )) || return 0
            sleep 0.2
        done
        kb_bgstop
        return 1
    }
    # a miss starts the image's writer in the background; it gets 600 s (kimgbg's
    # 120 s are short for the lazy image on a slow Windows runner)
    ok=0
    for (( i = 0; i < 2; i++ )); do
        if valid; then ok=1; break; fi
        start '' 600 || kb_die "kfm failed (rc $?) at the first start"
        bgwait 620 || echo "# fm-start: a background image writer still ran after 620 s (stopped)"
    done
    if (( ! ok )) && valid; then ok=1; fi
    (( ok )) || echo "# fm.start, .frame, .loaded: no row, no valid load image after two first starts"
    stamps; stamp=$REPLY
    (( ! ok )) || shown ''
    shown off
    n=$(( (N + 1) / 2 ))
    s0=0 s1=0 s2=0 p0=0 p1=0 p2=0 b0=0
    for (( i = 0; i < n; i++ )); do
        if (( ok )); then
            start '' || kb_die "kfm failed (rc $?)"
            s0=$(( s0 + US )) s1=$(( s1 + ${FRAME_US:-0} )) s2=$(( s2 + ${LOADED_US:-0} ))
        fi
        start off || kb_die "kfm failed (rc $?, KBOOL_IMAGE=off)"
        p0=$(( p0 + US )) p1=$(( p1 + ${FRAME_US:-0} )) p2=$(( p2 + ${LOADED_US:-0} ))
        kb_now; t0=$REPLY
        "$BASH" "$KB_T/empty.sh" "$KB_T/mark" </dev/null >/dev/null 2>>"$KB_ERR" || kb_die 'a bare bash failed'
        read -r t1 < "$KB_T/mark" || kb_die 'a bare bash left no mark'
        t1=${t1/[.,]/}
        b0=$(( b0 + 10#$t1 - t0 ))
    done
    # (every timed start must have been a hit: no writer started, the same image)
    if (( ok )); then
        for f in "$D"/*.bg; do
            if [[ -e $f ]]; then bgwait 620; kb_die 'a timed start missed the image (it started a writer)'; fi
        done
        stamps
        [[ $REPLY == "$stamp" ]] || kb_die 'the image was written again during the timing'
        (( ! TIMES )) || kb_row fm.start.frame "$s1" "$n"
        kb_row fm.start "$s0" "$n"
        (( ! TIMES )) || kb_row fm.start.loaded "$s2" "$n"
    fi
    (( ! TIMES )) || kb_row fm.start.plain.frame "$p1" "$n"
    kb_row fm.start.plain "$p0" "$n"
    (( ! TIMES )) || kb_row fm.start.plain.loaded "$p2" "$n"
    kb_row fm.start.bash "$b0" "$n"
    kb_done
    exit 0
fi

# ---- inside kfm ----------------------------------------------------------------------
export KBOOL_IMAGE=off
source "$ROOT/kbool.sh" || exit 2
kk.uses fv.fm || exit 2
for f in fv.fm.main fv.fm._load fv.fm._push fv.fm._pull fv.fm._act fv.fm._markAll fv.fm._msg fv.fm._copy fv.fm._cfDlg fv.fm._edlg \
    fv.fm._appIdle fv.fm._kmap fv.fm._go tdirectory.entriesStat \
    fv.views._virt fv.views._showNow fv.video.updateScreen fv.drivers.getEvent fv.keyboard.flush; do
    declare -F "$f" >/dev/null || { echo "# note: no $f in this kcl (an older kfm): $CASE not measured"; exit 0; }
done
K_F10=$'\e[21~' K_F9=$'\e[20~' K_F5=$'\e[15~' K_F6=$'\e[17~' K_ESC=$'\e[27u' K_DOWN=$'\e[B' K_PGDN=$'\e[6~' K_INS=$'\e[2~'

# kb_run KEYS [FD] -- one Run of kfm's application over KEYS + F10; T its
# microseconds, KB_END its end. With FD the keys are written into that FIFO instead of the file
# (F10 only when KEYS is F10 itself)
kb_run() {
    local t0 fd=${2-}
    if [[ -n $fd ]]; then printf '%s' "$1" >&"$fd"
    else printf '%s%s' "$1" "$K_F10" > "$KB_KF"; exec {KB_KFD}<"$KB_KF"; fd=$KB_KFD; fi
    FV_KEY_FD=$fd      # (fv.fm._main's local: this runs below it)
    fv.keyboard.flush
    kb_now; t0=$REPLY
    fv.views._virt "$__FV_FM_APP" Run
    kb_now; KB_END=$REPLY T=$(( REPLY - t0 ))
    if [[ -z ${2-} ]]; then exec {KB_KFD}<&-; fi
    (( ! ${__FV_VW_EOF:-0} )) || kb_die 'the keys ended before kfm took F10'
}
# kb_base [SETUP] -- B = the least of 3 Runs with F10 alone, SETUP before each
kb_base() {
    local i
    for (( i = 0; i < 3; i++ )); do
        if [[ -n ${1-} ]]; then "$1"; fi
        kb_run ''
        if (( i == 0 || T < B )); then B=$T; fi
    done
}
# kb_load N DIR [NAME] -- panel N on DIR (the focus on NAME), as kfm loads it; untimed
kb_load() {
    fv.fm._load "$1" "$2" '' "${3-}" || kb_die "kfm cannot list $2"
    kb_settle
}
# kb_settle -- what waits for the screen is shown and the application's idle
# work done (the command set after a window switch …), outside the timing
kb_settle() {
    fv.views._showNow
    fv.views._virt "$__FV_FM_APP" Idle
    fv.views._showNow
}
# kb_place FOCUS TOP -- panel 0 active, there
kb_place() {
    kb_active
    if [[ $REPLY != 0 ]]; then fv.views.select "${__FV_FM_W[0]}"; fi
    __FV_FM_FOC[0]=$1 __FV_FM_TOP[0]=$2
    fv.fm._push 0
    fv.views.drawView "${__FV_FM_P[0]}"
    kb_settle
    kb_at 0; [[ $REPLY == "$1 $2" ]] || kb_die "the panel would not go to row $1, top $2 (it is at $REPLY)"
}
kb_active() { local __fvm_an; fv.fm._act; REPLY=$__fvm_an; }
# kb_at N -> REPLY = `FOCUSED TOP` of panel N's list
kb_at() { local -n kb_d=${__FV_FM_P[$1]}_data; REPLY="${kb_d[Focused]} ${kb_d[TopItem]}"; }
kb_page() { local -n kb_d=${__FV_FM_P[$1]}_data; REPLY=${kb_d[SizeY]}; }
# kb_seen N -- the screen as sent shows panel N's page: in each of its rows the
# name of its item (up to the last dot; the fixtures' fit the column)
kb_seen() {
    local -n kb_d=${__FV_FM_P[$1]}_data kb_ns=__FMFV_${1}_dn
    local y r l k n=0 ok=0 top=${kb_d[TopItem]} h=${kb_d[SizeY]} x0=$(( $1 * KB_W / 2 ))
    for (( y = 1; y <= 3 && ! ok; y++ )); do
        ok=1 n=0
        for (( r = 0; r < h; r++ )); do
            k=${kb_ns[top + r]-}
            [[ -n $k ]] || break
            l=${__FV_VS_OCH[y + r]-}
            l=${l:x0:KB_W / 2}
            [[ ${l//$'\x01'/} == *"${k%.*}"* ]] || { ok=0; break; }
            n=$(( n + 1 ))
        done
    done
    (( ok && n > 0 ))
}
# kb_bar -- panel 0's focused row stands out on the screen as sent: its colours
# are not those of the file next to it (the row below, on the last row the one above)
kb_bar() {
    local y l n f='' g='' r
    local -n kb_d=${__FV_FM_P[0]}_data kb_ns=__FMFV_0_dn
    n=${kb_ns[kb_d[Focused]]-} r=1
    if (( kb_d[Focused] == kb_d[TopItem] + kb_d[SizeY] - 1 )); then r=-1; fi
    for (( y = 1; y < KB_H - 3; y++ )); do
        l=${__FV_VS_OCH[y]:0:KB_W / 2}
        if [[ ${l//$'\x01'/} == *"${n%.*}"* ]]; then f=${__FV_VS_OAT[y]:2:1} g=${__FV_VS_OAT[y + r]:2:1}; break; fi
    done
    [[ -n $f && $f != "$g" ]]
}
# kb_watch KEYS -- an untimed kb_run that looks at each read of an event
# (fv.drivers.getEvent). KB_SHOWN = the reads before which a screen update sent
# something since the read before (fv.video.updateScreen, counted when a row it
# has to look at, __FV_VS_DX1, came out with another text or colour in the copy
# of what the terminal shows); KB_HELD = the rows drawn but not sent at a read
kb_watch() {
    local us ge
    us=$(declare -f fv.video.updateScreen) ge=$(declare -f fv.drivers.getEvent)
    eval "kb_o_$us"
    eval "kb_o_$ge"
    KB_SENT=0 KB_SHOWN=0 KB_HELD=0 KB_READS=0
    fv.video.updateScreen() {
        local kb_y kb_r=0 kb_c=0
        local -a kb_ys=() kb_t=()
        kb_ys=("${!__FV_VS_DX1[@]}")
        for kb_y in ${kb_ys[@]+"${kb_ys[@]}"}; do kb_t[kb_y]=${__FV_VS_OCH[kb_y]-}$'\x02'${__FV_VS_OAT[kb_y]-}; done
        kb_o_fv.video.updateScreen "$@" || kb_r=$?
        for kb_y in ${kb_ys[@]+"${kb_ys[@]}"}; do
            if [[ ${kb_t[kb_y]} != "${__FV_VS_OCH[kb_y]-}"$'\x02'"${__FV_VS_OAT[kb_y]-}" ]]; then kb_c=1; break; fi
        done
        KB_SENT=$(( KB_SENT + kb_c ))
        return "$kb_r"
    }
    fv.drivers.getEvent() {
        local kb_y
        for kb_y in "${!__FV_VS_DX1[@]}"; do
            if [[ ${__FV_VS_CH[kb_y]} != "${__FV_VS_OCH[kb_y]-}" || ${__FV_VS_AT[kb_y]} != "${__FV_VS_OAT[kb_y]-}" ]]; then KB_HELD=$(( KB_HELD + 1 )); fi
        done
        if (( KB_READS++ && KB_SENT )); then KB_SHOWN=$(( KB_SHOWN + 1 )); fi
        KB_SENT=0
        kb_o_fv.drivers.getEvent "$@"
    }
    kb_run "$1"
    eval "$us"
    eval "$ge"
    unset -f kb_o_fv.video.updateScreen kb_o_fv.drivers.getEvent
}
# kb_act LABEL SETUP KEY PER-RUN CHECK -- N times KEY in kfm, at most PER-RUN in
# one Run. SETUP (untimed) before every Run, `CHECK COUNT` after it. One untimed
# Run first (kb_watch): every key's change was sent before the next key was read
kb_act() {
    local label=$1 setup=$2 key=$3 per=$4 check=$5 left=$N u i ks sum=0
    B=0
    kb_base "$setup"
    u=$(( N < per ? N : per )) ks=''
    for (( i = 0; i < u; i++ )); do ks+=$key; done
    "$setup"
    kb_watch "$ks"
    (( ! KB_HELD )) || kb_die "$label: kfm read a key with $KB_HELD changed rows not sent"
    (( KB_SHOWN >= u )) || kb_die "$label: $u keys, the screen sent anew after $KB_SHOWN of them"
    "$check" "$u" || kb_die "$label: $u keys did not do it ($KB_WHY)"
    while (( left > 0 )); do
        u=$(( left < per ? left : per )) ks=''
        for (( i = 0; i < u; i++ )); do ks+=$key; done
        "$setup"
        kb_run "$ks"
        sum=$(( sum + T - B )) left=$(( left - u ))
        "$check" "$u" || kb_die "$label: $u keys did not do it ($KB_WHY)"
    done
    kb_row "$label" "$sum" "$N"
}
# (the setups and the checks; KB_FRESH = the first row never shown yet, KB_PG the page)
s_down() { kb_place 1 0; }
c_down() { kb_at 0; KB_WHY="at $REPLY"; [[ $REPLY == "$(( 1 + $1 )) 0" ]] && kb_seen 0 && kb_bar; }
s_scroll() { kb_place $(( KB_FRESH - 1 )) $(( KB_FRESH - KB_PG )); }
c_scroll() {
    KB_FRESH=$(( KB_FRESH + $1 ))
    kb_at 0; KB_WHY="at $REPLY, not at the bottom row $(( KB_FRESH - 1 ))"
    [[ $REPLY == "$(( KB_FRESH - 1 )) $(( KB_FRESH - KB_PG ))" ]] && kb_seen 0 && kb_bar
}
c_pgdn() {
    KB_FRESH=$(( KB_FRESH + $1 * KB_PG ))
    kb_at 0; KB_WHY="at $REPLY, not at the bottom row $(( KB_FRESH - 1 ))"
    [[ $REPLY == "$(( KB_FRESH - 1 )) $(( KB_FRESH - KB_PG ))" ]] && kb_seen 0 && kb_bar
}
c_tab() { kb_active; KB_WHY="panel $REPLY active"; [[ $REPLY == $(( $1 % 2 )) ]] && kb_seen 0 && { if (( $1 % 2 )); then ! kb_bar; else kb_bar; fi; }; }
s_ins() { fv.fm._markAll 0 0; kb_place 1 0; }
c_ins() {
    kb_at 0; KB_WHY="at $REPLY, ${__FV_FM_MCN[0]} marked"
    [[ $REPLY == "$(( 1 + $1 )) 0" && ${__FV_FM_MCN[0]} == "$1" && -n ${__FMFV_0_marks[$KB_FIRST]+x} ]] && kb_seen 0
}

# kb_opened LABEL NAME COUNT -- panel 0 shows the folder NAME, all of it
kb_opened() {
    [[ ${__FV_FM_D[0]} == "$KB_T/tree/$2" ]] || kb_die "$1: the panel is in ${__FV_FM_D[0]}"
    (( ${#__FMFV_0_ord[@]} == $3 + 1 && ! ${__FV_FM_INC[0]:-0} )) || kb_die "$1: ${#__FMFV_0_ord[@]} rows, not $3 and the folder above"
    kb_seen 0 || kb_die "$1: the page is not on the screen"
}
# s_open -- panel 0 in KB_T/tree, the focus on the folder KB_NM
s_open() {
    kb_load 0 "$KB_T/tree" "$KB_NM"
    kb_at 0; [[ ${__FMFV_0_dn[${REPLY% *}]-} == "$KB_NM" ]] || kb_die "the focus is not on $KB_NM"
}
# kb_open LABEL NAME COUNT TIMES -- Enter on the folder NAME of KB_T/tree: the
# first open, LABEL.first, then LABEL over TIMES more; TIMES 0: LABEL is the first
kb_open() {
    local i sum=0
    KB_NM=$2
    kb_base s_open
    for (( i = 0; i <= $4; i++ )); do
        s_open
        kb_run $'\r'
        kb_opened "$1" "$2" "$3"
        if (( i )); then sum=$(( sum + T - B ))
        elif (( $4 )); then kb_row "$1.first" $(( T - B )) 1
        else kb_row "$1" $(( T - B )) 1; fi
    done
    if (( $4 )); then kb_row "$1" "$sum" "$4"; fi
}
# kb_esc LABEL NAME COUNT -- see fm.open.100k.esc above
kb_esc() {
    local i src
    KB_NM=$2 KB_HALF=$(( $3 / 2 )) KB_T0='' KB_GONE=0
    kb_fifo
    kb_until 900
    for (( i = 0; i < 3; i++ )); do
        s_open
        kb_run "$K_F10" "$KB_KW"
        if (( i == 0 || T < B )); then B=$T; fi
    done
    s_open
    src=$(declare -f tdirectory.entriesStat)
    eval "kb_o_$src"
    # (entriesStat P FIRST COUNT: a slice; the ESC byte a terminal sends, alone)
    tdirectory.entriesStat() {
        if [[ -z $KB_T0 ]] && (( $2 >= KB_HALF )); then local REPLY; kb_now; KB_T0=$REPLY; printf '\e' >&"$KB_KW"; fi
        kb_o_tdirectory.entriesStat "$@"
    }
    eval "kb_o_$(declare -f fv.fm._go)"
    # (F10 comes when the folder's opening has returned; the painting is before its read)
    fv.fm._go() { local r=0; kb_o_fv.fm._go "$@" || r=$?; KB_GONE=1; printf '%s' "$K_F10" >&"$KB_KW"; return "$r"; }
    kb_run $'\r' "$KB_KW"
    eval "$src"
    [[ -n $KB_T0 ]] && (( KB_GONE )) || kb_die "$1: no folder was read"
    [[ ${__FV_FM_D[0]} == "$KB_T/tree/$2" && ${__FV_FM_INC[0]:-0} == 1 ]] || kb_die "$1: the read did not stop (${__FV_FM_D[0]}, INC ${__FV_FM_INC[0]:-0})"
    i=${#__FMFV_0_ord[@]}
    (( i > KB_HALF && i < $3 )) || kb_die "$1: $i entries kept of $3"
    kb_seen 0 || kb_die "$1: the page is not on the screen"
    kb_row "$1" $(( KB_END - KB_T0 - B )) 1
    echo "# $1: Esc typed as the read reached entry $KB_HALF of $3, $(( i - 1 )) kept; kfm looks for a key between two slices of the read only, not while it sorts"
}
# kb_sorted -- panel 0's files stand by size, one way or the other
kb_sorted() {
    local i a b=-1 up=1 dn=1 k n=0
    for i in "${__FMFV_0_ord[@]}"; do
        k=${__FMFV_0_name[i]}
        [[ $k != .. ]] || continue
        a=${__FMFV_0_size[i]}
        [[ -n $a && $a != *[!0-9]* ]] || return 1
        if (( n++ )); then (( a >= b )) || up=0; (( a <= b )) || dn=0; fi
        b=$a
    done
    (( n == $1 && up != dn ))
}

# kb_tree DIR DIRS -- DIRS folders of 100 small files each
kb_tree() { local d; for (( d = 1; d <= $2; d++ )); do kb_files "$1/dir$d" 'file%03d.dat' 100; done; }
# kb_same COPY DIRS -- COPY is kb_tree's tree: DIRS x 100 files, each of its
# size (kb_files' rule; a `wc -c` a folder), three compared whole
kb_same() {
    local d i a b n=0 ds s p src=$KB_T/from/src
    local -a fs=()
    ds=("$1"/*)
    KB_WHY="${#ds[@]} folders"
    (( ${#ds[@]} == $2 )) || return 1
    for (( d = 1; d <= $2; d++ )); do
        fs=("$1/dir$d"/*)
        n=$(( n + ${#fs[@]} )) a=0
        while read -r s p; do
            [[ $p == */file*.dat ]] || continue      # (the total)
            i=${p##*/file} i=${i%.dat} a=$(( a + 1 ))
            KB_WHY="dir$d/file$i.dat is $s bytes"
            (( s == 10#$i * 7919 % 1024 )) || return 1
        done < <(wc -c "$1/dir$d"/* 2>/dev/null)
        KB_WHY="$a sizes in dir$d"
        (( a == 100 )) || return 1
    done
    KB_WHY="$n files"
    (( n == $2 * 100 )) || return 1
    for i in "dir1/file001.dat" "dir$2/file100.dat" "dir$2/file050.dat"; do
        KB_WHY="$i differs"
        [[ -f $1/$i ]] || return 1
        a=$(< "$1/$i") b=$(< "$src/$i")
        [[ -n $b && $a == "$b" ]] || return 1
    done
}
kb_cp() {
    local t0
    kb_now; t0=$REPLY
    cp -r "$KB_T/from/src" "$1" 2>>"$KB_ERR" || kb_die "cp -r failed"
    kb_now; T=$(( REPLY - t0 ))
    kb_same "$1" "$2" || kb_die "cp -r did not copy the tree ($KB_WHY)"
}
kb_fifo() {
    mkfifo "$KB_T/keys.fifo" || kb_die 'mkfifo failed'
    exec {KB_KW}<>"$KB_T/keys.fifo"
}
# kb_until S -- kfm's idle tick from now on ends the case S s later: a wait for a
# key that never comes
kb_until() {
    kb_now; KB_DEAD=$(( REPLY + $1 * 1000000 ))
    declare -F kb_o_fv.fm._appIdle >/dev/null && return 0
    eval "kb_o_$(declare -f fv.fm._appIdle)"
    fv.fm._appIdle() {
        kb_now; (( REPLY < KB_DEAD )) || kb_die 'kfm still waits for a key'
        kb_o_fv.fm._appIdle "$@"
    }
}
# kb_copy LABEL DIRS -- see fm-copy-1k above
kb_copy() {
    local label=$1 dirs=$2 a t
    kb_fifo
    eval "kb_o_$(declare -f fv.fm._copy)"
    # (F10 comes when the copy, its boxes closed, has returned)
    fv.fm._copy() { local r=0; kb_o_fv.fm._copy "$@" || r=$?; KB_CPN=$(( KB_CPN + 1 )); printf '%s' "$K_F10" >&"$KB_KW"; return "$r"; }
    kb_until 900
    KB_CPN=0 B=0
    kb_run "$K_F10" "$KB_KW"; B=$T
    kb_run "$K_F10" "$KB_KW"; if (( T < B )); then B=$T; fi
    # (the first copy meets files nobody has read yet: in no row, so that the
    # three timed ones start from the same state)
    kb_cp "$KB_T/cp0" "$dirs"
    kb_cp "$KB_T/cp1" "$dirs"; a=$T
    kb_load 0 "$KB_T/from" src
    kb_at 0; [[ ${__FMFV_0_dn[${REPLY% *}]-} == src ]] || kb_die "$label: the focus is not on the folder"
    kb_run "$K_F5"$'\r' "$KB_KW"; t=$(( T - B ))
    (( KB_CPN == 1 )) || kb_die "$label: F5 did not run a copy"
    (( ! ${#__FV_FM_EP[@]} && ! ${#__FV_FM_CPN[@]} )) || kb_die "$label: the job reported ${__FV_FM_EP[*]-} ${__FV_FM_CPN[*]-}"
    kb_same "$KB_T/to/src" "$dirs" || kb_die "$label: the copy is not the tree ($KB_WHY)"
    shopt -s dotglob
    set -- "$KB_T/to"/*
    shopt -u dotglob
    (( $# == 1 )) || kb_die "$label: something is left beside the copy: $*"
    [[ " ${__FMFV_1_name[*]} " == *' src '* ]] || kb_die "$label: the other panel does not list the copy"
    kb_cp "$KB_T/cp2" "$dirs"
    kb_row "$label" "$t" 1
    kb_row "$label.cp" $(( a + T )) 2
}

# kb_can KIND WHAT ROW... -- rc 0: the archive unit can do that here; else each
# ROW gets a note. (Asked in a process of its own, for it loads the units)
kb_can() {
    local w='' r
    for r in awk od sed find xargs; do [[ -n $(type -P "$r") ]] || w="no $r"; done
    [[ -n $w ]] || w=$( { fv.fm._plLoad arc || { echo 'the plugin cannot be loaded'; exit 0; }
        RESULT=''; tarchive.can "$1" "$2" > /dev/null || echo "${RESULT:-no}"; } 2>/dev/null )
    [[ -n $w ]] || return 0
    w=${w//$'\n'/ }
    for r in "${@:3}"; do echo "# $r: not measured here: $w"; done
    return 1
}
# kb_ends FUNCTION -- F10 comes when it has returned
kb_ends() {
    eval "kb_o_$(declare -f "$1")"
    eval "$1() { local r=0; kb_o_$1 \"\$@\" || r=\$?; KB_CPN=\$(( KB_CPN + 1 )); printf '%s' \"\$K_F10\" >&\"\$KB_KW\"; return \"\$r\"; }"
}
# kb_arc N NAME COUNT -- panel N shows the archive NAME of KB_T/arc, COUNT files
kb_arc() {
    local -n kb_or=__FMFV_${1}_ord
    KB_WHY="panel $1 shows '${__FV_FM_PL[$1]}:${__FV_FM_PD[$1]}', ${#kb_or[@]} rows"
    [[ ${__FV_FM_PL[$1]} == arc && ${__FV_FM_PD[$1]} == *"/arc/$2"* ]] && (( ${#kb_or[@]} == $3 + 1 )) && kb_seen "$1"
}
# kb_arcopen LABEL NAME COUNT [first] -- see fm-arc-open above
kb_arcopen() {
    local i
    for i in 0 1; do
        kb_load 0 "$KB_T/arc" "$2"
        kb_at 0; [[ ${__FMFV_0_dn[${REPLY% *}]-} == "$2" ]] || kb_die "$1: the focus is not on $2"
        KB_CPN=0
        kb_run $'\r' "$KB_KW"
        (( KB_CPN == 1 )) || kb_die "$1: Enter did nothing"
        kb_arc 0 "$2" "$3" || kb_die "$1: the archive is not there: $KB_WHY"
        if (( i )); then kb_row "$1" $(( T - B )) 1
        elif [[ -n ${4-} ]]; then kb_row "$1.first" $(( T - B )) 1; fi
    done
}
# kb_arcdo out|in|move KIND FILE -- see fm-arc-copy above; FILE the archive
kb_arcdo() {
    local i l=fm.arc.$1.$2 f=$KB_T/arc/$3 n=file07.txt k=$K_F5 a=0 c=50 x
    local -a ls=()
    case $1 in in) n=new.txt a=1 c=51 ;; move) k=$K_F6 c=49 ;; esac
    for i in 0 1; do
        # (out of the plugin first: nobody has the archive open when it is replaced)
        kb_load 0 "$KB_T/from"
        kb_load 1 "$KB_T/to"
        rm -f -- "$KB_T/to/file07.txt" && cp "$KB_T/first/$3" "$f" || kb_die "$l: the archive cannot be put back"
        fv.fm._plOpen "$a" arc "$f" || kb_die "$l: the archive does not open"
        kb_active; [[ $REPLY == 0 ]] || fv.views.select "${__FV_FM_W[0]}"
        fv.fm._focus 0 "$n" || kb_die "$l: no $n in the panel"
        kb_settle
        kb_arc "$a" "$3" 50 || kb_die "$l: before the key $KB_WHY"
        KB_CPN=0
        kb_run "$k"$'\r' "$KB_KW"
        (( KB_CPN == 1 )) || kb_die "$l: the key did nothing"
        (( ! ${#__FV_FM_EP[@]} )) || kb_die "$l: the job reported ${__FV_FM_EP[*]-} ${__FV_FM_EM[*]-}"
        kb_arc "$a" "$3" "$c" || kb_die "$l: after it $KB_WHY"
        local -n kb_an=__FMFV_${a}_name
        x=" ${kb_an[*]} "
        if [[ $1 == move ]]; then [[ $x != *" $n "* ]]; else [[ $x == *" $n "* ]]; fi || kb_die "$l: $n in the archive: not as it should be"
        if (( ! a )); then
            if [[ $2 == zip ]]; then x=$KB_T/from/new.txt; else x=$KB_T/from/$n; fi
            [[ $(< "$KB_T/to/$n") == "$(< "$x")" ]] || kb_die "$l: what came out is not $n"
        fi
        shopt -s nullglob dotglob
        ls=("$KB_T/arc"/* "$KB_T/to"/*)
        shopt -u nullglob dotglob
        (( ${#ls[@]} == KB_ARCS + 1 - a )) || kb_die "$l: something is left: ${ls[*]}"
        if (( i )); then kb_row "$l" $(( T - B )) 1; fi
    done
}
# kb_arcs -- the two cases. B first, as kb_copy
kb_arcs() {
    local f=''
    kb_fifo
    kb_ends fv.fm._enter
    kb_ends fv.fm._copy
    kb_until 900
    KB_CPN=0 B=0
    kb_run "$K_F10" "$KB_KW"; B=$T
    kb_run "$K_F10" "$KB_KW"; if (( T < B )); then B=$T; fi
    if [[ $CASE == fm-arc-open ]]; then
        f=first
        if kb_can zip list fm.arc.open.zip.1k fm.arc.open.zip.10k; then kb_arcopen fm.arc.open.zip.1k z1k.zip 1000 first; kb_arcopen fm.arc.open.zip.10k z10k.zip 10000; f=''; fi
        if [[ -n $KB_TAR ]] && kb_can tar.gz list fm.arc.open.tgz.1k; then kb_arcopen fm.arc.open.tgz.1k t1k.tar.gz 1000 ${f:+"$f"}; fi
        return 0
    fi
    for f in _plPut _plMove; do declare -F "fv.fm.$f" > /dev/null || echo "# note: no fv.fm.$f in this kcl (an older kfm): a part of $CASE is not measured"; done
    if [[ -n $KB_TAR ]] && kb_can tar.gz extract fm.arc.out.tgz; then kb_arcdo out tgz t.tar.gz; fi
    if kb_can zip extract fm.arc.out.zip; then kb_arcdo out zip z.zip; fi
    if declare -F fv.fm._plPut > /dev/null; then
        if [[ -n $KB_TAR ]] && kb_can tar.gz add fm.arc.in.tgz; then kb_arcdo in tgz t.tar.gz; fi
        if kb_can zip add fm.arc.in.zip; then kb_arcdo in zip z.zip; fi
    fi
    if [[ -n $KB_TAR ]] && declare -F fv.fm._plMove > /dev/null && kb_can tar.gz delete fm.arc.move.tgz; then kb_arcdo move tgz t.tar.gz; fi
}
# kb_tgz FILE DIR NAME... -- those of DIR packed by the tar that kfm takes, too; KB_TAR
# = '' and a note when there is none
kb_tgz() {
    local RESULT=''
    KB_TAR=''
    if kk.uses ktool && ktool.gnu tar && type -P gzip > /dev/null; then KB_TAR=$RESULT
    else echo "# the .tgz rows of $CASE: not measured here: no GNU tar or no gzip"; return 0; fi
    ( cd "$2" && "$KB_TAR" -cf - -- "${@:3}" | gzip -c > "$1" ) 2>>"$KB_ERR" || kb_die "$1 cannot be packed"
}

# kb_cpu -> REPLY = this process's CPU time so far, user + system, in us (`times`:
# the shell's own line, not its children's)
kb_cpu() {
    local a b v m s f c=0
    times > "$KB_T/times" || kb_die 'times failed'
    read -r a b < "$KB_T/times"
    for v in "$a" "$b"; do
        [[ $v =~ ^([0-9]+)m([0-9]+)[.,]([0-9]+)s$ ]] || kb_die "times said '$a $b'"
        m=${BASH_REMATCH[1]} s=${BASH_REMATCH[2]} f=${BASH_REMATCH[3]}000000
        c=$(( c + (10#$m * 60 + 10#$s) * 1000000 + 10#${f:0:6} ))
    done
    REPLY=$c
}
kb_idle() {
    local c0 s=10 i
    kb_fifo
    mkfifo "$KB_T/nap.fifo" || kb_die 'mkfifo failed'
    kb_until 120
    kb_run "$K_F10" "$KB_KW"      # (the first paint and its idle work: before the 10 s)
    kb_run "$K_F10" "$KB_KW"
    # (up to 3 tries: a clock that was set meanwhile, or a machine that stood
    # still, shows as a time that is not about s)
    for (( i = 0; i < 3; i++ )); do
        # (the wait is a timed read of a FIFO nobody writes: one process, so
        # that killing it leaves no `sleep` behind)
        { read -r -t "$s" _ <> "$KB_T/nap.fifo"; printf '%s' "$K_F10" > "$KB_T/keys.fifo"; } &
        KB_SLP=$!
        kb_cpu; c0=$REPLY
        kb_run '' "$KB_KW"
        kb_cpu; c0=$(( REPLY - c0 ))
        wait "$KB_SLP" 2>/dev/null
        KB_SLP=''
        if (( T >= (s - 1) * 1000000 && T <= (s + 5) * 1000000 )); then break; fi
    done
    (( i < 3 )) || kb_die "kfm took F10 $T us after the start, not about $s s after it (three times)"
    (( c0 >= 0 )) || kb_die "the CPU time went back"
    kb_seen 0 || kb_die 'the panel is not on the screen'
    # (`times` counts in ticks of 1/64 s on Windows: 0 is a reading below one)
    (( c0 )) || { echo "# fm.idle.cpu: no row, below the clock's tick"; return 0; }
    kb_row fm.idle.cpu $(( c0 * 10000000 / T )) 1
}

# kb_body -- the case, called inside fv.fm.main where kfm starts its Run
kb_body() {
    local k loc=${__FV_VS_LOC-}
    kb_page 0; KB_PG=$REPLY
    (( KB_PG >= 10 )) || kb_die "a page of $KB_PG rows"
    # (the first paint, its idle work, the boxes' and keys' first use)
    case $CASE in
        fm-copy-*|fm-arc-*|fm-idle) kb_run '' ;;
        *) kb_run ''; kb_settle; kb_run "$K_DOWN" ;;
    esac
    case $CASE in
        fm-paint-*)
            local lab=fm.paint i sum=0 st
            [[ $CASE != fm-paint-200 ]] || lab=fm.paint.200x50
            kb_place 1 0
            B=0
            kb_base
            st="${__FV_FM_APP}_data[State]"
            for (( i = 0; i < N; i++ )); do
                fv.views._virt "$__FV_FM_APP" InitScreen
                __FV_AP_SHOWN=0
                printf -v "$st" '%s' $(( ${!st} & ~FV_SF_EXPOSED ))
                __FMFV_0_fsz=() __FMFV_0_fdt=() __FMFV_0_fnm=() __FMFV_1_fsz=() __FMFV_1_fdt=() __FMFV_1_fnm=()
                __FV_VS_OCH=()
                kb_run ''
                sum=$(( sum + T - B ))
                kb_seen 0 && kb_seen 1 && kb_bar || kb_die 'the two panels are not on the screen'
            done
            kb_row "$lab" "$sum" "$N" ;;
        fm-keys)
            KB_FIRST=${__FMFV_0_dn[1]}
            kb_act fm.down s_down "$K_DOWN" 12 c_down
            KB_FRESH=$KB_PG
            kb_act fm.scroll s_scroll "$K_DOWN" 1000 c_scroll
            kb_act fm.pgdn.ascii s_scroll "$K_PGDN" 1000 c_pgdn
            kb_act fm.tab s_down $'\t' 1000 c_tab
            kb_act fm.ins s_ins "$K_INS" 12 c_ins
            fv.fm._markAll 0 0
            for k in cyr cjk; do
                if [[ -z $loc ]]; then echo "# fm.pgdn.$k: no UTF-8 locale here: not measured"; continue; fi
                kb_load 0 "$KB_T/$k"
                KB_FRESH=$KB_PG
                kb_act "fm.pgdn.$k" s_scroll "$K_PGDN" 1000 c_pgdn
            done ;;
        fm-open)
            kb_open fm.open.1k n1k 1000 3
            kb_open fm.open.10k n10k 10000 3
            B=0
            local i b=0
            for (( i = 0; i < 2; i++ )); do kb_run "$K_F9$K_DOWN$K_ESC"; if (( i == 0 || T < b )); then b=$T; fi; done
            [[ ${__FV_FM_SORT[0]} == name ]] || kb_die "the order was ${__FV_FM_SORT[0]} before the key"
            kb_run "$K_F9${K_DOWN}s"
            [[ ${__FV_FM_SORT[0]} == size ]] || kb_die "fm.sort.size.10k: the order is ${__FV_FM_SORT[0]}"
            kb_sorted 10000 || kb_die 'fm.sort.size.10k: the files do not stand by size'
            kb_seen 0 || kb_die 'fm.sort.size.10k: the page is not on the screen'
            kb_row fm.sort.size.10k $(( T - b )) 1 ;;
        fm-open-100k)
            kb_open fm.open.100k n100k 100000 0
            echo "# fm.open.100k: one open, the first since the files were made (to compare with the .first rows of 1k and 10k)"
            kb_esc fm.open.100k.esc n100k 100000 ;;
        fm-copy-1k) kb_copy fm.copy.1k 10 ;;
        fm-copy-10k) kb_copy fm.copy.10k 100 ;;
        fm-arc-*) kb_arcs ;;
        fm-idle) kb_idle ;;
    esac
    KB_BODY=1
}

# a message box, the error list, a question: nothing here may open one
fv.fm._msg() { kb_die "kfm opened a message box: $*"; }
fv.fm._edlg() { kb_die "kfm opened its error list: ${__FV_FM_EP[*]-}: ${__FV_FM_ET[*]-} ${__FV_FM_EM[*]-}"; }
fv.fm._cfDlg() { kb_die "kfm asked: $1"; }

KB_D1=$KB_T/left KB_D2=$KB_T/right
case $CASE in
    fm-paint-*|fm-idle)
        kb_files "$KB_D1" 'report%05d.txt' 100
        kb_files "$KB_D2" 'letter%05d.txt' 100 ;;
    fm-keys)
        # (two passes of N keys, the setup's page, the last page)
        k=$(( (2 * N + 4) * 17 + 2 * N ))
        kb_files "$KB_D1" 'report%05d.txt' "$k"
        kb_files "$KB_T/cyr" 'Отчет%05d.txt' "$k"
        kb_files "$KB_T/cjk" '报告文%05d.txt' "$k"
        kb_files "$KB_D2" 'letter%05d.txt' 40 ;;
    fm-open)
        KB_D1=$KB_T/tree
        kb_files "$KB_D1/n1k" 'report%05d.txt' 1000
        kb_files "$KB_D1/n10k" 'report%05d.txt' 10000
        kb_files "$KB_D2" 'letter%05d.txt' 40 ;;
    fm-open-100k)
        KB_D1=$KB_T/tree
        kb_files "$KB_D1/n100k" 'rep%06d.txt' 100000 empty
        kb_files "$KB_D2" 'letter%05d.txt' 40 ;;
    fm-copy-*)
        KB_D1=$KB_T/from KB_D2=$KB_T/to
        mkdir "$KB_D2" || kb_die "cannot make $KB_D2"
        if [[ $CASE == fm-copy-1k ]]; then kb_tree "$KB_D1/src" 10; else kb_tree "$KB_D1/src" 100; fi ;;
    fm-arc-*)
        # (the jobs of the plugin: their files in this temp folder, too)
        mkdir "$KB_T/arc" "$KB_T/first" "$KB_T/to" "$KB_T/from" "$KB_T/jobs" || kb_die 'cannot make the folders'
        export TMPDIR=$KB_T/jobs
        KB_D1=$KB_T/from KB_D2=$KB_T/to
        if [[ $CASE == fm-arc-open ]]; then
            # (0x8cdc1683: the CRC-32 of an `x`)
            kb_zip "$KB_T/arc/z1k.zip" 'report%05d.txt' 1000 x 0x8cdc1683
            kb_zip "$KB_T/arc/z10k.zip" 'report%05d.txt' 10000 x 0x8cdc1683
            kb_files "$KB_T/from" 'report%05d.txt' 1000
            kb_tgz "$KB_T/arc/t1k.tar.gz" "$KB_T/from" report{00001..01000}.txt
        else
            for (( k = 1; k <= 50; k++ )); do
                kb_text
                printf -v f 'file%02d.txt' "$k"
                printf '%s' "$KB_TX" > "$KB_T/from/$f" || kb_die "cannot write $f"
            done
            kb_tgz "$KB_T/first/t.tar.gz" "$KB_T/from" file{01..50}.txt
            # (in the zip, where each file is for itself, one text for all of them)
            kb_text crc
            printf '%s' "$KB_TX" > "$KB_T/from/new.txt" || kb_die 'cannot write new.txt'
            kb_zip "$KB_T/first/z.zip" 'file%02d.txt' 50 "$KB_TX" "$KB_CRC"
            cp "$KB_T/first"/* "$KB_T/arc/" || kb_die 'cannot copy the archives'
            KB_ARCS=1
            if [[ -n $KB_TAR ]]; then KB_ARCS=2; fi
        fi ;;
esac

# the application's Run, once: kb_body instead, then Run with F10 (kfm's own end)
KB_BODY=0
KB_VIRT=$(declare -f fv.views._virt)
eval "kb_v_$KB_VIRT"
fv.views._virt() {
    if [[ ${2-} != Run || ${1-} != "${__FV_FM_APP-}" || -z ${1-} ]]; then kb_v_fv.views._virt "$@"; return; fi
    local kfd=''
    eval "$KB_VIRT"
    kb_body
    # (the end's keys opened anew: a look for a key while kfm read its folders
    # may have taken F10 from its own fd into the buffer, which kb_run drops)
    exec {kfd}<"$KB_T/end.keys"
    FV_KEY_FD=$kfd
    fv.keyboard.flush
    fv.views._virt "$@"
}
printf '%s' "$K_F10" > "$KB_T/end.keys"
fv.fm.main --fv-headless --fv-size "${KB_W}x$KB_H" --fv-keys "$KB_T/end.keys" "$KB_D1" "$KB_D2" 2>>"$KB_ERR" || kb_die "kfm ended with rc $?"
(( KB_BODY )) || kb_die 'kfm never came to its Run'
kb_done
exit 0
