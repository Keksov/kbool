#!/usr/bin/env bash
# throwaway (branch perf-fm): how often does `read -t` on a pipe block for ever?
# W workers at once, each SECS seconds a variant: a reader takes messages the
# writer sends at short random gaps; the pipe closed, a reader alive 6 s later hangs.
SECS=${1:-100} W=${2:-8} D=$(mktemp -d)
export SECS D
cat > "$D/w.sh" <<'EOF'
v=$1 id=$2 end=$(( SECONDS + SECS )) runs=0 hang=0 msgs=0
rd() {
    local l r n=0
    exec 2>/dev/null
    if [[ $v == *ign ]]; then trap '' INT TERM HUP QUIT TSTP WINCH PIPE; fi
    while :; do
        r=0
        case $v in
            byte*) LC_ALL=C IFS= read -r -t 0.3 -d '' l || r=$? ;;
            short*) LC_ALL=C IFS= read -r -t 0.02 -d '' l || r=$? ;;
            block*) LC_ALL=C IFS= read -r -t 0.02 -d '' -n 4096 l || r=$? ;;
            line*) LC_ALL=C IFS= read -r -t 0.3 l || r=$? ;;
            zero*) if ! read -t 0; then continue; fi; LC_ALL=C IFS= read -r -d '' l || r=$? ;;
        esac
        if (( r && r <= 128 )); then exit 0; fi
    done
}
while (( SECONDS < end )); do
    exec {w}> >(rd); p=$!
    for (( i = 0; i < 60; i++ )); do
        for (( k = RANDOM % 400; k > 0; k-- )); do :; done
        if [[ $v == line* ]]; then printf 'n\n' >&$w; else printf 'n\0' >&$w; fi
        msgs=$(( msgs + 1 ))
    done
    exec {w}>&-
    e=$(( SECONDS + 6 )); while kill -0 "$p" 2>/dev/null && (( SECONDS < e )); do sleep 0.02; done
    if kill -0 "$p" 2>/dev/null; then
        s=''; { IFS= read -r s < "/proc/$p/stat"; } 2>/dev/null
        if [[ ${s##*) } != Z* ]]; then hang=$(( hang + 1 )); kill -KILL "$p" 2>/dev/null; fi
    fi
    runs=$(( runs + 1 ))
done
echo "$v $runs $msgs $hang" > "$D/r.$v.$id"
EOF
echo "bash $BASH_VERSION, $W workers, $SECS s a variant"
for v in byte byte-ign short block block-ign line zero; do
    for (( j = 0; j < W; j++ )); do timeout $(( SECS + 60 )) "$BASH" "$D/w.sh" "$v" "$j" </dev/null & done
    wait
    cat "$D"/r."$v".* | awk -v v="$v" -v w="$W" '{ r += $2; m += $3; h += $4; n++ } END { printf "READHANG %-10s readers %d messages %d hung %d (workers done %d of %d)\n", v, r, m, h, n, w }'
done
