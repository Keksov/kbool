#!/bin/sh
# .github/ci/partial.sh -- one line when this run is a PARTIAL gate, nothing when it is
# the whole one (POSIX sh; verdict.sh on every row and ci.yml's job `rows`). Partial: a
# manual run with a `suites` input that is not `all` (GATE_SUITES, suites.sh) or a `rows`
# input that is not `all` (GATE_ROWS, rows.sh). Partial by what was asked for, not by
# counting: a list that happens to name every row is still one.
set -f
suites=$(GATE_PART='' sh "$(dirname "$0")/suites.sh" 2>/dev/null) || suites="(invalid: ${GATE_SUITES:-})"
rows=
IFS=' ,'
for w in ${GATE_ROWS:-}; do
    [ -z "$w" ] || rows="$rows${rows:+ }$w"
done
rows=${rows:-all}
[ "$suites:$rows" = all:all ] ||
    printf '%s\n' "PARTIAL gate (suites: $suites; rows: $rows): a quick check, not the gate that closes a phase"
