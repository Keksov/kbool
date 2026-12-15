#!/usr/bin/env bash
# .github/ci/fmprobe.sh -- kfm stage 0 (kcl/docs/dev/fm/PLAN.md §11, STAGE0.md):
# facts the plan could not settle on the laptop, as `fm probe:` lines for the
# CI log. A diagnostic like readprobe.sh: never fails (exit 0), bounded (the
# work runs in a child under `timeout -k 10 170`), fixtures only in a mktemp
# dir under RUNNER_TEMP / TMPDIR, removed at the end. Sections:
#   0-1  listing: tdirectory.getEntriesInfo today vs the stage-1 shape (cd +
#        relative names in one stat, one inlined loop), equal arrays, odd names
#   0-2  sort: sparse-array index sort vs `sort -z` (random keys); glob order
#        under `local LC_ALL=C GLOBSORT=` with LC_ALL / GLOBSORT exported
#   0-3  tools: cp flavour, -v, line timing, stdbuf, sort -z, find -print0 /
#        -printf, mv -n, rm --one-file-system / -x, `cp -R s/`, mv over 0444,
#        case folding, device numbers; Windows runtimes: link modes, sibling
#        links inside one `cp -R -P` tree and a second link pass (Q16-b)
#   0-4  shell-out on a pty (script(1)): fv.video init, Ctrl+S / Ctrl+O keys,
#        `trap : INT` around a child (foreground and `&` + wait), stty modes
#   0-6  the `stty -a` fields that differ from before initVideo: raw, during
#        each child (after doneVideo), at the end (uses 0-4's files)
# Local knobs: FMPROBE_TMP (fixture base), FMPROBE_ONLY ("01 02 03 04 06"),
# FMPROBE_SIZES, FMPROBE_SORT (entry counts), FMPROBE_BIGMB (cp -v source),
# FMPROBE_NOTIMEOUT=1 (the watchdog instead of timeout).
if (( BASH_VERSINFO[0] < 5 )); then echo "fm probe: bash $BASH_VERSION: older than 5, skipped"; exit 0; fi

# tmo SECS CMD... -- CMD bounded (timeout -k 10, else a bash watchdog); rc 124 = cut
tmo() {
    local s=$1 p w rc
    shift
    if [[ -n $FMP_TMO ]]; then "$FMP_TMO" -k 10 "$s" "$@"; return; fi
    # (a `&` child of a non-interactive bash ignores SIGINT and reads /dev/null: both undone)
    ( trap - INT QUIT; exec "$@" ) <&0 & p=$!
    ( sleep "$s" & q=$!; trap 'kill $q 2>/dev/null; exit 0' TERM; wait $q; kill -TERM "$p" 2>/dev/null; sleep 5; kill -KILL "$p" 2>/dev/null ) & w=$!
    wait "$p"; rc=$?
    kill "$w" 2>/dev/null; wait "$w" 2>/dev/null
    return "$rc"
}

if [[ ${FMP_INNER-} != 1 ]]; then
    FMP_TMO=''
    for t in ${FMPROBE_NOTIMEOUT:+none} timeout gtimeout; do
        [[ $t == none ]] && break
        if command -v "$t" >/dev/null 2>&1 && "$t" -k 5 5 true 2>/dev/null; then FMP_TMO=$t; break; fi
    done
    base=${FMPROBE_TMP:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}}
    if [[ $base == [A-Za-z]:[/\\]* ]] && command -v cygpath >/dev/null 2>&1; then base=$(cygpath -u "$base"); fi
    T=$(mktemp -d "$base/fmprobe.XXXXXX" 2>/dev/null) || { echo "fm probe: no temp dir under $base"; exit 0; }
    export FMP_INNER=1 FMP_T=$T FMP_TMO
    tmo 170 "$BASH" "${BASH_SOURCE[0]}" < /dev/null; rc=$?
    (( rc == 0 )) || echo "fm probe: the probe ended rc=$rc (124 / 137 / 143: cut at 170 s)"
    chmod -R u+w -- "$T" 2>/dev/null; rm -rf -- "$T" 2>/dev/null
    [[ -e $T ]] && echo "fm probe: cleanup left $T"
    exit 0
fi

# ---- inner ------------------------------------------------------------------------
T=$FMP_T
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
trap 'kill $(jobs -p) 2>/dev/null' EXIT
trap 'exit 143' TERM INT HUP
WIN=''; v=''
{ read -r v < /proc/version; } 2>/dev/null
case $v in CYGWIN_NT*) WIN=cygwin ;; MSYS_NT*|MINGW*) WIN=msys ;; esac
OS=$(uname -s 2>/dev/null)
if stat -c %Y -- / >/dev/null 2>&1; then SF=-c SM='%s %Y %f' SB=16 SD='%d'; else SF=-f SM='%z %m %p' SB=8 SD='%d'; fi
cpo=$(cp --version 2>&1)
case $cpo in *GNU*) CPF=gnu ;; *BusyBox*) CPF=busybox ;; *) CPF=bsd ;; esac
SCRIPTK=''
if command -v script >/dev/null 2>&1; then
    if tmo 10 script -q -c true /dev/null < /dev/null > /dev/null 2>&1; then SCRIPTK=lin
    elif tmo 10 script -q /dev/null true < /dev/null > /dev/null 2>&1; then SCRIPTK=bsd; fi
fi
echo "fm probe: bash $BASH_VERSION os=$OS${WIN:+/$WIN} uid=$(id -u 2>/dev/null) stat=$SF cp=$CPF($(command -v cp)) script=${SCRIPTK:-none} timeout=${FMP_TMO:-watchdog} T=$T"
want() { [[ -z ${FMPROBE_ONLY-} || " $FMPROBE_ONLY " == *" $1 "* ]]; }
now() { local t=$EPOCHREALTIME; NOW=$(( 10#${t/[.,]/} )); }
sec() { printf -v REPLY '%d.%03ds' $(( $1 / 1000000 )) $(( $1 / 1000 % 1000 )); }
# section NAME FUNC -- FUNC in a subshell; its first stderr lines shown
section() {
    ( "$2" ) 2> "$T/$1.err"
    if [[ -s $T/$1.err ]]; then
        local l n=0
        while IFS= read -r l && (( n++ < 2 )); do echo "fm probe: $1 stderr: ${l:0:160}"; done < "$T/$1.err"
    fi
}

# ---- 0-1 listing --------------------------------------------------------------------
ODD=('a b.txt' '-lead.txt' $'nl\nx.txt' $'tab\tx.txt' $'\303\251t\303\251.txt' $'\346\227\245\346\234\254.txt')
mkfix() { # DIR N -- N entries (every 10th a directory), some sizes, the odd names
    local d=$1 n=$2 i o
    local -a fl=() dl=()
    mkdir -p -- "$d" || return 1
    for (( i = 0; i < n; i++ )); do
        if (( i % 10 == 0 )); then dl+=("$d/dir_$i"); else fl+=("$d/file_$i.txt"); fi
        if (( ${#fl[@]} >= 400 )); then touch -- "${fl[@]}"; fl=(); fi
        if (( ${#dl[@]} >= 400 )); then mkdir -- "${dl[@]}"; dl=(); fi
    done
    (( ${#fl[@]} )) && touch -- "${fl[@]}"
    (( ${#dl[@]} )) && mkdir -- "${dl[@]}"
    for (( i = 1; i < n; i += 97 )); do [[ -f $d/file_$i.txt ]] && printf '%*s' $(( i % 5000 )) '' > "$d/file_$i.txt"; done
    for o in "${ODD[@]}"; do : > "$d/$o"; done
}
# fast DIR SLICE -- the stage-1 shape -> F_name F_kind F_size F_mtime F_mode; rc 1 = short
fast() {
    local d=$1 sl=$2 pfx=$1/ n o j k c m kd out
    local -a nm=() tok=()
    F_name=() F_kind=() F_size=() F_mtime=() F_mode=()
    [[ $d == / ]] && pfx=/
    shopt -s nullglob dotglob
    nm=("$pfx"*)
    nm=("${nm[@]#"$pfx"}")
    n=${#nm[@]}
    (( sl > 0 )) || sl=$n
    for (( o = 0; o < n; o += sl )); do
        out=$(cd -- "$d" && exec stat "$SF" "$SM" -- "${nm[@]:o:sl}" 2>/dev/null)
        # shellcheck disable=SC2206 # numbers only; never a here-string here (the 64 KiB hang)
        tok=($out)
        c=$(( n - o < sl ? n - o : sl ))
        (( ${#tok[@]} == 3 * c )) || return 1
        for (( j = 0, k = 0; j < c; j++, k += 3 )); do
            m=$(( ${SB}#${tok[k+2]} ))
            case $(( m & 0170000 )) in 16384) kd=d ;; 32768) kd=f ;; 40960) kd=l ;; *) kd=o ;; esac
            F_kind+=("$kd") F_size+=("${tok[k]}") F_mtime+=("${tok[k+1]}")
            printf -v kd '%o' $(( m & 07777 ))
            F_mode+=("$kd")
        done
    done
    F_name=("${nm[@]}")
}
eqa() { local -n __a=$1 __b=$2; local IFS=$'\037'; (( ${#__a[@]} == ${#__b[@]} )) && [[ "${__a[*]}" == "${__b[*]}" ]]; }
p01() {
    source "$ROOT/kbool.sh" && kk.uses tdirectory || { echo "fm probe: 0-1 cannot load tdirectory"; return; }
    local n d t0 tt f1 f2 eq bad s o odd t10k=-1 sizes=${FMPROBE_SIZES:-1000 10000}
    local -A seen=()
    local -a G_name G_kind G_size G_mtime G_mode
    [[ -z ${FMPROBE_SIZES-} && $OS == Linux ]] && sizes+=" 100000"
    for n in $sizes; do
        if (( n >= 100000 && ( t10k < 0 || t10k > 3000000 ) )); then echo "fm probe: 0-1 n=$n skipped (10k today not under 3 s)"; continue; fi
        d=$T/l$n
        mkfix "$d" "$n" 2>/dev/null || { echo "fm probe: 0-1 n=$n fixture failed"; continue; }
        now; t0=$NOW; tdirectory.getEntriesInfo "$d" A > /dev/null; now; tt=$(( NOW - t0 ))
        now; t0=$NOW; if fast "$d" 0; then now; f1=$(( NOW - t0 )); else f1=-1; fi
        bad=''
        for s in name kind size mtime mode; do eqa "A_$s" "F_$s" || bad+=",$s"; done
        G_name=("${F_name[@]}") G_kind=("${F_kind[@]}") G_size=("${F_size[@]}") G_mtime=("${F_mtime[@]}") G_mode=("${F_mode[@]}")
        now; t0=$NOW; if fast "$d" 2000; then now; f2=$(( NOW - t0 )); else f2=-1; fi
        for s in name kind size mtime mode; do eqa "G_$s" "F_$s" || bad+=",2k-$s"; done
        seen=(); for s in "${F_name[@]}"; do seen[x$s]=1; done
        odd=0; for o in "${ODD[@]}"; do [[ -n ${seen[x$o]-} ]] && (( odd++ )); done
        eq=yes; [[ -z $bad ]] || eq="NO(${bad#,})"
        sec "$tt"; s="today=$REPLY"
        if (( f1 >= 0 )); then sec "$f1"; s+=" fast1=$REPLY"; else s+=" fast1=SHORT"; fi
        if (( f2 >= 0 )); then sec "$f2"; s+=" fast2k=$REPLY"; else s+=" fast2k=SHORT"; fi
        echo "fm probe: 0-1 n=${#A_name[@]} $s eq=$eq odd=$odd/${#ODD[@]}"
        rm -rf -- "$d"
        (( n == 10000 )) && t10k=$tt
    done
}

# ---- 0-2 sort and glob order ----------------------------------------------------------
p02() {
    local n m i t0 ts tz eq s sizes=${FMPROBE_SORT:-10000 30000 100000} last=0 hh
    local -a keys sp o1 pr rec o2
    # (the Windows runtimes: 50k and 70k instead of 100k, for their threshold)
    [[ -n $WIN && -z ${FMPROBE_SORT-} ]] && sizes='10000 30000 50000 70000'
    for n in $sizes; do
        if (( n >= 100000 && ( ${#WIN} || last > 2000000 ) )); then echo "fm probe: 0-2 sort n=$n skipped (${WIN:-30k sparse > 2 s})"; continue; fi
        if (( n >= 50000 && last > 8000000 )); then echo "fm probe: 0-2 sort n=$n skipped (the last sparse > 8 s)"; continue; fi
        RANDOM=42; keys=()
        for (( i = 0; i < n; i++ )); do keys[i]=$(( (RANDOM * 32768 + RANDOM) * 8 )); done
        for (( m = 1; m <= n; m *= 10 )); do :; done
        now; t0=$NOW
        sp=(); for (( i = 0; i < n; i++ )); do sp[keys[i] * m + i]=$i; done
        o1=("${sp[@]}")
        now; ts=$(( NOW - t0 )); last=$ts
        now; t0=$NOW
        pr=(); for (( i = 0; i < n; i++ )); do pr+=($(( keys[i] * m + i )) "$i"); done
        mapfile -d '' -t rec < <(printf '%020d\t%d\0' "${pr[@]}" | LC_ALL=C sort -z)
        o2=("${rec[@]#*$'\t'}")
        now; tz=$(( NOW - t0 ))
        eq=NO; [[ "${o1[*]}" == "${o2[*]}" ]] && eq=yes
        sec "$ts"; s="sparse=$REPLY"; sec "$tz"
        echo "fm probe: 0-2 sort n=$n $s sortz=$REPLY eq=$eq"
        unset sp o1 pr rec o2
    done
    # glob order: a fixed name set; mtimes in another order (GLOBSORT=-mtime must show it)
    local g=$T/g U='' l
    mkdir -p -- "$g"; i=0
    for s in ab $'\303\251.txt' Zed a.txt _x Makefile b.txt a-b README.md; do
        printf -v hh '%02d' $(( 10 + i++ ))
        : > "$g/$s"; touch -t "20200101${hh}00" -- "$g/$s"
    done
    for l in en_US.UTF-8 en_US.utf8 C.UTF-8 C.utf8; do
        [[ $(LC_ALL=$l "$BASH" -c 'printf %s "${#1}"' _ $'\303\251' 2>&1) == 1 ]] && { U=$l; break; }
    done
    local exp="Makefile README.md Zed _x a-b a.txt ab b.txt "$'\303\251'".txt"
    local prog='lsg() { local f o=(); for f in *; do o+=("$f"); done; local IFS=" "; printf "%s\n" "${o[*]}"; }
pin() { local LC_ALL=C GLOBSORT=; lsg; }
loc() { local GLOBSORT=; lsg; }
cd -- "$1" && pin && loc && lsg'
    local -a out=()
    mapfile -t out < <(env LC_ALL="${U:-C}" GLOBSORT=-mtime "$BASH" -c "$prog" _ "$g" 2>&1)
    if [[ ${out[0]-} == "$exp" ]]; then s=ok; else s="BAD(${out[0]-})"; fi
    echo "fm probe: 0-2 glob env LC_ALL=${U:-none} GLOBSORT=-mtime: pinned=$s"
    echo "fm probe: 0-2 glob $U order (Q6): ${out[1]-}"
    echo "fm probe: 0-2 glob unpinned (exported GLOBSORT, bash ${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}): ${out[2]-}"
}

# ---- 0-3 tools ----------------------------------------------------------------------
kind() { if [[ -L $1 ]]; then REPLY='link'; elif [[ -d $1 ]]; then REPLY='dir'; elif [[ -e $1 ]]; then REPLY='file'; else REPLY='none'; fi; }
# cpline WRAP... -- cp -R -P -p -v of the big file, the line's arrival -> REPLY
cpline() {
    local t0 tl=-1 te line
    rm -rf -- "$W/dst2"; mkdir -p -- "$W/dst2"
    now; t0=$NOW
    while IFS= read -r line; do
        [[ $line == *a_big* ]] && (( tl < 0 )) && { now; tl=$(( NOW - t0 )); }
    done < <(tmo 60 "$@" cp -R -P -p -v -- "$W/src2/a_big" "$W/dst2/" 2>&1 < /dev/null)
    now; te=$(( NOW - t0 ))
    REPLY="line@$(( tl / 1000 ))ms end@$(( te / 1000 ))ms"
    if (( tl < 0 )); then REPLY+=" (no line)"
    elif (( te < 50000 )); then REPLY+=" too-fast"
    elif (( tl < te / 2 )); then REPLY+=" before-data"
    else REPLY+=" at-end"; fi
}
p03() {
    W=$T/w; mkdir -p -- "$W"; cd -- "$W" || return
    local s rc out wrap=() why=none i mb=${FMPROBE_BIGMB:-256} a b
    # presence
    if [[ $(stdbuf -oL printf ok 2>/dev/null) == ok ]]; then a=yes; elif command -v stdbuf >/dev/null; then a=broken; else a=no; fi
    s="stdbuf=$a"
    out=$(printf 'b\0a\0' | sort -z 2>/dev/null | tr '\0' ' '); [[ $out == 'a b ' ]] && s+=" sort-z=yes" || s+=" sort-z=no"
    mkdir -p d0/x; out=$(find d0 -print0 2>/dev/null | tr -cd '\0' | wc -c); (( out == 2 )) && s+=" find-print0=yes" || s+=" find-print0=no"
    out=$(find d0 -maxdepth 0 -printf '%y' 2>/dev/null); [[ $out == d ]] && s+=" find-printf=yes" || s+=" find-printf=no"
    echo A > mA; echo B > mB; mv -n mA mB 2>/dev/null; rc=$?
    s+=" mv-n=rc$rc,$( [[ $(cat mB) == B ]] && echo kept || echo CLOBBERED),src-$( [[ -e mA ]] && echo stays || echo gone)"
    mkdir -p r1/y r2/y
    if rm -rf --one-file-system r1 2>/dev/null && [[ ! -e r1 ]]; then s+=" rm=--one-file-system"
    elif rm -rf -x r2 2>/dev/null && [[ ! -e r2 ]]; then s+=" rm=-x"; else s+=" rm=none"; fi
    echo "fm probe: 0-3 tools $s"
    # cp -R -P -p -v: rc, a line, `cp -R s/ d` vs `cp -R s d`
    mkdir -p s/in d1 d2 d3; echo x > s/in/x
    out=$(cp -R -P -p -v -- s d3/ 2>&1); rc=$?
    out=${out%%$'\n'*}; out=${out//"$W"/W}
    s="cp -RPpv rc=$rc first-line=[${out:0:90}]"
    cp -R s/ d1 2>/dev/null; cp -R s d2 2>/dev/null
    kind d1/s; a=$REPLY; kind d1/in; b=$REPLY
    s+=" | cp -R s/ d: d/s=$a d/in=$b"
    echo "fm probe: 0-3 $s"
    # mv / cp over a 0444 file; case folding; devices
    echo old > ro1; chmod 444 ro1; echo new > t1; mv -- t1 ro1 2>/dev/null; rc=$?
    s="mv-over-0444 rc=$rc content=$(cat ro1)"
    echo old > ro2; chmod 444 ro2; echo new > t2; cp -- t2 ro2 2>/dev/null; rc=$?
    s+=" cp-over-0444 rc=$rc content=$(cat ro2)"
    : > CaseName; [[ -e casename ]] && s+=" fold=yes" || s+=" fold=no"
    s+=" dev: T=$(stat "$SF" "$SD" -- "$W" 2>/dev/null) /=$(stat "$SF" "$SD" -- / 2>/dev/null) pwd0=$(stat "$SF" "$SD" -- "$ROOT" 2>/dev/null)"
    [[ -n $WIN ]] && s+=" /tmp=$(stat "$SF" "$SD" -- /tmp 2>/dev/null)"
    echo "fm probe: 0-3 $s"
    # cp -v line timing: one big file (a generated, non-sparse source), the line vs the end
    [[ -n $WIN && -z ${FMPROBE_BIGMB-} ]] && mb=128
    mkdir -p src2; s=xxxxxxxx; for (( i = 0; i < 17; i++ )); do s+=$s; done
    printf '%s' "$s" > c1; local -a cs=(); for (( i = 0; i < mb; i++ )); do cs+=(c1); done
    cat -- "${cs[@]}" > src2/a_big
    if [[ $OS == Darwin && $SCRIPTK == bsd ]]; then wrap=(script -q /dev/null) why=script-pty
    elif [[ $(stdbuf -oL printf ok 2>/dev/null) == ok ]]; then wrap=(stdbuf -oL) why=stdbuf
    elif [[ $SCRIPTK == bsd ]]; then wrap=(script -q /dev/null) why=script-pty; fi
    cpline; a=$REPLY
    if (( ${#wrap[@]} )); then cpline "${wrap[@]}"; b=$REPLY; else b='-'; fi
    echo "fm probe: 0-3 cp -v ${mb} MiB: plain $a | $why $b"
    rm -rf -- src2 dst2 c1
    [[ -n $WIN ]] && p03links
}
p03links() { # the Windows runtimes: ln -s and cp -R -P of links, MSYS / CYGWIN unset vs nativestrict
    local L=$W/ln s n rc ns=winsymlinks:nativestrict
    mkdir -p -- "$L/src/d" "$L/o1" "$L/o2"; echo x > "$L/src/d/f"
    s="env MSYS=${MSYS-unset} CYGWIN=${CYGWIN-unset};"
    ( unset MSYS CYGWIN; ln -s d "$L/src/u" ) 2>/dev/null; kind "$L/src/u"; s+=" ln-unset=$REPLY"
    MSYS=$ns CYGWIN=$ns ln -s -- "$L/src/d" "$L/src/abs" 2>/dev/null
    MSYS=$ns CYGWIN=$ns ln -s -- d "$L/src/rel" 2>/dev/null
    MSYS=$ns CYGWIN=$ns ln -s -- missing "$L/src/broken" 2>/dev/null
    kind "$L/src/abs"; s+=" ln-native=$REPLY"; kind "$L/src/rel"; s+="/$REPLY"; kind "$L/src/broken"; s+="/$REPLY |"
    for n in abs rel broken; do
        ( unset MSYS CYGWIN; exec cp -R -P -p -- "$L/src/$n" "$L/o1/" ) 2>/dev/null; rc=$?
        kind "$L/o1/$n"; s+=" unset:$n=rc$rc:$REPLY"
    done
    for n in abs rel broken; do
        MSYS=$ns CYGWIN=$ns cp -R -P -p -- "$L/src/$n" "$L/o2/" 2>/dev/null; rc=$?
        kind "$L/o2/$n"; s+=" native:$n=rc$rc:$REPLY"
    done
    echo "fm probe: 0-3 links $s"
    p03xlink
}
# xk PATH -> REPLY = kind:target:resolves|dangling (the target as readlink reads it)
xk() {
    kind "$1"
    if [[ $REPLY == link ]]; then
        REPLY+=":$(readlink -- "$1" 2>/dev/null):"
        if [[ -e $1 ]]; then REPLY+=ok; else REPLY+=dangling; fi
    fi
}
# winls DIR -- REPLY = what Windows sees there (cmd's `dir /a:l`): NAME=SYMLINKD|SYMLINK|
# JUNCTION per native reparse point, "none" if there is none
winls() {
    local l w o='' re='<(SYMLINKD|SYMLINK|JUNCTION)>[[:space:]]+([^[:space:]]+)'
    w=$(cygpath -w -- "$1" 2>/dev/null) || { REPLY=-; return; }
    while IFS= read -r l; do
        [[ $l =~ $re ]] && o+=" ${BASH_REMATCH[2]}=${BASH_REMATCH[1]}"
    done < <(MSYS2_ARG_CONV_EXCL='*' tmo 20 cmd.exe /d /c dir /a:l "$w" 2>/dev/null < /dev/null)
    REPLY=${o# }; [[ -n $REPLY ]] || REPLY=none
}
# p03xlink -- Q16-b: relative links to siblings inside ONE cp -R -P tree (a_link -> z_dir
# is copied before its target, z_link -> a_dir after it; b_link -> missing where it can be
# made), unset vs nativestrict, and a second pass: the data first, then every link made
# again from readlink with nativestrict
p03xlink() {
    local X=$W/x s m rc n t ns=winsymlinks:nativestrict
    local -a ln=(a_link z_link b_link)
    mkdir -p -- "$X/src/t/a_dir" "$X/src/t/z_dir"; echo a > "$X/src/t/a_dir/f"; echo z > "$X/src/t/z_dir/f"
    # (native links where the runtime makes them, else its default kind: noted as src-mode)
    ( cd -- "$X/src/t" && MSYS=$ns CYGWIN=$ns ln -s z_dir a_link && MSYS=$ns CYGWIN=$ns ln -s a_dir z_link ) 2>/dev/null \
        && s='src-mode=native' \
        || { s='src-mode=default'; ( cd -- "$X/src/t" && rm -f a_link z_link && unset MSYS CYGWIN && ln -s z_dir a_link && ln -s a_dir z_link ) 2>/dev/null; }
    ( cd -- "$X/src/t" && MSYS=$ns CYGWIN=$ns ln -s missing b_link ) 2>/dev/null
    s+=" src:"; for n in "${ln[@]}"; do xk "$X/src/t/$n"; s+=" $n=$REPLY"; done
    winls "$X/src/t"; s+=" win: $REPLY"
    for m in unset native; do
        mkdir -p -- "$X/$m"
        if [[ $m == unset ]]; then ( unset MSYS CYGWIN; exec cp -R -P -p -- "$X/src/t" "$X/$m/" ) 2>/dev/null; rc=$?
        else MSYS=$ns CYGWIN=$ns cp -R -P -p -- "$X/src/t" "$X/$m/" 2>/dev/null; rc=$?; fi
        s+=" | $m rc=$rc:"; for n in "${ln[@]}"; do xk "$X/$m/t/$n"; s+=" $n=$REPLY"; done
        winls "$X/$m/t"; s+=" win: $REPLY"
    done
    # the second pass on the nativestrict copy: each link made again from the source's readlink
    rc=0
    for n in "${ln[@]}"; do
        [[ -L $X/src/t/$n ]] || continue
        t=$(readlink -- "$X/src/t/$n")
        rm -f -- "$X/native/t/$n"
        MSYS=$ns CYGWIN=$ns ln -s -- "$t" "$X/native/t/$n" 2>/dev/null || rc=1
    done
    s+=" | 2pass rc=$rc:"; for n in "${ln[@]}"; do xk "$X/native/t/$n"; s+=" $n=$REPLY"; done
    winls "$X/native/t"; s+=" win: $REPLY"
    echo "fm probe: 0-3 xlink $s"
}

# ---- 0-4 shell-out on a pty ------------------------------------------------------------
p04() {
    if [[ -z $SCRIPTK ]]; then echo "fm probe: 0-4 pty SKIP (no usable script(1))"; return; fi
    local P=$T/pty R ts rc s l n h
    mkdir -p -- "$P"; R=$P/res; : > "$R"
    cat > "$P/child.sh" <<'EOF'
# the shell-out's child: reports a SIGINT (its trap), else ends after 5 s
P=$1 tag=$2
trap 'echo "$tag=INT" >> "$P/res"; exit 130' INT
stty -a < /dev/tty > "$P/a.child.$tag" 2>&1; stty -g < /dev/tty > "$P/g.child.$tag" 2>&1
: > "$P/$tag.ready"
for (( i = 0; i < 50; i++ )); do sleep 0.1; done
echo "$tag=noINT" >> "$P/res"; exit 3
EOF
    cat > "$P/prog.sh" <<'EOF'
# kfm 0-4: fv.video's TUI inside script(1)'s pty, a dosShell prototype
P=$1 ROOT=$2
res() { echo "$*" >> "$P/res"; }
mark() { : > "$P/$1"; }
trap 'mark end' EXIT
source "$ROOT/kbool.sh" && kk.uses fv.drivers || { res "load=fail"; exit 1; }
key() { FV_EV_KEY=''; fv.drivers.getEvent 10; res "$1=${FV_EV_KEY:-none}"; }
s0=$(stty -g < /dev/tty); stty -a < /dev/tty > "$P/a.0" 2>&1; echo "$s0" > "$P/g.0"
fv.video.initVideo || { res "init=fail"; exit 1; }
s1=$(stty -g <&"$FV_TTY_FD"); stty -a <&"$FV_TTY_FD" > "$P/a.raw" 2>&1
[[ $(stty -a <&"$FV_TTY_FD") == *-ixon* ]] && res "raw-ixon=off" || res "raw-ixon=ON"
mark k1; key ctrlS
mark k2; key ctrlO
printf '\033[?1049lMAINSCREEN' >&"$FV_TTY_FD"
mark k3; key any
printf '\033[?1049h' >&"$FV_TTY_FD"
# dos fg|bg|bgr -- doneVideo, trap : INT, the child (fg: a foreground command; bg: `&` +
# wait by pid; bgr: `( trap - INT; exec child ) &` + wait), the trap back, initVideo
dos() {
    local rc w1=- p
    fv.video.doneVideo
    [[ $(stty -g < /dev/tty) == "$s0" ]] && res "$1-mode=cooked" || res "$1-mode=DIFF"
    trap : INT
    if [[ $1 == fg ]]; then "$BASH" "$P/child.sh" "$P" "$1"; rc=$?
    else
        if [[ $1 == bg ]]; then "$BASH" "$P/child.sh" "$P" "$1" & p=$!
        else ( trap - INT; exec "$BASH" "$P/child.sh" "$P" "$1" ) & p=$!; fi
        wait "$p"; rc=$?; w1=$rc
        while (( rc > 128 )) && kill -0 "$p" 2>/dev/null; do wait "$p"; rc=$?; done
    fi
    trap - INT
    res "$1-rc=$rc $1-wait1=$w1 $1-parent=alive"
    fv.video.initVideo || res "$1-reinit=fail"
}
dos fg
dos bg
dos bgr
[[ $(stty -g <&"$FV_TTY_FD") == "$s1" ]] && res "reraw=same" || res "reraw=DIFF"
mark k4; key after
fv.video.doneVideo
stty -a < /dev/tty > "$P/a.end" 2>&1; stty -g < /dev/tty > "$P/g.end" 2>&1
[[ $(stty -g < /dev/tty) == "$s0" ]] && res "final=same" || res "final=DIFF"
EOF
    w() { local i; for (( i = 0; i < 150; i++ )); do [[ -e $P/$1 ]] && return 0; [[ -e $P/end ]] && return 1; sleep 0.1; done; return 1; }
    feed() {
        w k1 && printf '\023' && w k2 && printf '\017' && w k3 && printf 'x' \
            && w fg.ready && sleep 0.3 && printf '\003' && w bg.ready && sleep 0.3 && printf '\003' \
            && w bgr.ready && sleep 0.3 && printf '\003' && w k4 && printf 'q'
        w end
    }
    if [[ $SCRIPTK == lin ]]; then
        printf -v s '%q ' "$BASH" "$P/prog.sh" "$P" "$ROOT"
        feed | SHELL=$BASH tmo 60 script -q -c "$s" /dev/null > "$P/ts" 2>&1
    else
        feed | tmo 60 script -q /dev/null "$BASH" "$P/prog.sh" "$P" "$ROOT" > "$P/ts" 2>&1
    fi
    rc=$?
    s=''; while IFS= read -r l; do s+=" $l"; done < "$R"
    # (the typescript in bytes: the alternate-screen switches fv.video and the Ctrl+O view sent)
    ts=$(LC_ALL=C; t=$(< "$P/ts"); h=${t//$'\e[?1049h'/}; l=${t//$'\e[?1049l'/}; n=0
        [[ $t == *$'\e[?1049lMAINSCREEN'*$'\e[?1049h'* ]] && n=1
        printf '%d %d %d' $(( (${#t} - ${#h}) / 8 )) $(( (${#t} - ${#l}) / 8 )) "$n")
    read -r h l n <<< "$ts"
    echo "fm probe: 0-4 pty script=$SCRIPTK rc=$rc$s alt: ?1049h=$h ?1049l=$l ctrlO-switch=$n"
}

# ---- 0-6 stty fields around doneVideo (0-4's files) -------------------------------------
# sttyset FILE NAME -- the `stty -a` fields of FILE into the assoc array NAME (one per
# setting; "x = y" -> x=y, "speed N baud" -> speed=N, rows / columns either order, the
# BSD "lflags:" heads dropped)
sttyset() {
    local -n _s=$2
    local -a a
    local t
    _s=()
    while read -ra a; do for t in "${a[@]}"; do _s["$t"]=1; done; done < <(LC_ALL=C sed -E \
        -e 's/ = /=/g' -e 's/speed ([0-9]+) baud/speed=\1/' -e 's/([0-9]+) (rows|columns)/\2=\1/g' \
        -e 's/(rows|columns) ([0-9]+)/\1=\2/g' -e 's/(^|[[:space:]])[a-z]+:([[:space:]]|$)/ /g' -e 's/;/ /g' "$1")
}
# sttydiff A B -- REPLY = none, or was[the fields only in A] now[the fields only in B], sorted
sttydiff() {
    local -A x y
    local k o='' n=''
    sttyset "$1" x; sttyset "$2" y
    for k in "${!x[@]}"; do [[ -n ${y[$k]-} ]] || o+="$k"$'\n'; done
    for k in "${!y[@]}"; do [[ -n ${x[$k]-} ]] || n+="$k"$'\n'; done
    if [[ -z $o$n ]]; then REPLY=none; return; fi
    o=$(printf '%s' "$o" | LC_ALL=C sort | tr '\n' ' '); n=$(printf '%s' "$n" | LC_ALL=C sort | tr '\n' ' ')
    REPLY="was[${o% }] now[${n% }]"
}
# gdiff A B -- REPLY = same, or the `stty -g` fields (split on ':') that differ: i:a>b
gdiff() {
    local a b i o=''
    local -a p q
    a=$(< "$1"); b=$(< "$2")
    if [[ $a == "$b" ]]; then REPLY=same; return; fi
    IFS=: read -ra p <<< "$a"; IFS=: read -ra q <<< "$b"
    for (( i = 0; i < ${#p[@]} || i < ${#q[@]}; i++ )); do
        [[ ${p[i]-} == "${q[i]-}" ]] || o+=" $i:${p[i]-}>${q[i]-}"
    done
    REPLY="DIFF${o}"
}
p06() {
    local P=$T/pty s t
    if [[ ! -s $P/a.0 ]]; then echo "fm probe: 0-6 stty SKIP (no 0-4 run)"; return; fi
    [[ -s $P/a.raw ]] && { sttydiff "$P/a.0" "$P/a.raw"; s=" raw: $REPLY"; }
    for t in fg bg bgr; do
        [[ -s $P/a.child.$t ]] || { s+=" | child.$t: none-captured"; continue; }
        sttydiff "$P/a.0" "$P/a.child.$t"; s+=" | child.$t: $REPLY"
        gdiff "$P/g.0" "$P/g.child.$t"; s+=" g=$REPLY"
    done
    if [[ -s $P/a.end ]]; then
        sttydiff "$P/a.0" "$P/a.end"; s+=" | end: $REPLY"
        gdiff "$P/g.0" "$P/g.end"; s+=" g=$REPLY"
    else s+=" | end: none-captured"; fi
    echo "fm probe: 0-6 stty (vs before initVideo)$s"
}

want 01 && section 0-1 p01
want 02 && section 0-2 p02
want 03 && section 0-3 p03
want 04 && section 0-4 p04
want 06 && section 0-6 p06
exit 0
