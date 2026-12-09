#!/usr/bin/env bash
# tools/bench/tpipecases.sh ROOT CASE [N] -- one tpipe bench case (ROOT's
# kcl/tpipe), run in this (fresh) process by tools/bench/bench.sh. ROOT is a
# kbool tree; its kbool.sh and kcl/tpipe/tpipe.sh are sourced. Prints one line
# per measurement, `LABEL MICROSECONDS` (one decimal: the mean time of ONE
# RECORD), and `# TEXT` notes (the locale, the bash version, whether this
# tpipe reads under the `LC_ALL=C` prefix there).
#
# Why: kcl tpipe reads its sink records under an `LC_ALL=C` prefix on bash
# 5.1 / 5.2 in a UTF-8 locale (a lone UTF-8 lead byte before the delimiter
# merged two records; kcl read audit R2) and on 5.3 never. The rows show what
# the prefix costs per record, old kcl against new, on every bench row.
#
# One producer for every row: a function whose one builtin `printf` writes N
# short ASCII lines (`r0` .. `rN-1`, deterministic, built in memory before the
# timing). Each sink / loop reads them through the same kind of pipe (a
# process substitution), so the rows differ by the reader only.
#
# CASE:
#   tp-each     tp.each      TPipe.each with a no-op plain function callback
#   tp-count    tp.count     TPipe.count
#   tp-tolist   tp.toList    TPipe.toList into a minimal kklass class whose Add
#                            is a no-op (one kklass instance call per record:
#                            the dispatch dwarfs the loop, so this row shows the
#                            prefix only as a small share of a big number)
#   tp-bare     tp.bare      the reference: a bare `while IFS= read -r` loop,
#                            in the run's locale, no prefix
#               tp.bare.C    the same loop under an `LC_ALL=C` prefix on every
#                            read: the prefix's own price without tpipe
#               tp.producer  the producer alone, into /dev/null (not a reader's
#                            cost: it overlaps the readers in another process,
#                            so it is reported, not subtracted)
# Every sink row is the time of one call over N records divided by N, after one
# untimed warm-up call over 3 records (the dispatcher, tpipe._rdc's cached
# locale test). The record count the sink answers is checked (rc 3 if wrong).
# N (default 20000) = records per measurement.
# The run's locale is C.UTF-8, else the first UTF-8 locale found (as
# .github/ci/readprobe.sh): the prefix is only taken in a UTF-8 locale. None
# found: a note, and the run stays in the caller's locale (no prefix there).
set -u
ROOT=${1:?usage: tpipecases.sh ROOT CASE [N]}
CASE=${2:?usage: tpipecases.sh ROOT CASE [N]}
N=${3:-20000}
UNIT=$ROOT/kcl/tpipe/tpipe.sh

[[ -f $UNIT ]] || { echo "tpipecases.sh: no $UNIT" >&2; exit 2; }
case $CASE in
    tp-each|tp-count|tp-tolist|tp-bare) ;;
    *) echo "tpipecases.sh: unknown case '$CASE'" >&2; exit 2 ;;
esac
(( N > 0 )) 2>/dev/null || { echo "tpipecases.sh: N must be a positive number, got '$N'" >&2; exit 2; }

# the locale: before anything is sourced (tpipe's settings hook then sees it)
U=''
for l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
    r=$(LC_ALL=$l "$BASH" -c 'printf %s "${#1}"' _ $'\303\251' 2>/dev/null)
    if [[ $r == 1 ]]; then U=$l; break; fi
done
if [[ -n $U ]]; then
    export LC_ALL=$U
    echo "# bash $BASH_VERSION, LC_ALL=$U"
else
    echo "# bash $BASH_VERSION, no UTF-8 locale found: the caller's locale (no prefix path)"
fi

source "$ROOT/kbool.sh" || exit 2
source "$UNIT" || exit 2
declare -F TPipe.each >/dev/null || { echo "tpipecases.sh: no TPipe in $UNIT" >&2; exit 2; }

# is this tpipe's prefix path taken here?
if declare -F tpipe._rdc >/dev/null; then
    if (( ${__TPIPE_RDC:-0} )) && tpipe._rdc; then
        echo "# this tpipe reads its records under an LC_ALL=C prefix here (bash < 5.3, UTF-8 locale)"
    else
        echo "# this tpipe has the prefix path, not taken here (bash 5.3, or no UTF-8 locale)"
    fi
else
    echo "# this tpipe has no prefix path (before kcl read audit R2): plain reads"
fi

now() { REPLY=${EPOCHREALTIME//[.,]/}; REPLY=$(( 10#$REPLY )); }
# mean LABEL TOTAL-US COUNT -> a row, microseconds per record, one decimal
mean() { printf '%s %d.%d\n' "$1" $(( $2 / $3 )) $(( $2 * 10 / $3 % 10 )); }
fail() { echo "# $CASE: $1"; exit 3; }

# the producer: one builtin printf, N records
declare -a RECS=()
for (( i = 0; i < N; i++ )); do RECS[i]="r$i"; done
tp_producer() { printf '%s\n' "${RECS[@]}"; }
tp_small() { printf '%s\n' a b c; }
tp_noop() { return 0; }

# the minimal class for TPipe.toList: an Add that does nothing
class TTpSink
    public
        constructor Create
        proc        Add
end
TTpSink.Create() { return 0; }
TTpSink.Add() { return 0; }
build TTpSink

t0=0 t1=0 line=''
case $CASE in
    tp-each)
        TPipe.each tp_noop -- tp_small || fail "warm-up: TPipe.each rc $?"
        now; t0=$REPLY
        TPipe.each tp_noop -- tp_producer
        rc=$? n=$RESULT
        now; t1=$REPLY
        (( rc == 0 && n == N )) || fail "TPipe.each: rc $rc, $n records of $N"
        mean tp.each $(( t1 - t0 )) "$N"
        ;;
    tp-count)
        TPipe.count -- tp_small || fail "warm-up: TPipe.count rc $?"
        now; t0=$REPLY
        TPipe.count -- tp_producer
        rc=$? n=$RESULT
        now; t1=$REPLY
        (( rc == 0 && n == N )) || fail "TPipe.count: rc $rc, $n records of $N"
        mean tp.count $(( t1 - t0 )) "$N"
        ;;
    tp-tolist)
        TTpSink.new SK
        TPipe.toList SK -- tp_small || fail "warm-up: TPipe.toList rc $?"
        now; t0=$REPLY
        TPipe.toList SK -- tp_producer
        rc=$? n=$RESULT
        now; t1=$REPLY
        SK.delete
        (( rc == 0 && n == N )) || fail "TPipe.toList: rc $rc, $n records of $N"
        mean tp.toList $(( t1 - t0 )) "$N"
        ;;
    tp-bare)
        # the producer alone
        now; t0=$REPLY
        tp_producer > /dev/null
        now; t1=$REPLY
        mean tp.producer $(( t1 - t0 )) "$N"
        # the bare loop, the run's locale
        n=0
        now; t0=$REPLY
        while IFS= read -r line; do n=$(( n + 1 )); done < <(tp_producer)
        now; t1=$REPLY
        (( n == N )) || fail "bare loop: $n records of $N"
        mean tp.bare $(( t1 - t0 )) "$N"
        # the bare loop with the C-locale prefix on every read
        n=0
        now; t0=$REPLY
        while LC_ALL=C IFS= read -r line; do n=$(( n + 1 )); done < <(tp_producer)
        now; t1=$REPLY
        (( n == N )) || fail "bare loop, LC_ALL=C: $n records of $N"
        mean tp.bare.C $(( t1 - t0 )) "$N"
        ;;
esac
exit 0
