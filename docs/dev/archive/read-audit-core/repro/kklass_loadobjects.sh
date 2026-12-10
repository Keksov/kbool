#!/usr/bin/env bash
# Repro (read audit core, R1): kklass_serializable loadObjects (kklass_serializable.sh:583,
# `while IFS= read -r __kk_line`) on a string-format file whose first record ends in a
# Latin-1 e-acute (0xE9, a lone UTF-8 lead byte) before the LF.
# Expect: 3 objects. Bug 1 (bash 5.1/5.2, UTF-8): records 1 and 2 merge -> 2 objects,
# the first holds an LF and record 2 in its last field.
# Run from the kbool root: bash docs/dev/read-audit-core/repro/kklass_loadobjects.sh
export LC_ALL=C.UTF-8
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
source "$root/kbool.sh" || exit 2
kk.uses kklass_serializable || exit 2
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
printf 'TRec:1:Jos\xe9\nTRec:2:Ann\nTRec:3:Bob\n' > "$tmp/objs.txt"
defineSerializableClass TRec "" ":" "string" property id property name >/dev/null
declare -a L=()
loadObjects "$tmp/objs.txt" TRec L >/dev/null 2>&1
echo "bash $BASH_VERSION  LC_ALL=$LC_ALL  file: 3 records"
echo "loadObjects: ${#L[@]} objects (want 3)"
for o in "${L[@]}"; do
    declare -n d="${o}_data"
    printf '  %s id=%s name=%q\n' "$o" "${d[id]}" "${d[name]}"
    unset -n d
done
# the generated fromString (kklass_serializable.sh:150, `IFS=: read -r id name <<< REC`):
# a last field ending in 0xE9 keeps the here-string's LF on 5.1/5.2 (bug 1 at EOF)
TRec.new one >/dev/null
one.fromString $'TRec:9:Jos\xe9' >/dev/null 2>&1
declare -n d=one_data
printf 'fromString TRec:9:Jos<E9>: name=%q (want $%sJos\\351%s)\n' "${d[name]}" "'" "'"
unset -n d
