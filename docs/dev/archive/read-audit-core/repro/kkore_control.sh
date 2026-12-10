#!/usr/bin/env bash
# Control repro (read audit core, R1): kkore has no B site. This shows why the
# riskiest-looking kkore reads are class A:
#  (1) the image plain-line read `{ IFS= read -r l1 && IFS= read -r l2; } < IMG`
#      (kimghit.sh:794, kimage.sh:2852 / 2990, kimgbg.sh:534) on a header whose
#      plain line ends in a stamped file path with a Latin-1 e-acute (0xE9). On
#      bash 5.1/5.2 the read merges line 2 with line 3, but line 3
#      (`__kk_img_key=... __kk_img_nonce=...`) holds no <US>, so kk._image_pline
#      still parses: only the LAST file field grows; the fields the callers use
#      (pl[0] wtime, pl[1] size, pl[3] home, pl[8] request hash) are intact;
#  (2) kklass's here-string IFS splits (`IFS=$'\x1f' read -r -a A <<< SITE`,
#      `IFS=/ read -r -a S <<< PATH`, kklass.sh:210-428, kklass_compiler.sh:60-92):
#      a value ending in 0xE9 is not hit (the here-string's own LF is followed by
#      EOF);
#  (3) the control: the same line read with an `LC_ALL=C` prefix.
# Run from the kbool root: bash docs/dev/read-audit-core/repro/kkore_control.sh
export LC_ALL=C.UTF-8
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
source "$root/kbool.sh" || exit 2
declare -F kk._image_pline >/dev/null || source "$root/kkore/kimghit.sh" || exit 2
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
S=$'\x1f'
f1="/home/u/caf"$'\xe9'
plain="#P${S}1765000000${S}000000012345${S}tag${S}/home/u/kbool${S}-${S}stat${S}gnu9${S}abcd1234${S}rh42${S}1${S}$f1"
printf '%s\n' "# kbool image v1 300 120 40" "$plain" "__kk_img_key=k1 __kk_img_nonce=abcd1234" "rest" > "$tmp/x.img"
echo "bash $BASH_VERSION  LC_ALL=$LC_ALL"
l1="" l2=""
{ IFS= read -r l1 && IFS= read -r l2; } < "$tmp/x.img"
if [[ $l2 == *$'\n'* ]]; then m=MERGED; else m=one-line; fi
declare -a __kk_im_pl=() __kk_img_files=()
if kk._image_pline "$l2"; then p=ok; else p=FAILED; fi
printf '(1) plain line read: %s; pline %s; pl[0]=%s pl[1]=%s pl[3]=%s pl[8]=%s; last file=%q\n' \
    "$m" "$p" "${__kk_im_pl[0]-}" "${__kk_im_pl[1]-}" "${__kk_im_pl[3]-}" "${__kk_im_pl[8]-}" "${__kk_img_files[0]-}"
IFS=$'\x1f' read -r -a A <<< "a.sh:1${S}$f1"
IFS=/ read -r -a B <<< "$f1"
printf '(2) here-string splits: %s fields, last=%q; %s path parts, last=%q\n' "${#A[@]}" "${A[1]-}" "${#B[@]}" "${B[3]-}"
{ IFS= read -r l1 && LC_ALL=C IFS= read -r l2; } < "$tmp/x.img"
if [[ $l2 == *$'\n'* ]]; then m=MERGED; else m=one-line; fi
printf '(3) control, LC_ALL=C prefix: %s\n' "$m"
