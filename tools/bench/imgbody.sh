#!/usr/bin/env bash
# tools/bench/imgbody.sh -- the img-body case of tools/bench/imgcases.sh,
# sourced by it (its ROOT, N, W, D, BASH, warm, mean in scope): the source time
# of a fv.dlg image's body, split by kind. The image format: kkore/kimage.sh
# (the layout comment, kk._img__text, kk._img__vals); the start that sources
# it: kkore/kimghit.sh kk._image_hit / kk._image__apply.
#
# The image is split (once per run, plain bash, not timed) into part files,
# by COMMANDS, each boundary checked against the writer's forms:
#   head     line 1, the header lines (their byte count: line 1's N), the #V
#            line (its V), the undo lists' line `__kk_img_fns=(…) __kk_img_ro=(…)`
#   funcs    the function texts (declare -f, multi-line): to the first
#            `declare -g` line after a `}` line
#   scalars  every variable block that is no array: `declare -g NAME=…` (the
#            plain batch and the flagged ones), namerefs, declared-only names
#   arrays   every array that is no class table: its `declare -ga/-gA` line,
#            its `NAME=(…)` / `NAME+=(…)` lines (the writer's compound form
#            since kkore L4a), its `NAME[k]=v` lines and its non-plain-key
#            loop form (two lines)
#   classes  the class tables (`<Class>_…` for a class of __kk_img_classes,
#            arrays and scalars) and kklass's own globals: the final block
#            (_KKLASS_*, __KKLASS_*) and the kklass units' variables before it
#            (KKLASS_DIR, KK_DECL_*, __KK_DECL_*, __KK_PASCAL_*, __KK_SINK*,
#            __KK_FUNC_MARK, __KK_NOFIELDS_MARK, __KK_LVU_*, __KK_CKK_*,
#            __kk_decl_*, __kk_find_class, __kk_k2_none, __kk_nocls_*)
#   tail     the readonly flags, kkore's registration (element lines and loop
#            forms into __KK_* tables), __KK_UNIT_USED, __kk_img_hooks, the
#            end mark
# Every #V name must open exactly one variable block, and the tail may hold
# only those forms (a chained image's deltas: refused, a note). A variable's
# block moves whole, its lines in their order. arrays.compound /
# classes.compound: the same parts with every array's element lines folded
# into `NAME=([k]=v …)` (then `NAME+=(…)` after a line kept as it is). Kept
# per element: a non-plain or empty key (literal `X[$'\r']=v` and the loop
# form) and a value with \r on every runtime (Git-bash and MSYS2 drop a CR
# inside a compound assignment; Cygwin keeps it, but the rows mean the same
# everywhere). A value with `]` or `@` folds (a %q word: the equality check
# guards it). The tail is never folded: its
# element lines assign into tables that exist before the image. Since kkore
# L4a the writer folds them itself (kimage.sh kk._img__vals): the compound
# parts then differ from the split ones only by what the writer keeps per
# element, and the rows still print.
#
# A child process (body.sh) sources ROOT/kbool.sh, then in ONE function with
# the header names and the loop temporaries local (as kk._image_hit) sources
# the parts in order (2>/dev/null, EPOCHREALTIME around each), checks the end
# mark and runs the settings hooks (kk._image_hook per entry); it prints
# `@ PART US` lines. The checks (before the timing): a dump of `declare -p`
# of every #V name and `declare -f` of every __kk_img_fns name (LC_ALL=C, no
# hooks) after the whole image, the split parts and the compound parts, in
# three processes, compared as text; a row whose load differs is not printed.
#
# Lazy images (kklass/docs/dev/archive/LAZY_PLAN.md §7.1, stage L3): the v2 image of
# the same request (KBOOL_IMAGE_LAZY=on, its own file) is sourced whole in the
# same loader (lazy: `@ whole`), then, at the top level, kk._lazy_need of the
# classes fvdlg --msgbox makes that are still lazy after the source, in the
# order it makes them (LZ_MSGBOX; the dump process writes that list, so an
# eager class is never timed; their ancestors load with them: `@ need`). A
# dump process first (not timed) records which classes those calls loaded
# (L of them) and the names their lazy texts define (`declare -g` lines —
# several names per statement since kkore L4a, the "ga" form: read through
# bash's own parse —, `NAME () ` function heads); the same names are cut from the v1 image (their
# variable blocks as written: element lines; their function texts) into the
# part `eager`, sourced alone in the loader (`@ eager`). The cut is checked
# like the split: declare -p / declare -f of those names after the whole v1
# image and after the cut, compared as text. Rows (bench.sh prints ms):
#   image.body.lazy           the v2 source (no hooks, as image.body.whole)
#   image.body.lazy.msgbox    the v2 source + the msgbox loads, one process
#   image.body.lazy.perclass  `@ need` / L: one class's lazy load (its
#                             `declare -g` text — one statement per attribute
#                             set since kkore L4a —, the eval, the loader's
#                             bookkeeping)
#   image.body.eager.perclass `@ eager` / L: the same class's share of the
#                             eager v1 body (its compound form since L4a)
# bench.sh prints lazy.perclass / eager.perclass: §7.1's question (the
# shadow-proof `declare -g` form against the eager form it replaced).

# body_fail TEXT -- the split met a form it does not know: a note, rc 1
body_fail() { echo "# image.body: $1 -- no rows"; return 1; }

# body_kk NAME -- rc 0 for kklass's own globals (the classes part)
body_kk() {
    case $1 in
        _KKLASS_*|__KKLASS_*|KKLASS_*|KK_DECL_*|__KK_DECL_*|__KK_PASCAL_*|__KK_SINK|__KK_SINK_*) return 0 ;;
        __KK_FUNC_MARK|__KK_NOFIELDS_MARK|__KK_LVU_*|__KK_CKK_*|__kk_decl_*|__kk_find_class|__kk_k2_none|__kk_nocls_*) return 0 ;;
    esac
    return 1
}

# body_fold NAME FIRST END -- BL[FIRST] (the declare line) and the element
# lines up to END into FR as they are and into FO folded; counts into FC
body_fold() {
    local nm=$1 j x e k v any=0 IFS=' '
    local -a run=()
    FO+=("${BL[$2]}"); FR+=("${BL[$2]}")
    for (( j = $2 + 1; j < $3; j++ )); do
        x=${BL[j]}; FR+=("$x")
        if [[ $x == "$nm=("* || $x == "$nm+=("* ]]; then
            # (the writer folded it already: kkore L4a, B)
            body_flush
            FO+=("$x"); any=1; FC[cimg]=$(( FC[cimg] + 1 ))
            continue
        fi
        if [[ $x == '__kk_img_k=('* ]]; then
            body_flush
            FO+=("$x" "${BL[j+1]}"); FR+=("${BL[j+1]}")
            j=$(( j + 1 )); any=1; FC[loop]=$(( FC[loop] + 1 ))
            continue
        fi
        FC[el]=$(( FC[el] + 1 ))
        e=${x#"$nm["}; k=${e%%]*}; v=${e#*]=}
        if [[ -z $k || $k == *[!$PLAIN]* || $e != "$k]="* ]]; then
            FC[key]=$(( FC[key] + 1 ))
        elif [[ $v == *'\r'* ]]; then
            FC[cr]=$(( FC[cr] + 1 ))
        else
            run+=("[$k]=$v")
            FC[fold]=$(( FC[fold] + 1 ))
            continue
        fi
        body_flush
        FO+=("$x"); any=1
    done
    body_flush
}
# (body_fold's run into FO: `NAME=(…)` first, `NAME+=(…)` after any element)
body_flush() {
    (( ${#run[@]} )) || return 0
    if (( any )); then FO+=("$nm+=(${run[*]})"); else FO+=("$nm=(${run[*]})"); fi
    any=1; run=()
    FC[runs]=$(( FC[runs] + 1 ))
}

# body_split IMG DIR -- the part files into DIR (and DIR/names: the #V names);
# notes into BN; rc 1 (a note printed) on a form the split does not know
BL=() BN=() FO=() FR=()
declare -A FC=()
# body_split's maps for the eager cut: NAME -> "FIRST END" (BL lines) of a
# variable block (BVB) and of a function text (BFR)
declare -A BVB=() BFR=()
body_split() {
    local LC_ALL=C P=$2 i j n s x r fl nm v0 t0 k b a
    local -a h=() vn=() bk=() bs=() be=()
    local -A vset=() seen=() cls=() pl=() pb=()
    local PLAIN="A-Za-z0-9_./:,+=-"     # kkore/kimage.sh __KK_IMG_PLAIN
    BL=() BN=() FO=() FC=([el]=0 [fold]=0 [key]=0 [cr]=0 [loop]=0 [runs]=0 [arr]=0 [farr]=0 [cimg]=0)
    mapfile -t BL < "$1"
    n=${#BL[@]}
    # head: line 1 `# kbool image v1 N P V`, N bytes of header lines, the #V line (V bytes), the undo lists
    read -r -a h <<< "${BL[0]-}"
    [[ ${h[0]-}${h[1]-}${h[2]-}${h[3]-} == '#kboolimagev1' && ${h[4]-} == [0-9]* && ${h[6]-} == [0-9]* ]] \
        || { body_fail "line 1 is no v1 header"; return 1; }
    i=1 s=0
    while (( s < h[4] && i < n )); do s=$(( s + ${#BL[i]} + 1 )); i=$(( i + 1 )); done
    (( s == h[4] )) && [[ ${BL[1]} == '#P'* ]] || { body_fail "the header lines do not end at byte ${h[4]}"; return 1; }
    [[ ${BL[i]-} == '#V'* ]] && (( ${#BL[i]} + 1 == h[6] )) || { body_fail "no #V line of ${h[6]} bytes after the header"; return 1; }
    x=${BL[i]#'#V'}; x=${x#$'\037'}
    IFS=$'\037' read -r -a vn <<< "$x"
    (( ${#vn[@]} )) || { body_fail "the image creates no variable"; return 1; }
    for x in "${vn[@]}"; do vset[$x]=1; done
    i=$(( i + 1 ))
    [[ ${BL[i]-} == '__kk_img_fns=('* ]] || { body_fail "no undo lists after the #V line"; return 1; }
    i=$(( i + 1 ))
    pl[head]=$i
    # the classes and the function names: the head part sourced with the header names local
    printf '%s\n' "${BL[@]:0:i}" > "$P/head"
    body_hdr "$P/head" || { body_fail "the head part does not source"; return 1; }
    for x in "${BCLS[@]}"; do cls[$x]=1; done
    # funcs: to the first `declare -g` line that starts the image or follows a `}` line
    t0=$i
    while (( i < n )); do
        if [[ ${BL[i]} == 'declare -g'* ]] && { (( i == t0 )) || [[ ${BL[i-1]} == '}' ]]; }; then break; fi
        i=$(( i + 1 ))
    done
    (( i < n )) || { body_fail "no variable line after the functions"; return 1; }
    pl[funcs]=$(( i - t0 ))
    if (( ${#BFNS[@]} == 0 && i > t0 )) || (( ${#BFNS[@]} && i == t0 )); then body_fail "the function texts do not match __kk_img_fns"; return 1; fi
    if (( i > t0 )); then printf '%s\n' "${BL[@]:t0:i-t0}" > "$P/funcs"; else : > "$P/funcs"; fi
    # the variables: blocks (FIRST, END, kind s / a)
    v0=$i nm="" a=0
    while (( i < n )); do
        x=${BL[i]}
        if [[ $x == 'declare -g'* ]]; then
            r=${x#declare -g}
            if [[ $r == ' '* ]]; then fl=""; r=${r# }; else fl=${r%% *}; r=${r#* }; fi
            nm=${r%%=*}
            [[ -n ${vset[$nm]-} && -z ${seen[$nm]-} ]] || { body_fail "line $(( i + 1 )) declares '$nm' (not in #V, or twice)"; return 1; }
            seen[$nm]=1
            (( ${#bs[@]} )) && be+=("$i")
            bk+=("$nm"); bs+=("$i")
            a=0; [[ $fl == *[aA]* ]] && a=1
            [[ $fl == *n* ]] && a=0
            i=$(( i + 1 )); continue
        fi
        if (( a )) && [[ $x == "$nm["* || $x == "$nm=("* || $x == "$nm+=("* ]]; then i=$(( i + 1 )); continue; fi
        if (( a )) && [[ $x == '__kk_img_k=('* && ${BL[i+1]-} == 'for __kk_img_i in '*"; do $nm["* ]]; then i=$(( i + 2 )); continue; fi
        break
    done
    be+=("$i")
    (( ${#seen[@]} == ${#vn[@]} )) || { body_fail "${#seen[@]} variable blocks for ${#vn[@]} #V names"; return 1; }
    # (the maps of the eager cut: every variable block; every function text,
    # from its `NAME () ` head line to the next head of an image function)
    BVB=() BFR=()
    for (( b = 0; b < ${#bk[@]}; b++ )); do BVB[${bk[b]}]="${bs[b]} ${be[b]}"; done
    local -A fset=()
    for x in "${BFNS[@]}"; do fset[$x]=1; done
    nm=""
    for (( j = pl[head]; j < v0; j++ )); do
        x=${BL[j]}
        [[ $x == *' () ' && -n ${fset[${x% () }]-} ]] || continue
        [[ -z $nm ]] || BFR[$nm]+=" $j"
        nm=${x% () }
        BFR[$nm]=$j
    done
    [[ -z $nm ]] || BFR[$nm]+=" $v0"
    # the tail: only the forms kimage.sh writes there for an unchained image
    t0=$i
    while (( i < n )); do
        x=${BL[i]}
        case $x in
            'readonly '*) [[ -n ${vset[${x#readonly }]-} ]] || { body_fail "tail line $(( i + 1 )): readonly of a name not in #V"; return 1; } ;;
            __KK_[A-Z_]*\[*\]=*) ;;
            __KK_UNIT_USED=*) ;;
            '__kk_img_hooks=('*) ;;
            __kk_img_end=*) (( i == n - 1 )) || { body_fail "the end mark is not the last line"; return 1; } ;;
            '__kk_img_k=('*) [[ ${BL[i+1]-} == 'for __kk_img_i in '*'; do __KK_'[A-Z_]*\[* ]] || { body_fail "tail line $(( i + 1 )): a loop form into a table that is not kkore's"; return 1; }
                i=$(( i + 1 )) ;;
            *) body_fail "tail line $(( i + 1 )) is no form of an unchained image's tail (${x:0:40}…)"; return 1 ;;
        esac
        i=$(( i + 1 ))
    done
    [[ ${BL[n-1]} == __kk_img_end=* ]] || { body_fail "no end mark"; return 1; }
    # the variable parts (a block moves whole), the compound rewrite
    local -a ps=() pa=() pc=() pac=() pcc=()
    local cv=0 kv=0
    for (( b = 0; b < ${#bk[@]}; b++ )); do
        nm=${bk[b]}
        k=0
        if body_kk "$nm"; then k=2; kv=$(( kv + 1 ))
        else
            r=$nm x=""
            while [[ $r == *_* ]]; do
                x+=${r%%_*}; r=${r#*_}
                if [[ -n $x && -n ${cls[$x]-} ]]; then k=1; cv=$(( cv + 1 )); break; fi
                x+=_
            done
        fi
        r=${BL[bs[b]]#declare -g}; fl=${r%% *}
        FR=()
        if [[ $r == ' '* || $fl != *[aA]* || $fl == *n* ]]; then
            # (no array: a scalar block; the lines walked forward -- a slice of
            # BL walks it from its start: minutes for the 3000 blocks)
            for (( j = bs[b]; j < be[b]; j++ )); do FR+=("${BL[j]}"); done
            if (( k )); then pc+=("${FR[@]}"); pcc+=("${FR[@]}"); else ps+=("${FR[@]}"); fi
            continue
        fi
        FC[arr]=$(( FC[arr] + 1 ))
        FO=()
        s=${FC[runs]}
        body_fold "$nm" "${bs[b]}" "${be[b]}"
        (( FC[runs] > s )) && FC[farr]=$(( FC[farr] + 1 ))
        if (( k )); then pc+=("${FR[@]}"); pcc+=("${FO[@]}"); else pa+=("${FR[@]}"); pac+=("${FO[@]}"); fi
    done
    body_put "$P/scalars" ps
    body_put "$P/arrays" pa
    body_put "$P/arrays.compound" pac
    body_put "$P/classes" pc
    body_put "$P/classes.compound" pcc
    printf '%s\n' "${BL[@]:t0:n-t0}" > "$P/tail"
    printf '%s\n' "${vn[@]}" > "$P/names"
    # the notes: lines and bytes per part (the bytes of the parts add up to the image's)
    pl[scalars]=${#ps[@]} pl[arrays]=${#pa[@]} pl[classes]=${#pc[@]} pl[tail]=$(( n - t0 ))
    pl[arrays.compound]=${#pac[@]} pl[classes.compound]=${#pcc[@]}
    pb[head]=0 pb[funcs]=0
    for (( b = 0; b < pl[head]; b++ )); do pb[head]=$(( pb[head] + ${#BL[b]} + 1 )); done
    for (( b = pl[head]; b < v0; b++ )); do pb[funcs]=$(( pb[funcs] + ${#BL[b]} + 1 )); done
    body_bytes scalars ps; body_bytes arrays pa; body_bytes classes pc; body_bytes arrays.compound pac; body_bytes classes.compound pcc
    pb[tail]=0
    for (( b = t0; b < n; b++ )); do pb[tail]=$(( pb[tail] + ${#BL[b]} + 1 )); done
    s=0 x=""
    for k in head funcs scalars arrays classes tail; do
        s=$(( s + pb[$k] )); x+=", $k ${pl[$k]} lines ${pb[$k]} bytes"
    done
    IFS=$'\037' read -r -a h <<< "${BL[1]}"
    (( s == 10#${h[2]:-0} )) || { body_fail "the parts hold $s bytes, the image $(( 10#${h[2]:-0} ))"; return 1; }
    BN+=("parts${x#,}; total $s bytes (= the image), $n lines")
    BN+=("compound parts: arrays.compound ${pl[arrays.compound]} lines ${pb[arrays.compound]} bytes, classes.compound ${pl[classes.compound]} lines ${pb[classes.compound]} bytes")
    BN+=("classes part: $cv variables of the ${#BCLS[@]} classes of __kk_img_classes (<Class>_*) + $kv kklass globals; ${#bk[@]} variables in all, ${#BFNS[@]} functions")
    BN+=("folded ${FC[farr]} of ${FC[arr]} arrays into ${FC[runs]} compound assignments: ${FC[fold]} of ${FC[el]} element lines; kept per element: ${FC[key]} non-plain or empty keys (literal form), ${FC[cr]} values with \\r (on every runtime: Git-bash / MSYS2 drop a CR in a compound assignment); ${FC[loop]} loop forms kept; ${FC[cimg]} compound assignments the image holds already (kkore L4a) kept; the tail (kkore registration) never folded")
}
# body_eager DIR -- the eager cut DIR/eager: the function texts named in
# DIR/eager.fns, then the variable blocks named in DIR/eager.names, from the
# v1 image (BL, BVB, BFR of body_split); rc 1 (a note) when one is missing
body_eager() {
    local n r j
    local -a fl=() vl=() out=()
    mapfile -t fl < "$1/eager.fns"
    mapfile -t vl < "$1/eager.names"
    (( ${#fl[@]} + ${#vl[@]} )) || { echo "# image.body: the lazy texts of the loaded classes define no name: no eager rows"; return 1; }
    for n in "${fl[@]}"; do
        r=${BFR[$n]-}
        [[ $r == *' '* ]] || { echo "# image.body: the function $n of a lazy text is not in the v1 image: no eager rows"; return 1; }
        for (( j = ${r% *}; j < ${r#* }; j++ )); do out+=("${BL[j]}"); done
    done
    for n in "${vl[@]}"; do
        r=${BVB[$n]-}
        [[ $r == *' '* ]] || { echo "# image.body: the variable $n of a lazy text is not in the v1 image: no eager rows"; return 1; }
        for (( j = ${r% *}; j < ${r#* }; j++ )); do out+=("${BL[j]}"); done
    done
    printf '%s\n' "${out[@]}" > "$1/eager"
}
# body_put FILE ARRAY -- the lines into FILE (an empty array: an empty file)
body_put() {
    local -n __bp_a=$2
    if (( ${#__bp_a[@]} )); then printf '%s\n' "${__bp_a[@]}" > "$1"; else : > "$1"; fi
}
# body_bytes PART ARRAY -- pb[PART] = its bytes (body_split's pb)
body_bytes() {
    local -n __bb_a=$2
    local __bb_x __bb_s=0
    for __bb_x in "${__bb_a[@]}"; do __bb_s=$(( __bb_s + ${#__bb_x} + 1 )); done
    pb[$1]=$__bb_s
}
# body_hdr FILE -- BCLS / BFNS: __kk_img_classes / __kk_img_fns of the head part
BCLS=() BFNS=()
body_hdr() {
    local __kk_img_key="" __kk_img_nonce="" __kk_img_wtime="" __kk_img_stamp="" __kk_img_stime=""
    local -a __kk_img_edges=() __kk_img_reqf=() __kk_img_units=() __kk_img_classes=() __kk_img_fns=() __kk_img_ro=() __kk_img_base=()
    source "$1" 2>/dev/null || return 1
    BCLS=("${__kk_img_classes[@]}") BFNS=("${__kk_img_fns[@]}")
}

# body_cmp A B -> CMP: "==" or "!=" and the first differing names (`f NAME`: a function)
CMP=""
body_cmp() {
    local x="" y="" k c=0 l
    local -a la=() lb=() d=()
    local -A ra=() rb=()
    read -r -N 268435456 x < "$1" || :
    read -r -N 268435456 y < "$2" || :
    if [[ -n $x && $x == "$y" ]]; then CMP="== whole"; return 0; fi
    [[ -n $x && -n $y ]] || { CMP="!= whole (a dump is empty)"; return 1; }
    mapfile -t la < "$1"; mapfile -t lb < "$2"
    k=""
    for l in "${la[@]}"; do if [[ $l == '@@'* ]]; then k=${l#@@}; ra[$k]=""; else ra[$k]+=$l$'\n'; fi; done
    k=""
    for l in "${lb[@]}"; do if [[ $l == '@@'* ]]; then k=${l#@@}; rb[$k]=""; else rb[$k]+=$l$'\n'; fi; done
    for l in "${la[@]}"; do
        [[ $l == '@@'* ]] || continue
        k=${l#@@}
        if [[ ${ra[$k]} != "${rb[$k]-<missing>}" ]]; then c=$(( c + 1 )); (( ${#d[@]} < 6 )) && d+=("${k# }"); fi
    done
    CMP="!= whole ($c differing names, first: ${d[*]})"
    return 1
}

# the classes fvdlg --msgbox makes, in the order it makes them (LAZY_PLAN
# §1.2: TDlgApp brings TApplication TProgram TGroup TView, TDialog TWindow)
LZ_MSGBOX="TDlgApp TDesktop TBackground TDialog TFrame TStaticText TButton"

imgbody() {
    local P=$W/body i k out l okc=1 oks=1 rc IMG1 IMG2="" okl=0 oke=0 L=0 p0="" p1="" im
    local -a lzl=()
    local -A S=()
    if ! warm hit.sh "$D" "" -; then echo "# image.body: no valid image after three starts ($WHY)"; exit 3; fi
    IMG1=$IMG
    rm -rf -- "$P"; mkdir -p "$P" || exit 2
    body_split "$IMG" "$P" || { rm -rf -- "$P"; exit 3; }
    # the child: $2 mode (whole / split / comp / lazy / eager; dump-* = no
    # timing, no hooks: a dump into $5; dump-lazy: files in $3), $3 the parts,
    # $4 the image
    local child=""
    IFS= read -r -d '' child <<'EOF' || :
source "$1/kbool.sh" || exit 2
__kk_imb_load() {
    local __kk_img_key="" __kk_img_vs="" __kk_img_nonce="" __kk_img_wtime="" __kk_img_end="" __kk_img_stamp="" __kk_img_stime="" __kk_img_i="" __kk_img_lzf=""
    local -a __kk_img_files=() __kk_img_edges=() __kk_img_reqf=() __kk_img_units=() __kk_img_classes=() \
          __kk_img_fns=() __kk_img_ro=() __kk_img_base=() __kk_img_hooks=() __kk_im_pl=() __kk_img_k=() __kk_img_v=()
    local __kk_imb_t0 __kk_imb_t1 __kk_imb_p __kk_imb_f __kk_imb_e
    local -a __kk_imb_ps=(whole)
    case $1 in
        *split) __kk_imb_ps=(head funcs scalars arrays classes tail) ;;
        *comp) __kk_imb_ps=(head funcs scalars arrays.compound classes.compound tail) ;;
        *eager) __kk_imb_ps=(eager) ;;
    esac
    for __kk_imb_p in "${__kk_imb_ps[@]}"; do
        __kk_imb_f=$2/$__kk_imb_p
        [[ $__kk_imb_p != whole ]] || __kk_imb_f=$3
        __kk_imb_t0=$EPOCHREALTIME
        source "$__kk_imb_f" 2>/dev/null || return 3
        __kk_imb_t1=$EPOCHREALTIME
        __kk_imb_out+="@ $__kk_imb_p $(( 10#${__kk_imb_t1//[.,]/} - 10#${__kk_imb_t0//[.,]/} ))"$'\n'
    done
    # (the eager cut has no header and no end mark)
    [[ $1 != *eager ]] || return 0
    [[ $__kk_img_end == "$__kk_img_nonce" ]] || return 4
    __kk_imb_fns=("${__kk_img_fns[@]}")
    [[ $1 == split || $1 == comp ]] || return 0
    __kk_imb_t0=$EPOCHREALTIME
    for __kk_imb_e in "${__kk_img_hooks[@]}"; do
        [[ ${__kk_imb_e#*"$__KK_SEP"} != : ]] || continue
        kk._image_hook "${__kk_imb_e%%"$__KK_SEP"*}" "${__kk_imb_e#*"$__KK_SEP"}" || return 5
    done
    __kk_imb_t1=$EPOCHREALTIME
    __kk_imb_out+="@ hooks $(( 10#${__kk_imb_t1//[.,]/} - 10#${__kk_imb_t0//[.,]/} ))"$'\n'
}
__kk_imb_out="" __kk_imb_fns=()
__kk_imb_load "$2" "$3" "$4" || { printf '@ fail %s\n' "$?"; exit 3; }
if [[ $2 == lazy || $2 == dump-lazy ]]; then
    # the msgbox classes still lazy after the source, as fvdlg makes them
    # (dump-lazy writes that list from lazy.all: an eager class is never
    # timed, so `@ need` / L counts lazy loads only)
    __kk_imb_p0=${#_KKLASS_LAZY[@]}
    (( __kk_imb_p0 )) || { printf '@ fail: no class is lazy after the source\n'; exit 3; }
    if [[ $2 == dump-lazy ]]; then
        mapfile -t __kk_imb_need < "$3/lazy.all"
        : > "$3/lazy.need"
        for __kk_imb_c in "${__kk_imb_need[@]}"; do
            [[ -z ${_KKLASS_LAZY[$__kk_imb_c]+x} ]] || printf '%s\n' "$__kk_imb_c" >> "$3/lazy.need"
        done
    fi
    mapfile -t __kk_imb_need < "$3/lazy.need"
    declare -A __kk_imb_tx=()
    if [[ $2 == dump-lazy ]]; then
        # (each pending class's text, by its entry's TEXT_VAR: p|l|f US PARENT US OPTS US TEXT_VAR US STUBS)
        for __kk_imb_c in "${!_KKLASS_LAZY[@]}"; do
            IFS=$'\037' read -r -a __kk_imb_ea <<< "${_KKLASS_LAZY[$__kk_imb_c]}"
            __kk_imb_v=${__kk_imb_ea[3]-}
            [[ -n $__kk_imb_v ]] && __kk_imb_tx[$__kk_imb_c]=${!__kk_imb_v-}
        done
    fi
    __kk_imb_t0=$EPOCHREALTIME
    for __kk_imb_c in "${__kk_imb_need[@]}"; do
        kk._lazy_need "$__kk_imb_c"
        (( $? != 1 )) || { printf '@ fail: kk._lazy_need %s\n' "$__kk_imb_c"; exit 3; }
    done
    __kk_imb_t1=$EPOCHREALTIME
    __kk_imb_out+="@ need $(( 10#${__kk_imb_t1//[.,]/} - 10#${__kk_imb_t0//[.,]/} ))"$'\n'
    if [[ $2 == dump-lazy ]]; then
        # the classes loaded, and the names their texts define (`declare -g`
        # lines; `NAME () ` function heads at the start of a line)
        : > "$3/lazy.loaded"; : > "$3/eager.names"; : > "$3/eager.fns"
        # __kk_imb_nf STATEMENT — the names a `local …` STATEMENT declares,
        # one per line: it runs here, `local -p` lists its locals; a name is
        # taken from a line that starts `declare -FLAGS NAME` only when
        # `local -p NAME` finds it (a value's continuation line that looks
        # like a declaration names no local of this function, or one listed
        # already)
        __kk_imb_nf() {
            eval "$1"
            local __kk_imb_np __kk_imb_nq
            local -A __kk_imb_ns=()
            __kk_imb_np=$(local -p)
            while IFS= read -r __kk_imb_nq; do
                [[ $__kk_imb_nq == 'declare -'* ]] || continue
                __kk_imb_nq=${__kk_imb_nq#declare -* }; __kk_imb_nq=${__kk_imb_nq%%=*}
                [[ $__kk_imb_nq == __kk_imb_n[pqs] || -n ${__kk_imb_ns[$__kk_imb_nq]+x} ]] && continue
                local -p -- "$__kk_imb_nq" &>/dev/null || continue
                __kk_imb_ns[$__kk_imb_nq]=1
                printf '%s\n' "$__kk_imb_nq"
            done < <(printf '%s\n' "$__kk_imb_np")
        }
        for __kk_imb_c in "${!__kk_imb_tx[@]}"; do
            [[ -n ${_KKLASS_LAZY_DONE[$__kk_imb_c]-} ]] || continue
            printf '%s\n' "$__kk_imb_c" >> "$3/lazy.loaded"
            while IFS= read -r __kk_imb_l; do
                case $__kk_imb_l in
                    'declare -g'*)
                        # (one statement may declare several names — the
                        # "ga" form, kkore L4a: the statement made `local`,
                        # its names from __kk_imb_nf)
                        __kk_imb_r=${__kk_imb_l#declare -g}
                        if [[ $__kk_imb_r == ' '* ]]; then __kk_imb_r="local$__kk_imb_r"; else __kk_imb_r="local -$__kk_imb_r"; fi
                        __kk_imb_nf "$__kk_imb_r" >> "$3/eager.names" ;;
                    [!\ ]*' () ')
                        [[ ${__kk_imb_l% () } == *' '* ]] || printf '%s\n' "${__kk_imb_l% () }" >> "$3/eager.fns" ;;
                esac
            done < <(printf '%s\n' "${__kk_imb_tx[$__kk_imb_c]}")
        done
        printf '%s %s\n' "$__kk_imb_p0" "${#_KKLASS_LAZY[@]}" > "$3/lazy.count"
        exit 0
    fi
fi
if [[ $2 == dump-* ]]; then
    mapfile -t __kk_imb_names < "$3/names"
    # (the eager cut's check: only the names of the lazy texts, after the cut
    # and after the whole v1 image)
    if [[ $2 == dump-eager || $2 == dump-wsub ]]; then
        mapfile -t __kk_imb_names < "$3/eager.names"
        mapfile -t __kk_imb_fns < "$3/eager.fns"
    fi
    LC_ALL=C
    {
        for __kk_imb_n in "${__kk_imb_names[@]}"; do printf '@@ %s\n' "$__kk_imb_n"; declare -p -- "$__kk_imb_n" 2>&1; done
        for __kk_imb_n in "${__kk_imb_fns[@]}"; do printf '@@f %s\n' "$__kk_imb_n"; declare -f -- "$__kk_imb_n"; done
    } > "$5"
    exit 0
fi
printf '%s' "$__kk_imb_out"
EOF
    printf '%s' "$child" > "$W/body.sh"
    echo "# image.body.* rows: in-process source times, not starts"
    for l in "${BN[@]}"; do echo "# image.body: $l"; done
    # the checks: three dumps in three processes
    for k in whole split comp; do
        out=$(KBOOL_IMAGE_DIR=$D "$BASH" "$W/body.sh" "$ROOT" "dump-$k" "$P" "$IMG" "$P/dump.$k" 2>/dev/null)
        rc=$?
        if (( rc )); then
            echo "# image.body: the $k load failed (rc $rc${out:+, ${out#@ }})"
            [[ $k == whole ]] && { rm -rf -- "$P"; exit 3; }
            [[ $k == split ]] && oks=0
            [[ $k == comp ]] && okc=0
        fi
    done
    if (( oks )); then
        body_cmp "$P/dump.whole" "$P/dump.split" || oks=0
        echo "# image.body: split $CMP"
    fi
    if (( okc )); then
        body_cmp "$P/dump.whole" "$P/dump.comp" || okc=0
        echo "# image.body: compound $CMP"
    fi
    (( oks )) || echo "# image.body: the split rows are not printed (the split load differs)"
    (( okc )) || echo "# image.body: the compound rows are not printed (the compound load differs)"
    rm -f -- "$P"/dump.*
    # the lazy rows: the v2 image of the same request (KBOOL_IMAGE_LAZY=on,
    # its own file); the msgbox loads recorded once (dump-lazy), the eager
    # cut of the same classes from the v1 image, checked
    if LZ=on warm hit.sh "$D" "" -; then
        isv2 "$IMG" image.body.lazy && { IMG2=$IMG okl=1; }
    else
        echo "# image.body.lazy: no valid image after three starts ($WHY)"
    fi
    IMG=$IMG1
    if (( okl )); then
        printf '%s\n' $LZ_MSGBOX > "$P/lazy.all"
        out=$(KBOOL_IMAGE_DIR=$D "$BASH" "$W/body.sh" "$ROOT" dump-lazy "$P" "$IMG2" 2>/dev/null) \
            || { echo "# image.body.lazy: the v2 load failed (rc $?${out:+, ${out#@ }}): no lazy rows"; okl=0; }
    fi
    if (( okl )); then
        mapfile -t lzl < "$P/lazy.loaded"
        L=${#lzl[@]}
        read -r p0 p1 < "$P/lazy.count" || :
        echo "# image.body.lazy: the v2 image leaves $p0 classes lazy after its source; the msgbox calls ($LZ_MSGBOX) loaded L=$L of them, $p1 stay lazy"
        if (( L == 0 )); then
            echo "# image.body.lazy.perclass: the msgbox calls loaded no lazy class: no per-class rows"
        elif body_eager "$P"; then
            oke=1
            for k in wsub eager; do
                out=$(KBOOL_IMAGE_DIR=$D "$BASH" "$W/body.sh" "$ROOT" "dump-$k" "$P" "$IMG1" "$P/dump.$k" 2>/dev/null) \
                    || { echo "# image.body: the $k dump failed (rc $?${out:+, ${out#@ }})"; oke=0; }
            done
            if (( oke )); then
                body_cmp "$P/dump.wsub" "$P/dump.eager" || oke=0
                echo "# image.body: eager cut of the L classes $CMP"
            fi
            (( oke )) || echo "# image.body.eager.perclass: not printed (the eager cut's load differs or failed)"
            rm -f -- "$P"/dump.*
        fi
        (( L )) && echo "# image.body.lazy.perclass = (image.body.lazy.msgbox - image.body.lazy) / L, the eval of the classes' \`declare -g\` texts with the loader; image.body.eager.perclass = the same L classes' v1 variable blocks (as written: compound since kkore L4a) and functions sourced alone / L; L=$L"
    fi
    # the timing: whole / split / compound (/ lazy / eager) interleaved, a fresh process each
    for (( i = 0; i < N; i++ )); do
        for k in whole split comp lazy eager; do
            [[ $k == split ]] && (( ! oks )) && continue
            [[ $k == comp ]] && (( ! okc )) && continue
            [[ $k == lazy ]] && (( ! okl )) && continue
            [[ $k == eager ]] && (( ! oke )) && continue
            im=$IMG1; [[ $k == lazy ]] && im=$IMG2
            out=$(KBOOL_IMAGE_DIR=$D "$BASH" "$W/body.sh" "$ROOT" "$k" "$P" "$im" 2>/dev/null) \
                || { echo "# image.body: a $k start failed (${out##*@ })"; rm -rf -- "$P"; exit 3; }
            while IFS= read -r l; do
                [[ $l == '@ '* ]] || continue
                l=${l#@ }
                [[ ${l#* } != *[!0-9]* ]] || continue
                S[$k.${l%% *}]=$(( ${S[$k.${l%% *}]:-0} + ${l#* } ))
            done <<< "$out"
        done
    done
    mean image.body.whole "${S[whole.whole]:-0}" "$N"
    if (( oks )); then
        l=0
        for k in head funcs scalars arrays classes tail; do
            mean "image.body.$k" "${S[split.$k]:-0}" "$N"
            l=$(( l + ${S[split.$k]:-0} ))
        done
        mean image.body.hooks "${S[split.hooks]:-0}" "$N"
    fi
    if (( okc )); then
        mean image.body.arrays.compound "${S[comp.arrays.compound]:-0}" "$N"
        mean image.body.classes.compound "${S[comp.classes.compound]:-0}" "$N"
    fi
    if (( okl )); then
        mean image.body.lazy "${S[lazy.whole]:-0}" "$N"
        mean image.body.lazy.msgbox $(( ${S[lazy.whole]:-0} + ${S[lazy.need]:-0} )) "$N"
        (( L )) && mean image.body.lazy.perclass "${S[lazy.need]:-0}" $(( N * L ))
    fi
    (( oke )) && mean image.body.eager.perclass "${S[eager.eager]:-0}" $(( N * L ))
    if (( oks )); then
        echo "# image.body: the six parts sum to $(( l / N / 1000 )).$(( l / N / 100 % 10 )) ms against $(( ${S[whole.whole]:-0} / N / 1000 )).$(( ${S[whole.whole]:-0} / N / 100 % 10 )) ms of the whole (five more sources in it)"
    fi
    rm -rf -- "$P"
}
