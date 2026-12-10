#!/usr/bin/env bash
# Repro (read audit core, R1): kklass_kkp.sh kkp.compile (kklass_kkp.sh:355,
# `while IFS= read -r raw_line`) on a .kkp whose method body has a `//` comment
# line ending in a Latin-1 e-acute (0xE9, a lone UTF-8 lead byte) before the LF.
# Expect: Increment adds 1 -> GetValue = 2. Bug 1 (bash 5.1/5.2, UTF-8): the
# comment line swallows the next line (FValue=...), the whole merged line is
# skipped as a comment -> GetValue = 1, silently.
# Run from the kbool root: bash docs/dev/read-audit-core/repro/kklass_kkp.sh
export LC_ALL=C.UTF-8
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
{
    printf 'interface\n\ntype\n  TCnt = class\n  private\n    FValue: Integer;\n  public\n'
    printf '    property Value read FValue write FValue;\n    procedure Increment;\n    function GetValue;\n  end;\n\n'
    printf 'implementation\n\nprocedure TCnt.Increment;\nbegin\n'
    printf '// add one, caf\xe9\n'
    printf 'FValue=$((FValue + 1))\nend;\n\n'
    printf 'function TCnt.GetValue;\nbegin\nRESULT="$FValue"\nend;\n\nend.\n'
} > "$tmp/cnt.kkp"
bash "$root/kklass/kklass_kkp.sh" "$tmp/cnt.kkp" "$tmp/cnt.sh" >/dev/null 2>&1
r=$(bash -c "source '$root/kklass/kklass.sh'; source '$tmp/cnt.sh'; TCnt.new c; c.Value = 1; c.Increment; c.GetValue; printf '%s' \"\$RESULT\"" 2>&1)
echo "bash $BASH_VERSION  LC_ALL=$LC_ALL"
echo "TCnt: Value=1, Increment, GetValue = $r (want 2)"
printf '  translated body lines with the increment: %s (want 1)\n' "$(grep -c 'FValue\\ +\\ 1' "$tmp/cnt.sh")"
