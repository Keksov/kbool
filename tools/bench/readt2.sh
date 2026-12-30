# temporary: `read -t 0.05` of a silent FIFO while a child ends at about that moment, between the two calls of
# tjob.guard, with a job's watchdog. A read over 1 s has lost its timeout; one that is never ended: the worker's `timeout`
echo "bash $BASH_VERSION"
cat > /tmp/w.sh <<'W'
export KBOOL_IMAGE=off
source /src/kbool.sh; source /src/kcl/tjob/tjob.sh || exit
d=$(mktemp -d); mkfifo "$d/k"; exec {f}<>"$d/k"
tjob.new; tjob._wdon
S=0; trap 'S=$((S+1))' USR1
n=0 lost=0 max=0 false=0 end=$(( SECONDS + 240 ))
while (( SECONDS < end )); do
    n=$((n+1)) s0=$S
    printf -v t '0.0%03d' $(( 440 + RANDOM % 70 )); exec {c}< <(exec sleep "$t")
    b=${EPOCHREALTIME/./}
    tjob.guard 0.05
    read -r -n1 -t 0.05 -u "$f" x
    tjob.guard
    e=$(( ${EPOCHREALTIME/./} - b ))
    exec {c}<&-
    if (( e > max )); then max=$e; fi
    if (( e > 1000000 )); then lost=$((lost+1)); elif (( S > s0 )); then false=$((false+1)); fi
done
echo "RESULT NG $__TJ_NG reads $n, over 1 s and ended by the guard: $lost, the longest $((max/1000)) ms, signals to a read in time: $false"
trap '__TJ_WK=1' USR1; tjob.end
W
for k in 1 2 3 4 5 6; do { timeout 330 bash /tmp/w.sh </dev/null || echo "RESULT worker $k: rc $? (a read never ended)"; } & done; wait
