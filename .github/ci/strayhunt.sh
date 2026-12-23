#!/usr/bin/env bash
# throwaway (branch perf-fm): the fv.fm suite LOOPS times; a sampler dumps each
# test-file bash that is an orphan (ppid 1) for 20 s and more: which file it is
# of, its state, its fds and who else has them, its cpu time twice.
LOOPS=${1:-3}
# the watchdog traces itself (this checkout only)
export KDOG=/tmp/kdog; mkdir -p "$KDOG"
f=kcl/fv.fm/fv.fm.sh
awk '{ print } /^fv.fm._jdog\(\) \{$/ { d = 1 } d && /^    fv.video._fdclose$/ { print "    exec 9>>\"$KDOG/$BASHPID\"; BASH_XTRACEFD=9 PS4=\x27+$EPOCHREALTIME ${FUNCNAME[0]}:$LINENO \x27; set -x"; d = 0 }' "$f" > /tmp/unit.sh && cat /tmp/unit.sh > "$f"
git -C kcl diff | grep '^[+]'
OUT=$(mktemp -d)
rd() { timeout 5 cat "$1" 2>&1 | tr '\0' '\n'; }
dump() {
    local p=$1 q l k
    local -A fd=()
    echo "=== STRAY $p at $(date +%T) loop $(cat "$OUT/loop")"
    rd "/proc/$p/environ" | grep -E '^(KT_CLEAN_FILE|TMP|TESTS_|__KFM)' 
    echo "-- the last of its trace:"; tail -n 60 "$KDOG/$p" 2>&1 | cut -c1-300
    echo "-- stat: $(rd /proc/$p/stat)"; rd "/proc/$p/status" | grep -E 'State|Sig|Shd'
    echo "-- cwd $(readlink /proc/$p/cwd) exe $(readlink /proc/$p/exe) winpid $(rd /proc/$p/winpid)"
    for q in /proc/"$p"/fd/*; do l=$(timeout 5 readlink "$q"); echo "   fd ${q##*/} -> $l"; if [[ $l == pipe:* ]]; then fd["$l"]=1; fi; done
    echo "-- holders of its pipes:"
    for q in /proc/[0-9]*/fd/*; do
        l=$(readlink "$q" 2>/dev/null); if [[ -n $l && -n ${fd["$l"]-} ]]; then k=${q#/proc/}; echo "   $q -> $l: $(rd /proc/${k%%/*}/cmdline | tr '\n' ' ' | cut -c1-80)"; fi
    done
    sleep 5; echo "-- stat 5 s later: $(rd /proc/$p/stat)"
    echo "-- windows threads (state, wait reason):"
    powershell.exe -NoProfile -Command "\$x=Get-Process -Id $(cat /proc/$p/winpid) -ErrorAction SilentlyContinue; if (\$x) { 'cpu ' + \$x.CPU; \$x.Threads | ForEach-Object { '' + \$_.Id + ' ' + \$_.ThreadState + ' ' + \$_.WaitReason + ' ' + \$_.TotalProcessorTime } }" </dev/null 2>&1 | tr -d '\r'
    echo "-- ps:"; ps -ef | head -80
    echo "=== END $p"
}
watch() {
    local p c i
    local -A n=() d=()
    while [[ -e $OUT/run ]]; do
        for p in /proc/[0-9]*; do
            p=${p#/proc/}; i=''
            { IFS= read -r i < "/proc/$p/ppid"; } 2>/dev/null
            if [[ $i != 1 ]]; then unset "n[$p]"; continue; fi
            c=''; { IFS= read -r -d '' c < "/proc/$p/cmdline"; IFS= read -r -d '' i < <(tr '\0' ' ' < "/proc/$p/cmdline"; printf '\0'); } 2>/dev/null
            if [[ $i != *'unset KBOOL_CONFIG KBOOL_HOME'* ]]; then continue; fi
            n[$p]=$(( ${n[$p]:-0} + 1 ))
            if (( n[$p] >= 5 )) && [[ -z ${d[$p]-} ]]; then d[$p]=1; dump "$p"; fi
        done
        sleep 5
    done
}
: > "$OUT/run"; echo 0 > "$OUT/loop"
watch </dev/null > "$OUT/dump" 2>&1 &
w=$!
for (( k = 1; k <= LOOPS; k++ )); do
    echo "$k" > "$OUT/loop"
    timeout 1100 "$BASH" ktests/ktests.sh kcl/fv.fm/tests fvfm </dev/null 2>&1 | grep -E 'WARN|FAIL|Total|Passed|Failed' | cut -c1-300
    # (the runner stops what is left at its end: the sampler has had the time before that)
    sleep 2
done
rm -f "$OUT/run"
for (( k = 0; k < 90; k++ )); do kill -0 "$w" 2>/dev/null || break; sleep 1; done
kill "$w" 2>/dev/null
cat "$OUT/dump"
echo "HUNT END: $(grep -c '^=== STRAY' "$OUT/dump") stray(s) in $LOOPS loop(s)"
