#!/bin/sh
# .github/ci/pyprobe.sh -- one line for the CI log: the pythons that kcl's
# fv.serve test 011 looks for (python3, then python; it runs with 3.8 or later
# and SKIPs otherwise), as this row's PATH finds them. POSIX sh, every row;
# never fails. (On Windows a python3 may be the Store's stub: it prints a hint
# instead of a version, and 011 goes on to python.)
line='python probe:'
for p in python3 python; do
    if c=$(command -v "$p" 2>/dev/null); then
        line="$line $p=$c ($("$p" -V 2>&1 | head -n 1))"
    else
        line="$line $p=-"
    fi
done
echo "$line"
exit 0
