# temporary: one copy of 1000 files after another, 4 at a time, for 45 minutes; one that takes over 60 s stood still
run() {
    local n=0 h=0 b=0 rc end=$(( SECONDS + 2700 ))
    while (( SECONDS < end )); do
        timeout -k 5 60 bash /src/tools/bench/kfmcases.sh /bench/s fm-copy-1k 10 > "/tmp/o.$1" 2>&1; rc=$?
        n=$(( n + 1 ))
        if (( rc == 124 || rc == 137 || rc == 143 )); then h=$(( h + 1 )); elif (( rc )); then b=$(( b + 1 )); cut -c1-300 "/tmp/o.$1" | head -5; fi
    done
    echo "RESULT $2: copies $n, stood still $h, failed otherwise $b"
}
for k in 1 2 3 4; do run "$k" "$1" & done; wait
