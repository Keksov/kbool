#!/usr/bin/env bash
# .github/ci/readprobe.sh -- one line for the CI log: does this bash's `read`
# in a UTF-8 locale take the LF after a lone UTF-8 lead byte into the
# character, so the line runs into the next? Bash 5.2.21 on Cygwin does, for
# a plain read, `read -n` and `read -t` alike (kcl fv.serve reads bytes there:
# fv.serve._readb). A diagnostic for kcl's read audit: never fails.
loc=''
s=$'\303\251'
for l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
    r=$(LC_ALL=$l bash -c 'printf %s "${#1}"' _ "$s" 2>/dev/null)
    if [[ $r == 1 ]]; then loc=$l; break; fi
done
if [[ -z $loc ]]; then echo "read probe: bash $BASH_VERSION: no UTF-8 locale"; exit 0; fi
line="read probe: bash $BASH_VERSION $loc:"
for lead in '\303' '\342\202'; do
    for m in plain n t; do
        case $m in plain) a=() ;; n) a=(-n 100) ;; t) a=(-t 5) ;; esac
        export LC_ALL=$loc
        exec {fd}< <(printf "a${lead}\\nb\\n")
        v=''
        IFS= read -r "${a[@]}" -u "$fd" v
        exec {fd}<&-
        export LC_ALL=C
        if [[ $v == *b* ]]; then r=MERGED; else r=ok; fi
        line+=" ${lead//\\/}/$m=$r"
    done
done
echo "$line"
exit 0
