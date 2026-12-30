# temporary: `read -t 0.05` of a silent FIFO while a child ends at about that moment. A watcher sees a
# read that is still there 2 s later; it sends a trapped USR1 and notes whether that ended it
echo "bash $BASH_VERSION"
one() { # MODE: child (a child ends near the timeout) | none (no child ends)
    local d f n=0 stuck=0 woke=0 end=$(( SECONDS + 240 )) me=$BASHPID i t
    d=$(mktemp -d); mkfifo "$d/k"; exec {f}<>"$d/k"; : > "$d/tick"
    trap 'W=1' USR1
    ( trap - USR1; last=''; same=0
      while kill -0 "$me" 2>/dev/null; do sleep 0.5; now=$(cat "$d/tick"); [[ $now == end ]] && exit
        if [[ $now == "$last" ]]; then same=$((same+1)); else same=0; fi; last=$now
        if (( same >= 4 )); then echo "$now" >> "$d/stuck"; kill -USR1 "$me"; same=0; fi
      done ) &
    while (( SECONDS < end )); do
        n=$((n+1)); W=0
        if (( n % 10 == 1 )); then echo "$n" > "$d/tick.n"; mv "$d/tick.n" "$d/tick"; fi
        if [[ $1 == child ]]; then printf -v t '0.0%03d' $(( 440 + RANDOM % 70 )); exec {c}< <(exec sleep "$t"); fi
        read -r -n1 -t 0.05 -u "$f" x
        if (( W )); then woke=$((woke+1)); echo "$n" > "$d/tick.n"; mv "$d/tick.n" "$d/tick"; fi
        if [[ $1 == child ]]; then exec {c}<&-; fi
    done
    echo end > "$d/tick"
    [[ -f $d/stuck ]] && stuck=$(sort -u "$d/stuck" | wc -l)
    echo "$1: reads $n, stuck over 2 s: $stuck, ended by USR1: $woke"
}
for k in 1 2 3 4 5 6; do one child & done; one none & one none & wait
