#!/usr/bin/env bash
# temporary: tjob.guard on bash 5.1: the critic's script, then tjob's tests against mutants of the unit
set -u
apt-get -qq update >/dev/null 2>&1; apt-get -qq install -y procps >/dev/null 2>&1
export KBOOL_IMAGE=off
W=/work; mkdir -p "$W"
cp -a /src "$W/real"
bash --version | head -1
( cd "$W/real" && timeout 120 bash /src/tools/bench/guard51.sh "$W/real" kcl/tjob/tjob.sh </dev/null 2>&1 )
mut() {   # NAME SED
    cp -a /src "$W/$1"
    sed -i "$2" "$W/$1/kcl/tjob/tjob.sh"
    if cmp -s /src/kcl/tjob/tjob.sh "$W/$1/kcl/tjob/tjob.sh"; then echo "SAME $1"; bad=1; fi
}
bad=0
mut nozero 's/tjob\._wd "r 0\${1%%\.\*}"/tjob._wd "r ${1%%.*}"/'
mut pollopen 's/if (( __TJ_NG )); then tjob\.guard "\$__tj_t"; fi/:/'
mut pollclose 's/if (( __TJ_NG )); then tjob\.guard; fi/:/'
mut hears 's/ && (( 16#\$__tj_l & 0x200 ))//'
mut five 's/__tj_n < 5 ? /1 ? /'
mut gap 's/__tj_m=500000$/__tj_m=0/'
mut len 's/ || \${#1} -gt 9 \]\]; then return 2/ ]]; then return 2/'
mut runclose 's/|| :; tjob\.guard; fi$/|| :; fi/'
mut late "s/__tj_p=\${__tj_l#p };/__tj_d=0 __tj_p=\${__tj_l#p };/"
mut close 's/elif \[\[ \$__tj_l == r \]\]; then __tj_d=0; fi/fi/'
one() {
    local t r='' rc
    for t in 003_Calls 004_Malformed 012_Batches; do
        rc=0; ( cd "$W/$1/kcl/tjob/tests" && timeout 400 bash "$t.sh" </dev/null >"$W/$1.$t" 2>&1 ) || rc=$?
        r+=" $t:$rc"
    done
    echo "RESULT $1$r"; grep -ah FAIL "$W/$1".0* | cut -c1-260 | head -3
}
for m in real nozero pollopen pollclose hears five gap len runclose late close; do one "$m" & done
wait
exit "$bad"
