#!/bin/sh
# .github/ci/parts.sh -- one CI row as several jobs, each with a part of the suites
# (POSIX sh and awk: every platform of ci.yml runs it). Only a PARTIAL run of at most
# five rows is split (rows.sh); the whole gate never is.
#
#   parts.sh count PLATFORM-SLUG  how many parts a row gets (rows.sh asks)
#   parts.sh args PLATFORM:I/N    the gate's words for part I of N (suites.sh asks, for
#                                 GATE_PART): suites, or one suite and `-- -n 1,4,7`
#   parts.sh ran OUT              rc 1 when a cell of the gate's OUT dir ran no test (verdict.sh)
#   parts.sh sum DIR ROW:N ...    the last job: DIR holds the artifacts gate-ROW-IofN; a
#                                 line per row, rc 1 when a part or a suite is missing, a
#                                 test file is in no part or in two, or a gate is red
#
# The suites come from GATE_SUITES (suites.sh). Every part makes the same plan from the
# same tree, so nothing is handed from job to job; `sum` looks at what the gates really
# got and ran (argv.txt, cells.tsv). CUT is the one suite long enough to be cut: into
# slices by its test files, each a part of its own, because the gate gives `-n` to every
# suite it runs. A row gets the fewest parts that stay below TARGET seconds, MAX at most.
#
#     GATE_SUITES='kcl kcl/fv.fm' sh .github/ci/parts.sh args windows:1/3     # by hand
set -uf

CUT=kcl/fv.fm
MAX=4
TARGET=1500
# suite|seconds on Windows|elsewhere: the slowest of some runs (December 2026; Alpine 5.1
# is the slow one of the others). They only balance the parts: a wrong number makes a run
# longer, never leaves a test out. A suite that is not here counts as the last line.
# The rows but Windows and Alpine 5.1 need about 65 % of the second number (count).
WEIGHTS='kcl/fv.fm|2010|1600
kcl|880|910
kcl/fv.fm/fileops|750|220
kcl/fv.bookmarks|420|290
ktests|410|90
kcl/fv.dlg|380|215
kcl/tarchive|490|70
kkore|225|190
kcl/fv.fmarc|810|260
kcl/fv.fmsftp|270|100
kcl/fv.views|180|120
kcl/fv.video|155|90
kcl/tremote|410|90
kcl/fv.serve|130|90
kklass|125|30
kcl/tjob|125|80
kcl/fv.dialogs|100|65
kcl/ttreecmp|80|25
kcl/tdirectory|75|25
kcl/fv.app|65|40
kcl/fv.msgbox|65|40
kcl/thttpserver|60|30
kcl/fv.menus|50|25
kcl/tfile|40|10
kcl/tlinefile|40|25
kcl/math|40|15
kcl/trecentlist|40|12
*|25|8'

here=$(cd "$(dirname "$0")" && pwd) || exit 2
root=$here/../..
nl='
'
die() { echo "parts.sh: $*" >&2; exit 2; }

# discover : every suite id of the tree, as the gate finds them (suitejob.sh)
discover() {
    (cd "$root" && find . -name '.?*' -prune -o -path '*/tests/tests.sh' -print) |
        sed -e 's|^\./||' -e 's|/*tests/tests\.sh$||' | grep . | LC_ALL=C sort
}
# files : the numbers of CUT's test files, one per line, as the runner's -n takes them
files() {
    (cd "$root/$CUT/tests" && find . -name '[0-9][0-9][0-9]_*.sh') |
        sed -e 's|.*/\([0-9]*\)_[^/]*$|\1|' -e 's|^0*\([0-9]\)|\1|' | LC_ALL=C sort -n | uniq
}
# resolve IDS : the asked suites as ids out of the list IDS, once each. A word is an id
# or its last component, as for the gate; `lax` keeps a word that is none (count has no tree)
resolve() {
    words=$(GATE_PART='' sh "$here/suites.sh") || exit 2
    printf '%s\n' "$1" | awk -v words="$words" -v lax="${2:-}" '
        { id[++n] = $0; last = $0; sub(/.*\//, "", last); cnt[last]++; of[last] = $0; is[$0] = 1 }
        END {
            k = split(words, w, " ")
            for (i = 1; i <= k; i++) {
                a = w[i]; sub(/\/$/, "", a); sub(/\/tests\.sh$/, "", a); sub(/\/tests$/, "", a); sub(/^\.\//, "", a)
                if (a == "all") { for (j = 1; j <= n; j++) want[id[j]] = 1; continue }
                if (!(a in is)) {
                    if (cnt[a] == 1) a = of[a]
                    else if (lax != "") { is[a] = 1; id[++n] = a }
                    else { print "parts.sh: no suite, or more than one: " a > "/dev/stderr"; exit 2 }
                }
                want[a] = 1
            }
            for (j = 1; j <= n; j++) if (id[j] in want) print id[j]
        }'
}
# plan PLATFORM N I : ids on stdin. N 0: prints the number of parts. Else part I of N: the
# line `all ID...`, or `cut K C` (slice K of C of CUT)
plan() {
    awk -v plat="$1" -v N="$2" -v I="$3" -v cut="$CUT" -v max="$MAX" -v target="$TARGET" -v table="$(printf '%s' "$WEIGHTS" | tr '\n' ' ')" '
        # try P C : P parts, CUT in C slices (1: whole, an ordinary suite); the longest
        # part`s seconds, -1 when it cannot be done. part[] = the suites` parts
        function try(P, C,    i, j, b, q, rest, m) {
            rest = (C > 1) ? P - C : P
            if (C > 1 && !c0) return -1
            q = (C > 1) ? n - 1 : n
            if (rest < 0 || rest > q || (q > 0 && rest == 0)) return -1
            m = (C > 1) ? wt[c0] / C : 0
            for (i = 1; i <= P; i++) load[i] = 0
            for (i = 1; i <= n; i++) part[i] = 0
            for (j = 1; j <= q; j++) {
                b = 0
                for (i = 1; i <= n; i++) if (!part[i] && !(C > 1 && i == c0) && (!b || wt[i] > wt[b])) b = i
                part[b] = 1
                for (i = 2; i <= rest; i++) if (load[i] < load[part[b]]) part[b] = i
                load[part[b]] += wt[b]
                if (load[part[b]] > m) m = load[part[b]]
            }
            return m
        }
        # best P : bestc and the seconds for P parts
        function best(P,    C, s, bs) {
            bs = -1
            for (C = 1; C <= P; C++) { s = try(P, C); if (s >= 0 && (bs < 0 || s < bs)) { bs = s; bestc = C } }
            return bs
        }
        BEGIN {
            k = split(table, l, " "); col = (plat == "windows") ? 2 : 3
            for (i = 1; i <= k; i++) { split(l[i], f, "|"); w[f[1]] = f[col] + 0 }
        }
        { id[++n] = $0; wt[n] = ($0 in w) ? w[$0] : w["*"]; if ($0 == cut) c0 = n }
        END {
            if (!n) exit 2
            if (N == 0) {
                bs = -1
                for (P = 1; P <= max; P++) {
                    s = best(P)
                    if (s >= 0 && (bs < 0 || s < bs)) { bs = s; bp = P }
                    if (bs >= 0 && bs <= target) break
                }
                print bp; exit 0
            }
            if (best(N) < 0) exit 2
            try(N, bestc)
            if (bestc > 1 && I > N - bestc) { print "cut", I - (N - bestc), bestc; exit 0 }
            s = "all"
            for (i = 1; i <= n; i++) if (part[i] == I) s = s " " id[i]
            print s
        }'
}

case ${1:-} in
    count)
        ids=$(resolve "$(printf '%s\n' "$WEIGHTS" | sed -e 's/|.*//' -e '/^\*$/d')" lax) || exit 2
        case $2 in windows-* | linux-alpine-51) ;; *) TARGET=$((TARGET * 100 / 65)) ;; esac
        printf '%s\n' "$ids" | plan "${2%%-*}" 0 0 ;;
    args)
        case ${2:-} in [a-z]*:[1-9]/[1-9]) ;; *) die "'${2:-}' is no PLATFORM:I/N" ;; esac
        x=${2#*:}
        ids=$(discover)
        ids=$(resolve "$ids") || exit 2
        p=$(printf '%s\n' "$ids" | plan "${2%%:*}" "${x#*/}" "${x%/*}") || die "no plan for $2 of: $ids"
        case $p in
            'all '?*) printf '%s\n' "${p#all }" ;;
            'cut '*)
                l=$(files | awk -v s="${p#cut }" 'BEGIN { split(s, a, " ") } (NR - 1) % a[2] == a[1] - 1 { r = r c $0; c = "," } END { print r }')
                [ -n "$l" ] || die "no test files for part $2"
                printf '%s\n' "$CUT -- -n $l" ;;
            *) die "part $2 is empty" ;;
        esac ;;
    ran)
        [ -f "${2:-}/cells.tsv" ] || { echo "parts.sh: no cells.tsv in '${2:-}'"; exit 1; }
        awk -F '\t' 'NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next }
            { n++; if ($c["verdict"] == "NOTRUN" || $c["total"] + 0 == 0) { print "parts.sh: no test ran in " $c["suite"]; bad = 1 } }
            END { if (!n) { print "parts.sh: no cell ran"; bad = 1 } exit bad }' "$2/cells.tsv" ;;
    sum)
        dir=${2:-}
        shift 2
        want=$(resolve "$(discover)") || exit 2
        nums=$(files)
        red=0
        for r in "$@"; do
            row=${r%:*} n=${r##*:} i=0 bad='' got='' cuts='' cells='' verdicts=''
            while [ "$i" -lt "$n" ]; do
                i=$((i + 1))
                tag=''
                [ "$n" -eq 1 ] || tag="-${i}of$n"
                a=$dir/gate-$row$tag
                v=$(grep -h '^__GATE__' "$a/progress.txt" 2>/dev/null | tail -n 1 | cut -d : -f 2)
                if [ -z "$v" ] || [ ! -s "$a/cells.tsv" ] || [ ! -s "$a/argv.txt" ]; then
                    bad="$bad; part $i of $n has no result"
                    continue
                fi
                verdicts="$verdicts${verdicts:+ }$v"
                case $v in PASS | FLAKY | ENV) ;; *) bad="$bad; part $i of $n is $v" ;; esac
                e=$(sh "$0" ran "$a") || bad="$bad; part $i of $n: $e"
                cells="$cells$(sed 1d "$a/cells.tsv" | sed "s/^/$i	/")$nl"
                # (the gate quotes its words for a shell: 1\,3\,5)
                l=$(tr -d '\\' < "$a/argv.txt" | tr '\n' ' ' | sed -n 's/.* -- -n \([0-9,]*\).*/\1/p')
                s=$(sed 1d "$a/cells.tsv" | cut -f 6)
                if [ -n "$l" ]; then
                    [ "$s" = "$CUT" ] || bad="$bad; part $i of $n: a selection of files for $s"
                    cuts="$cuts$(printf '%s' "$l" | tr ',' '\n')$nl"
                else
                    got="$got$s$nl"
                fi
            done
            if [ -n "$cuts" ]; then
                got="$got$CUT$nl"
                f=$(printf '%s' "$cuts" | LC_ALL=C sort -n)
                [ "$f" = "$nums" ] || bad="$bad; the test files of $CUT are not in the parts once each"
            fi
            [ "$(printf '%s' "$got" | LC_ALL=C sort)" = "$(printf '%s\n' "$want" | LC_ALL=C sort)" ] ||
                bad="$bad; the suites are not in the parts once each"
            t=$(printf '%s' "$cells" | awk -F '\t' '{ s[$1] += $18; t += $11; p += $12; if (s[$1] > m) m = s[$1]; all += $18 }
                END { printf "tests %d/%d, the longest part %.0f min, all %.0f min", p, t, m / 60000, all / 60000 }')
            c=''
            [ -z "$cuts" ] || c=", $CUT by $(printf '%s\n' "$nums" | grep -c .) files"
            echo "$row: $n part(s) (${verdicts:-none}), $(printf '%s\n' "$want" | grep -c .) suite(s)$c, $t: ${bad:+RED}${bad:-ok}"
            [ -z "$bad" ] || red=1
        done
        exit "$red" ;;
    *) die "usage: count PLATFORM | args PLATFORM:I/N | ran OUT | sum DIR ROW:N..." ;;
esac
