# temporary: is it musl's allocator?
apk add -q strace jemalloc mimalloc2 >/dev/null 2>&1
J=$(ls /usr/lib/libjemalloc.so* 2>/dev/null | head -1) M=$(ls /usr/lib/libmimalloc*.so* 2>/dev/null | head -1)
echo "jemalloc [$J] mimalloc [$M]"
for r in 1 2 3; do for a in none "$J" "$M"; do for s in pre cur; do
    if [[ $a == none ]]; then x=(env); else x=(env "LD_PRELOAD=$a"); fi
    echo "r$r $s ${a##*/}: $("${x[@]}" bash /src/tools/bench/kfmcases.sh "/bench/$s" fm-keys 10 2>&1 | grep -E '^fm|rror|kfmc' | tr '\n' ';')"
done; done; done
for s in pre cur; do echo "== strace $s"; strace -f -c -S calls -o /tmp/st bash /src/tools/bench/kfmcases.sh "/bench/$s" fm-keys 10 2>&1 | head -3; head -14 /tmp/st; done
