#!/usr/bin/env bash
# tools/bench/fvservecases.sh ROOT CASE [N] -- one bin/fvserve bench case
# (kcl/docs/dev/fv/P5_DESIGN.md §9.2; P5 stage 5c-3), run by tools/bench/bench.sh
# (suite `fvserve`). Prints `LABEL MICROSECONDS` lines (one decimal: the mean of
# the measurement's samples) and `# TEXT` notes.
#
# The server is `bash ROOT/bin/fvserve --fv-headless …` as a coprocess (its
# stdin the commands, its stdout the events), started through
# `kk.image --background fv.serve` (the images in $IMGBENCH_TMP when bench.sh
# set it, else in a folder of this run's own, removed at exit; every background
# writer waited for, at most 150 s). With KEYS the server's key input is a pipe
# held open (`--fv-keys &5`, fed by a `cat` of a named FIFO this script writes:
# a FIFO given directly is refused on the Windows runtimes, F-P5-3), so it
# polls as on a terminal (the adaptive timeout: 0.05 s active, 0.25 s quiet);
# without keys it waits on stdin with a blocking read. The scene: a 50x10
# dialog with a static text, shown. Pauses are timed reads of a FIFO nobody
# writes (no fork). Every session has a watchdog (LIMIT s, default 150: TERM,
# then KILL) and ends by `quit`, `bye`, the server reaped; a session that hangs
# fails the case (rc 3, a note), it is never waited on for ever.
#
# CASE:
#   srv-start   srv.start.hello       launch -> the hello line read, no keys
#                                     (the image warmed first); then quit, bye,
#                                     reaped (untimed). (N + 3) / 4 starts
#               srv.start.hello.lazy  the same through the v2 image
#                                     (KBOOL_IMAGE_LAZY=on, LAZY_PLAN stage
#                                     L3), interleaved; its image (a file of
#                                     its own) warmed with __KK_IMG_BGLIMIT=600,
#                                     its writer waited for up to 620 s; the
#                                     row only when that image says v2 on line
#                                     1; a note when either image was written
#                                     again during the timing
#   srv-active  srv.cmd.frame.active  KEYS, the server active: a `set` of the
#                                     text + `sync` written in one go -> the
#                                     sync's reply (the frame drawn first); a
#                                     random 0-89 ms pause before each (the
#                                     poll's phase). N samples
#               srv.key.event         KEYS: F5 (ESC [ 15 ~, no view takes it)
#                                     written to the key FIFO -> its `key` line
#                                     (the cat's hop included). N samples
#               srv.batch.1000        1000 `set` lines + `sync` in one write ->
#                                     the sync's reply, per command
#               srv.cmd.nop           1000 `sync` lines in one write -> the
#                                     last reply, per command (the parse +
#                                     dispatch floor; the client's reads of the
#                                     1000 replies overlap the server's work)
#   srv-quiet   srv.idle.cpu          KEYS: 2.5 s pause (the server goes quiet
#                                     2 s after the last input), the server's
#                                     CPU time (utime + stime of its pid:
#                                     /proc/PID/stat, else `ps -o time=`) over
#                                     the next 10 s of quiet, scaled to 10 s:
#                                     CPU microseconds per 10 s
#               srv.cmd.frame.quiet   then 3 round trips as frame.active, each
#                                     after the quiet (a random 0-249 ms more:
#                                     the phase), the 2nd and 3rd after 3 s
#   srv-python  srv.python.sync       examples/fvclient.py (a python 3.8+:
#                                     python3, else python; else a note, no
#                                     row): `sync` -> its reply, 10 x N round
#                                     trips after 20 untimed, no keys,
#                                     KBOOL_IMAGE=off (the start is not timed)
# N (default 20) = round trips per latency row.
set -u
ROOT=${1:?usage: fvservecases.sh ROOT CASE [N]}
CASE=${2:?usage: fvservecases.sh ROOT CASE [N]}
N=${3:-20}
[[ $N == [1-9]* && $N != *[!0-9]* ]] || { echo "fvservecases.sh: N must be a positive count" >&2; exit 2; }
[[ -f $ROOT/kbool.sh && -f $ROOT/bin/fvserve && -f $ROOT/kcl/fv.serve/fv.serve.sh ]] \
    || { echo "fvservecases.sh: no kbool.sh, bin/fvserve or kcl/fv.serve in '$ROOT'" >&2; exit 2; }
case $CASE in srv-start|srv-active|srv-quiet|srv-python) ;; *) echo "fvservecases.sh: unknown case '$CASE'" >&2; exit 2 ;; esac
ROOT=$(cd "$ROOT" && pwd) || exit 2     # (the python client runs in another folder)
unset -v KBOOL_IMAGE KBOOL_IMAGE_CHECK KBOOL_IMAGE_CHAIN KBOOL_IMAGE_LAZY VERBOSE_KKLASS FV_APP_HEADLESS FVSERVE_FORCE __KK_IMG_BGLIMIT
LIMIT=${FVSERVE_BENCH_LIMIT:-150}
# KBOOL_IMAGE_LAZY and __KK_IMG_BGLIMIT (empty: kimgbg's 120 s) of every
# server start: off (v1), `LZ=on BGL=600 CMD` for the lazy image
LZ=off BGL=''
export KBOOL_IMAGE_LAZY=off    # (and every other start of this script: v1)

side=${ROOT//[!A-Za-z0-9]/_}
(( ${#side} <= 60 )) || side=${side: -60}
if [[ -n ${IMGBENCH_TMP-} && -d ${IMGBENCH_TMP-} ]]; then
    W=$IMGBENCH_TMP/fvserve.$side
    mkdir -p "$W" || exit 2
    OWN=''
else
    W=$(mktemp -d "${TMPDIR:-/tmp}/kbfvserve.XXXXXX") || exit 2
    OWN=$W
fi
D=$W/img ERR=$W/srv.$$.err KF=$W/keys.$$ NF=$W/nap.$$
export KBOOL_IMAGE_DIR=$D
T=$'\t'
SPID='' SI='' SO='' KW='' WD='' WDP=''
trap '' PIPE                          # a write to a dead server fails, it does not kill
cleanup() {
    [[ -n $KW ]] && exec {KW}>&-
    [[ -n $SI ]] && exec {SI}>&-
    if [[ -n $SPID ]] && kill -0 "$SPID" 2>/dev/null; then kill -TERM "$SPID" 2>/dev/null; fi
    [[ -n $SPID ]] && wait "$SPID" 2>/dev/null
    [[ -n $SO ]] && exec {SO}<&-
    [[ -n $WD ]] && exec {WD}>&-
    [[ -n $WDP ]] && wait "$WDP" 2>/dev/null
    SPID='' SI='' SO='' KW='' WD='' WDP=''
    rm -f -- "$KF" "$NF" "$ERR"
    [[ -n $OWN ]] && rm -rf -- "$OWN"
}
trap cleanup EXIT
: > "$ERR"
mkfifo "$NF" || { echo "# $CASE: mkfifo failed"; exit 3; }
exec {NAP}<>"$NF"
nap() { read -r -t "$1" -u "$NAP" _; }
# phase MS -- a random pause of 0..MS-1 ms (the server's poll phase)
phase() { local s; printf -v s '0.%03d' $(( RANDOM % $1 )); nap "$s"; }
now() { REPLY=${EPOCHREALTIME//[.,]/}; REPLY=$(( 10#$REPLY )); }
mean() { printf '%s %d.%d\n' "$1" $(( $2 / $3 )) $(( $2 * 10 / $3 % 10 )); }
fail() {
    local s=''
    [[ -s $ERR ]] && { s=$(tail -n 2 "$ERR" 2>/dev/null); s="; stderr: ${s//$'\n'/ | }"; }
    echo "# $CASE: $1$s"
    exit 3
}

# watchdog LIMIT -- a session's guard (a process substitution): its stdin gives
# the server's pid, then its end when the session is over; LIMIT s before that
# end: TERM, 2 s, KILL
watchdog() {
    local pid
    read -r pid || exit 0
    read -r -t "$1" _
    (( $? > 128 )) || exit 0
    kill -TERM "$pid" 2>/dev/null
    read -r -t 2 -u "$NAP" _
    kill -KILL "$pid" 2>/dev/null
}
# start KEYS [ARG…] -- the server as the coprocess SRV: SI its commands, SO its
# events, KW the key FIFO (KEYS 1), the hello not read
start() {
    local keys=$1
    shift
    exec {WD}> >(watchdog "$LIMIT")
    WDP=$!
    if (( keys )); then
        rm -f -- "$KF"
        mkfifo "$KF" || fail "mkfifo failed"
        coproc SRV { exec {WD}>&-; export KBOOL_IMAGE_LAZY=$LZ __KK_IMG_BGLIMIT=$BGL; exec "$BASH" "$ROOT/bin/fvserve" --fv-headless --fv-keys '&5' "$@" 5< <(exec cat "$KF") 2>>"$ERR"; }
    else
        coproc SRV { exec {WD}>&-; export KBOOL_IMAGE_LAZY=$LZ __KK_IMG_BGLIMIT=$BGL; exec "$BASH" "$ROOT/bin/fvserve" --fv-headless "$@" 2>>"$ERR"; }
    fi
    SPID=$SRV_PID
    exec {SI}>&"${SRV[1]}" {SO}<&"${SRV[0]}"
    printf '%s\n' "$SPID" >&"$WD"
    if (( keys )); then exec {KW}<>"$KF"; fi
}
# readto PATTERN -- the event lines up to the first that matches; rc 1 at their end
readto() {
    local l
    while IFS= read -r -u "$SO" l; do [[ $l == $1 ]] && return 0; done
    return 1
}
send() { local IFS=$'\t'; printf '%s\n' "$*" >&"$SI"; }
# stop -- the key input closed, quit, bye, the server reaped (SRC its status),
# the watchdog ended
stop() {
    [[ -n $KW ]] && { exec {KW}>&-; KW=''; }
    send quit 2>/dev/null
    readto 'bye*'
    exec {SI}>&-; SI=''
    wait "$SPID"; SRC=$?
    SPID=''
    exec {SO}<&-; SO=''
    exec {WD}>&-; WD=''
    wait "$WDP" 2>/dev/null; WDP=''
    rm -f -- "$KF"
}
gone() { fail "no '$1' from the server (it ended; the watchdog stops a session after $LIMIT s)"; }
scene() {
    send dialog d '\-' '\-' 50 10 Probe
    send text lbl d 2 2 40 1 start
    send show d
    send sync built
    readto "sync${T}built" || gone 'sync built'
}
# frame I -- one set + sync round trip: US
frame() {
    local t0
    now; t0=$REPLY
    printf 'set\tlbl\tvalue %d\nsync\tc%d\n' "$1" "$1" >&"$SI"
    readto "sync${T}c$1" || gone "sync c$1"
    now; US=$(( REPLY - t0 ))
}
# bgwait [S] -- rc 0 when no background image writer's marker is left (polled
# every 0.1 s, at most S s, default 150); else the writer is stopped (TERM, then
# KILL, to its process group and pid: fvdlgcases.sh's rule) and rc 1
bgwait() {
    local n=$(( ${1:-150} * 10 )) f any t o p g q
    while (( n-- > 0 )); do
        any=0
        for f in "$D"/*.bg; do [[ -e $f ]] && any=1; done
        (( any )) || return 0
        nap 0.1
    done
    for f in "$D"/*.bg; do
        [[ -e $f ]] || continue
        { IFS=' ' read -r t o p g q < "$f"; } 2>/dev/null || continue
        [[ -n $p && $p != *[!0-9]* ]] || continue
        [[ -n $q && $q != *[!0-9]* && $q != 0 ]] && kill -TERM -- "-$q" 2>/dev/null
        kill -TERM "$p" 2>/dev/null
        nap 1
        [[ -n $q && $q != *[!0-9]* && $q != 0 ]] && kill -KILL -- "-$q" 2>/dev/null
        kill -KILL "$p" 2>/dev/null
    done
    return 1
}
# cpu PID -- REPLY = its CPU time (user + system) in µs; rc 1 when unknown
HZ=''
cpu() {
    local l s=0 p
    local -a f=()
    if [[ -r /proc/$1/stat ]]; then
        if [[ -z $HZ ]]; then
            HZ=$(getconf CLK_TCK 2>/dev/null) || HZ=''
            [[ $HZ == [1-9]* && $HZ != *[!0-9]* ]] || { HZ=100; [[ $OSTYPE == cygwin* || $OSTYPE == msys* ]] && HZ=1000; }
        fi
        IFS= read -r l < "/proc/$1/stat" || return 1
        l=${l##*) }
        read -r -a f <<< "$l"
        [[ ${f[11]-} == [0-9]* && ${f[12]-} == [0-9]* ]] || return 1
        REPLY=$(( (f[11] + f[12]) * 1000000 / HZ ))
        return 0
    fi
    l=$(ps -o time= -p "$1" 2>/dev/null) || return 1     # [[DD-]HH:]MM:SS.cc (macOS)
    l=${l//[[:space:]]/}
    [[ $l == *[0-9] ]] || return 1
    [[ $l == *-* ]] && { s=$(( 10#${l%%-*} * 86400 )); l=${l#*-}; }
    while [[ $l == *:* ]]; do p=${l%%:*}; l=${l#*:}; s=$(( (s + 10#$p) * 60 )); done
    p=${l#*.}; [[ $l == *.* ]] || p=0
    p=${p}000000; p=${p:0:6}
    REPLY=$(( (s + 10#${l%%.*}) * 1000000 + 10#$p ))
}

# the image: warmed (a first start writes it in the background), checked
printf '%s\n' 'source "$1/kbool.sh" || exit 2' 'kk.image --path fv.serve' > "$W/probe.sh"
valid() { KBOOL_IMAGE_LAZY=$LZ "$BASH" "$W/probe.sh" "$ROOT" >/dev/null 2>&1; }
# nonce [FORMAT] -> NONCE (the plain line's field 7 after #P) of the fv.serve
# image of FORMAT (v1, the default, or v2: line 1 `# kbool image FORMAT …`)
nonce() {
    local - f l1 l2 IFS=$'\x1f' fm=${1:-v1}
    local -a a=() fs=("$D"/fv.serve-*.img)     # (the glob before set -f)
    set -f
    NONCE=""
    for f in "${fs[@]}"; do [[ -f $f ]] || continue
        { IFS= read -r l1; IFS= read -r l2; } < "$f" || return 1
        [[ $l1 == "# kbool image $fm "* ]] || continue
        a=($l2)
        NONCE=${a[8]-}
    done
}
# swarm TRIES S -> rc 0 when the image (of $LZ) is valid: up to TRIES starts,
# each background writer waited for up to S s
swarm() {
    local i
    for (( i = 0; i < $1; i++ )); do
        valid && return 0
        start 0; readto 'hello*' || gone hello; stop
        if ! bgwait "$2"; then
            [[ $LZ == on ]] || fail "a background image writer still ran after $2 s (stopped)"
            echo "# $CASE: the lazy image's background writer still ran after $2 s (stopped)"
            return 1
        fi
    done
    valid
}
if [[ $CASE != srv-python ]]; then
    swarm 3 150 || echo "# $CASE: no valid fv.serve image after three starts (the plain load)"
fi

case $CASE in
srv-start)
    # the lazy image (v2, its own file in the same folder): its writer gets
    # 600 s (kimgbg's seam) and is waited for up to 620 s, two starts
    okl=0 nl0=""
    if LZ=on BGL=600 swarm 2 620; then
        nonce v2; nl0=$NONCE
        if [[ -n $nl0 ]]; then okl=1
        else echo "# srv.start.hello.lazy: no row: KBOOL_IMAGE_LAZY=on gave no v2 image -- a kbool without lazy images"; fi
    else
        echo "# srv.start.hello.lazy: no valid v2 fv.serve image after two starts"
    fi
    nonce; n0=$NONCE
    S=$(( (N + 3) / 4 )) sum=0 suml=0
    for (( i = 0; i < S; i++ )); do
        now; t0=$REPLY
        start 0
        readto 'hello*' || gone hello
        now; sum=$(( sum + REPLY - t0 ))
        stop
        (( SRC == 0 )) || fail "status $SRC after quit"
        (( okl )) || continue
        now; t0=$REPLY
        LZ=on start 0
        readto 'hello*' || gone hello
        now; suml=$(( suml + REPLY - t0 ))
        stop
        (( SRC == 0 )) || fail "status $SRC after quit (the lazy image)"
    done
    mean srv.start.hello "$sum" "$S"
    (( okl )) && mean srv.start.hello.lazy "$suml" "$S"
    # a writer's marker now means a start missed (the nonce changes only when
    # its writer ends): the note, the writer waited for, then the nonces
    for f in "$D"/*.bg; do
        [[ -e $f ]] || continue
        echo "# srv-start: a background writer ran after the timing (${f##*/}): a start missed"
        break
    done
    bgwait 150 || echo "# srv-start: a background writer still ran 150 s after the timing (stopped)"
    nonce
    [[ -z $n0 || $NONCE == "$n0" ]] || echo "# srv.start.hello: the image was written again during the timing (not every start was a hit)"
    nonce v2
    (( ! okl )) || [[ $NONCE == "$nl0" ]] || echo "# srv.start.hello.lazy: the v2 image was written again during the timing (not every start was a hit)" ;;
srv-active)
    start 1
    readto 'hello*' || gone hello
    scene
    sum=0
    for (( i = 0; i < N; i++ )); do
        phase 90
        frame "$i"; sum=$(( sum + US ))
    done
    mean srv.cmd.frame.active "$sum" "$N"
    sum=0
    for (( i = 0; i < N; i++ )); do
        phase 90
        now; t0=$REPLY
        printf '\033[15~' >&"$KW"
        readto "key${T}*${T}kbF5${T}*" || gone 'key … kbF5'
        now; sum=$(( sum + REPLY - t0 ))
    done
    mean srv.key.event "$sum" "$N"
    B=''
    for (( i = 1; i <= 1000; i++ )); do B+="set${T}lbl${T}batch $i"$'\n'; done
    B+="sync${T}b"$'\n'
    now; t0=$REPLY
    printf '%s' "$B" >&"$SI"
    readto "sync${T}b" || gone 'sync b'
    now; mean srv.batch.1000 $(( REPLY - t0 )) 1000
    B=''
    for (( i = 1; i <= 1000; i++ )); do B+="sync${T}n$i"$'\n'; done
    now; t0=$REPLY
    printf '%s' "$B" >&"$SI"
    readto "sync${T}n1000" || gone 'sync n1000'
    now; mean srv.cmd.nop $(( REPLY - t0 )) 1000
    stop
    (( SRC == 0 )) || fail "status $SRC after quit" ;;
srv-quiet)
    start 1
    readto 'hello*' || gone hello
    scene
    nap 2.5
    cpu "$SPID" || fail "no CPU time of the server's pid (no /proc/PID/stat, no ps -o time=)"
    c0=$REPLY; now; t0=$REPLY
    (( c0 > 0 )) || fail "the server's pid shows no CPU time at all (not the server's process?)"
    nap 10
    cpu "$SPID" || fail "no CPU time of the server's pid"
    c1=$REPLY; now; t1=$REPLY
    mean srv.idle.cpu $(( (c1 - c0) * 10000000 / (t1 - t0) )) 1
    sum=0
    for (( i = 0; i < 3; i++ )); do
        (( i )) && nap 3
        phase 250
        frame "$i"; sum=$(( sum + US ))
    done
    mean srv.cmd.frame.quiet "$sum" 3
    stop
    (( SRC == 0 )) || fail "status $SRC after quit"
    [[ -r /proc/$$/stat ]] && src="/proc/PID/stat, CLK_TCK $HZ" || src='ps -o time='
    echo "# srv.idle.cpu: the server's own CPU time ($src) over 10 s of quiet with the key input open" ;;
srv-python)
    TO=()
    type -P timeout >/dev/null 2>&1 && TO=(timeout -k 5 120)
    printf 'import os, sys\nprint("ok", os.name) if sys.version_info >= (3, 8) else print("old")\n' > "$W/pycheck.py"
    PY='' NT=''
    for p in python3 python; do
        type -P "$p" >/dev/null 2>&1 || continue
        r=$(cd "$W" && "${TO[@]}" "$p" -I pycheck.py 2>/dev/null) || continue
        r=${r%$'\r'}
        if [[ $r == 'ok '* ]]; then PY=$p; [[ $r == 'ok nt' ]] && NT=1; break; fi
    done
    if [[ -z $PY ]]; then echo "# srv.python.sync: not measured (no python 3.8+: python3, python)"; exit 0; fi
    cat > "$W/srvsync.py" <<'EOF'
import sys
import time
EX, BASH, SRV, M = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
sys.path.insert(0, EX)
from fvclient import FvClient  # noqa: E402
with FvClient(['--fv-headless'], bash=BASH, fvserve=SRV, timeout=60) as c:
    for i in range(20):
        c.send('sync', 'w%d' % i)
        c.wait('sync', timeout=30)
    t0 = time.perf_counter()
    for i in range(M):
        c.send('sync', 's%d' % i)
        ev, _ = c.wait('sync', timeout=30)
        if ev != ['sync', 's%d' % i]:
            raise SystemExit('# srv.python.sync: got %r' % (ev,))
    dt = time.perf_counter() - t0
    rc = c.close()
if rc != 0:
    raise SystemExit('# srv.python.sync: status %s after quit' % rc)
print('srv.python.sync %.1f' % (dt * 1e6 / M))
print('# srv.python.sync: python %s on %s' % (sys.version.split()[0], sys.platform))
EOF
    A=("$ROOT/kcl/fv.serve/examples" "$BASH" "$ROOT/bin/fvserve")
    if [[ -n $NT ]]; then for i in "${!A[@]}"; do A[i]=$(cygpath -w "${A[i]}"); done; fi
    out=$(cd "$W" && KBOOL_IMAGE=off "${TO[@]}" "$PY" -I -B srvsync.py "${A[@]}" $(( 10 * N )) 2>>"$ERR" </dev/null) \
        || fail "the python client failed (rc $?): ${out//$'\n'/ | }"
    printf '%s\n' "${out//$'\r'/}" ;;
esac
bgwait 30 || echo "# $CASE: a background image writer ran after the timing"
exit 0
