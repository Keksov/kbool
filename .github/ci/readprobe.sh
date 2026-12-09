#!/usr/bin/env bash
# .github/ci/readprobe.sh -- the kcl read audit's probe matrix (kcl
# docs/dev/archive/read-audit/PLAN.md, R0). A diagnostic for the CI log: it never
# fails and ends in a few seconds. Two "read probe:" lines.
#
# Line 1, "lead-LF": a lone UTF-8 lead byte (c3, e2 82) right before the
# delimiter, in a UTF-8 locale. Bash 5.1 / 5.2 take the delimiter into the
# bad character and run on (MERGED). Forms:
#   plain n t       IFS= read -r, -n 100, -t 5 on 'a<L>\nb\n'
#   dNUL dcomma     read -d '' on 'a<L>\0b\0', read -d , on 'a<L>,b,'
#   mapfile mapNUL  mapfile -t on 'a<L>\nb\n', mapfile -t -d '' on NULs
#   here            read -r -a <<< "x a<L>" (the here-string's own LF)
#   eofd eofl       'a<L>' with no delimiter: read -d '', a plain read
#   N               read -N 3 chunks of 'ab<e9>c<L>\nd' joined again
#   C               the plain read under an LC_ALL=C prefix (control)
# Verdicts: ok, MERGED (the next record came in), LF (the delimiter kept in
# the value), LOST (bytes missing or changed), BAD (anything else).
#
# Line 2, "mid-char": a writer sends 'a' and the first bytes of a euro sign,
# pauses 0.3 s, then sends the rest and an LF; the reader times out in the
# middle of the character and goes on reading (0.05 s per read). Forms:
#   tline           read -t 0.05, partial values joined until rc 0
#   tn tn1 tN       read -t 0.05 -d '' -n 100, -n 1, -N 100, joined to LF
#   untimed         a plain read (control: it waits)
#   C               tn under an LC_ALL=C prefix (control)
# Verdict: ok, or LOST when the joined bytes are not 'a<euro>\n'.
if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
    echo "read probe: bash $BASH_VERSION: older than 4.4, skipped"
    exit 0
fi
U=''
for l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
    r=$(LC_ALL=$l "$BASH" -c 'printf %s "${#1}"' _ $'\303\251' 2>/dev/null)
    if [[ $r == 1 ]]; then U=$l; break; fi
done
if [[ -z $U ]]; then echo "read probe: bash $BASH_VERSION: no UTF-8 locale"; exit 0; fi
export LC_ALL=C

# b1 LEAD FORM -- one lead-LF case; the verdict in R
b1() {
    local L=$1 v='' c='' acc='' fd s
    local -a m=() a=()
    local LC_ALL=$U
    R=BAD
    case $2 in
        plain|n|t|C)
            case $2 in n) a=(-n 100) ;; t) a=(-t 5) ;; esac
            exec {fd}< <(printf '%s\n%s\n' "a$L" b)
            if [[ $2 == C ]]; then LC_ALL=C IFS= read -r -u "$fd" v
            else IFS= read -r "${a[@]}" -u "$fd" v; fi
            exec {fd}<&-
            ;;
        dNUL)
            exec {fd}< <(printf '%s\0%s\0' "a$L" b)
            IFS= read -r -d '' -u "$fd" v
            exec {fd}<&-
            ;;
        dcomma)
            exec {fd}< <(printf '%s,%s,' "a$L" b)
            IFS= read -r -d , -u "$fd" v
            exec {fd}<&-
            ;;
        mapfile|mapNUL)
            if [[ $2 == mapfile ]]; then mapfile -t m < <(printf '%s\n%s\n' "a$L" b)
            else mapfile -t -d '' m < <(printf '%s\0%s\0' "a$L" b); fi
            v=${m[0]-}
            if (( ${#m[@]} != 2 )) && [[ $v != *b* ]]; then R=BAD; return; fi
            ;;
        here)
            read -r -a m <<< "x a$L"
            v=${m[1]-}
            if (( ${#m[@]} != 2 )); then R=BAD; return; fi
            ;;
        eofd|eofl)
            exec {fd}< <(printf '%s' "a$L")
            if [[ $2 == eofd ]]; then IFS= read -r -d '' -u "$fd" v
            else IFS= read -r -u "$fd" v; fi
            exec {fd}<&-
            if [[ $v == "a$L" ]]; then R=ok; else R=LOST; fi
            return
            ;;
        N)
            s="ab"$'\303\251'"c$L"$'\n'"d"
            exec {fd}< <(printf '%s' "$s")
            while c=''; IFS= read -r -N 3 -u "$fd" c || [[ -n $c ]]; do acc+=$c; done
            exec {fd}<&-
            if [[ $acc == "$s" ]]; then R=ok; else R=LOST; fi
            return
            ;;
    esac
    if [[ $v == "a$L" ]]; then R=ok
    elif [[ $v == *b* ]]; then R=MERGED
    elif [[ $v == "a$L"$'\n' || $v == "a$L"$'\0' || $v == "a$L," ]]; then R=LF
    else R=BAD; fi
}

# b2 HEAD TAIL FORM -- one mid-char case; the verdict in R
b2() {
    local H=$1 T=$2 v='' acc='' fd rc i
    local LC_ALL=$U
    exec {fd}< <(printf '%s' "a$H"; sleep 0.3; printf '%s\n' "$T")
    for (( i = 0; i < 100; i++ )); do
        v='' rc=0
        case $3 in
            tline) IFS= read -r -t 0.05 -u "$fd" v || rc=$? ;;
            tn) IFS= read -r -t 0.05 -d '' -n 100 -u "$fd" v || rc=$? ;;
            tn1) IFS= read -r -t 0.05 -d '' -n 1 -u "$fd" v || rc=$? ;;
            tN) IFS= read -r -t 0.05 -N 100 -u "$fd" v || rc=$? ;;
            untimed) IFS= read -r -u "$fd" v || rc=$? ;;
            C) LC_ALL=C IFS= read -r -t 0.05 -d '' -n 100 -u "$fd" v || rc=$? ;;
        esac
        acc+=$v
        if [[ $3 == tline || $3 == untimed ]]; then
            if (( rc == 0 )); then acc+=$'\n'; break; fi
        elif [[ $acc == *$'\n'* ]]; then break
        fi
        if (( rc != 0 && rc <= 128 )); then break; fi
    done
    exec {fd}<&-
    if [[ $acc == $'a\342\202\254\n' ]]; then R=ok; else R=LOST; fi
}

line="read probe: bash $BASH_VERSION $U: lead-LF"
for L in $'\303' $'\342\202'; do
    if [[ $L == $'\303' ]]; then line+=" c3:"; else line+=" | e282:"; fi
    for f in plain n t dNUL dcomma mapfile mapNUL here eofd eofl N C; do
        b1 "$L" "$f" 2>/dev/null
        line+=" $f=$R"
    done
done
echo "$line"

line="read probe: bash $BASH_VERSION $U: mid-char"
for sp in 2 1; do
    if (( sp == 2 )); then H=$'\342\202' T=$'\254'; line+=" e282|ac:"
    else H=$'\342' T=$'\202\254'; line+=" | e2|82ac:"; fi
    for f in tline tn tn1 tN untimed C; do
        b2 "$H" "$T" "$f" 2>/dev/null
        line+=" $f=$R"
    done
done
echo "$line"
exit 0
