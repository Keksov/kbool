#!/bin/sh
# .github/ci/arctools.sh [TOOL...] -- the archive tools of a CI row, for kcl/tarchive.
# Prints which there are; TOOLs are those this row must have (its packages are
# installed for them): one missing is exit 5. So a test of tarchive that skips
# for want of a tool can only do so where the row is meant to lack it (freebsd
# clean; zstd and unzip on some).
#   tar     GNU tar, as `gtar` or `tar`
#   7z      7-Zip or p7zip, as `7zz`, `7z` or `7za`
#   unzip   KCL_UNZIP when set, else `unzip`
set -u

# first NAME... : the path of the first of these programs
first() { for n in "$@"; do command -v "$n" 2>/dev/null && return 0; done; return 1; }
have=' '
for n in gtar tar; do
    p=$(command -v "$n" 2>/dev/null) || continue
    v=$("$p" --version 2>/dev/null </dev/null | head -n 1)
    echo "arctools: $n = $p: $v"
    case $v in *'GNU tar'*) have="${have}tar " ;; esac
done
if p=$(first 7zz 7z 7za); then
    echo "arctools: 7z = $p: $("$p" i 2>/dev/null </dev/null | tr -d '\r' | grep -m 1 7-Zip)"
    have="${have}7z "
fi
p=${KCL_UNZIP:-$(first unzip)}
if [ -n "$p" ] && [ -x "$p" ]; then echo "arctools: unzip = $p"; have="${have}unzip "; fi
for n in gzip bzip2 xz zstd; do
    if p=$(command -v "$n" 2>/dev/null); then echo "arctools: $n = $p"; have="$have$n "; fi
done
rc=0
for n in "$@"; do
    case $have in *" $n "*) ;; *) echo "arctools: this row must have $n"; rc=5 ;; esac
done
exit "$rc"
