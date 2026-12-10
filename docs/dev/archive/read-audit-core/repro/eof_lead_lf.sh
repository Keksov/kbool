#!/usr/bin/env bash
# Probe (read audit core, R1): bug 1 at the LAST line. A lone UTF-8 lead byte
# (Latin-1 e-acute, 0xE9) right before the final LF, then EOF: no next line to
# merge with, but on bash 5.1/5.2 in UTF-8 the lead byte and the LF become one
# character and the LF stays IN the value (the read then ends at EOF).
# The kcl R0 matrix had no such row ("here" = the here-string's own LF after an
# ASCII value; "eofl" = a lead byte at EOF without an LF).
# Run: bash docs/dev/read-audit-core/repro/eof_lead_lf.sh
export LC_ALL=C.UTF-8
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
v=$'Jos\xe9'
printf '%s\n' "$v" > "$tmp/one"
echo "bash $BASH_VERSION  LC_ALL=$LC_ALL  value=Jos<E9>"
x=""; read -r x <<< "$v"; r=$?;                   printf '  %-34s rc=%s %q\n' 'read -r x <<< V' "$r" "$x"
a=();  read -r -a a <<< "$v"; r=$?;               printf '  %-34s rc=%s %q\n' 'read -r -a A <<< V' "$r" "${a[0]-}"
p="" q=""; IFS=: read -r p q <<< "1:$v"; r=$?;    printf '  %-34s rc=%s %q\n' 'IFS=: read -r P Q <<< 1:V (Q)' "$r" "$q"
x=""; read -r x < <(printf '%s\n' "$v"); r=$?;    printf '  %-34s rc=%s %q\n' "read -r x < <(printf '%s\\n' V)" "$r" "$x"
x=""; read -r x < "$tmp/one"; r=$?;               printf '  %-34s rc=%s %q\n' 'read -r x < FILE (V LF)' "$r" "$x"
n=0; while IFS= read -r x || [[ -n $x ]]; do n=$((n+1)); y=$x; done < "$tmp/one"
                                                   printf '  %-34s n=%s %q\n' 'while read loop, FILE' "$n" "$y"
mapfile -t m < "$tmp/one";                         printf '  %-34s n=%s %q\n' 'mapfile -t, FILE' "${#m[@]}" "${m[0]-}"
x=""; LC_ALL=C read -r x <<< "$v"; r=$?;           printf '  %-34s rc=%s %q\n' 'control: LC_ALL=C read -r x <<< V' "$r" "$x"
