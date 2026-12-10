#!/usr/bin/env bash
# Repro (read audit core, R1, item 3): kimghit.sh kk._image__hdr (the image
# hit path, every start through an image) pins `local LC_ALL=C` (kimghit.sh:964)
# for its byte-counted `read -N` of the header. Not a read-locale bug, a
# LC_ALL-handling one:
#  normal     the header reads (rc 0), nothing on stderr;
#  readonly   `readonly LC_ALL=C.UTF-8`: the `local` fails with a message on
#             the caller's stderr; the -N counts are then characters, so a
#             header with a UTF-8 path is misread (rc 1: no hit);
#  rejected   `LC_ALL=xx_YY.UTF-8` (bash keeps the UTF-8 of LANG): the restore
#             at the function's return warns, and the shell is left in C.
# Run from the kbool root: bash docs/dev/read-audit-core/repro/kkore_lcall.sh
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
S=$'\x1f'
plain="#P${S}1765000000${S}000000012345${S}tag${S}/home/u/kbool${S}-${S}stat${S}gnu9${S}abcd1234${S}rh42${S}1${S}/home/u/caf"$'\xc3\xa9'".sh"
run=$'__kk_x=1\n'
vs="#V${S}__kk_x"$'\n'
lens=$(LC_ALL=C; p="$plain"$'\n'; printf '%s %s %s' "$(( ${#p} + ${#run} ))" "${#p}" "${#vs}")
read -r N P V <<< "$lens"
{ printf '# kbool image v1 %s %s %s\n' "$N" "$P" "$V"; printf '%s\n' "$plain"; printf '%s' "$run" "$vs"; } > "$tmp/x.img"
probe() {   # MODE
    LANG=C.UTF-8 bash -c '
        root=$1 img=$2 mode=$3
        case $mode in
            normal)   export LC_ALL=C.UTF-8 ;;
            readonly) readonly LC_ALL=C.UTF-8 ;;
            rejected) export LC_ALL=xx_YY.UTF-8 ;;
        esac
        source "$root/kbool.sh" 2>/dev/null || exit 2
        declare -F kk._image_pline >/dev/null || source "$root/kkore/kimghit.sh" || exit 2
        s=$'"'"'\xc3\xa9'"'"'; before=${#s}
        __kk_im_img=$img __kk_im_why=""
        declare -a __kk_im_pl=() __kk_img_files=()
        __kk_hc_1="" __kk_hc_2="" __kk_img_vs=""
        kk._image__hdr; rc=$?
        after=${#s}
        printf "rc=%s why=[%s] last file=%q; length of e-acute before/after: %s/%s\n" "$rc" "$__kk_im_why" "${__kk_img_files[0]-}" "$before" "$after"
    ' probe "$root" "$tmp/x.img" "$1" 2>&1 | sed "s|^|  $1: |; s|$root/||"
}
echo "bash $BASH_VERSION"
probe normal
probe readonly
probe rejected
