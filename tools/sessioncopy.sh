#!/usr/bin/env bash
# tools/sessioncopy.sh -- a copy of the five repositories (kbool, kkore, kklass,
# kcl, ktests) for one more work session, made from the local folders, and the
# way of its commits back. Nothing here talks to GitHub.
#
#     bash tools/sessioncopy.sh make NAME      # ../kbool-NAME, branch perf-NAME
#     bash tools/sessioncopy.sh update NAME    # the main folder's new commits -> the copy
#     bash tools/sessioncopy.sh land NAME      # the copy's commits -> the main folder
#
# The rules of work in a copy: docs/dev/SESSION_COPIES.md.
#
# make    clones the main folder's branch `main` of each repository. In the copy
#         the remote `main` is the main folder, `origin` is GitHub.
# update  merges the main folder's `main` into each repository of the copy, the
#         submodules first. A conflict stops it: resolve, commit, run it again.
# land    fast-forwards the main folder's `main` branches, kbool last. Everything
#         is checked before the first one moves; a main folder that has commits
#         the copy lacks is refused (update first, run the tests again).
#
# The main folder's uncommitted files are never touched: land refuses when the
# copy changed a file that is changed there.
# rc 0 = done; 1 = refused or a conflict, the reason on stderr; 2 = usage.
set -u

SUBS=(kkore kklass kcl ktests)
ALL=("${SUBS[@]}" .)

die() { printf 'sessioncopy: %s\n' "$*" >&2; exit 1; }
usage() { sed -n '6,8s/^#  *//p' "$0" >&2; exit 2; }
# sha REPO REV : the commit, empty when there is none
sha() { git -C "$1" rev-parse -q --verify "$2^{commit}" 2>/dev/null; }
# has REPO OLD NEW : OLD is NEW or one of its ancestors
has() { git -C "$1" merge-base --is-ancestor "$2" "$3" 2>/dev/null; }
label() { [[ $1 == . ]] && printf kbool || printf %s "$1"; }

[[ $# == 2 ]] || usage
cmd=$1 name=$2
[[ $name =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "a name is made of a-z, 0-9 and '-': $name"

here=$(cd "${BASH_SOURCE[0]%/*}/.." && pwd) || exit 1
# run from inside a copy: its remote `main` names the main folder
if m=$(git -C "$here" remote get-url main 2>/dev/null); then
    here=$(cd "$m" && pwd) || die "the main folder is gone: $m"
fi
copy=${here%/*}/kbool-$name
branch=perf-$name

make_copy() {
    local r n tip url k v
    [[ ! -e $copy ]] || die "$copy is there already"
    for r in "${ALL[@]}"; do
        [[ $(sha "$here/$r" refs/heads/main) ]] || die "$(label "$r"): no branch main in $here"
    done
    for r in "${SUBS[@]}"; do
        n=$(git -C "$here" rev-parse "main:$r")
        tip=$(sha "$here/$r" refs/heads/main)
        has "$here/$r" "$n" "$tip" || die "$r: its main does not hold ${n:0:7}, the commit kbool names"
    done
    for r in . "${SUBS[@]}"; do
        # an empty folder stands where a submodule goes; git clones into it
        git clone -q -o main -b main "$here/$r" "$copy/$r" || die "$(label "$r"): clone failed; remove $copy"
        git -C "$copy/$r" checkout -q --no-track -b "$branch" || die "$(label "$r"): no branch; remove $copy"
        git -C "$copy/$r" branch -q -D main || exit 1
        url=$(git -C "$here/$r" remote get-url origin 2>/dev/null) &&
            git -C "$copy/$r" remote add origin "$url"
        for k in user.name user.email; do
            v=$(git -C "$here/$r" config --local "$k") && git -C "$copy/$r" config "$k" "$v"
        done
    done
    for r in "${ALL[@]}"; do
        printf '%-7s %s\n' "$(label "$r")" "$(git -C "$copy/$r" log -1 --format='%h %s')"
    done
    printf 'made %s, branch %s\n' "$copy" "$branch"
}

# the copy is there, each repository on its branch with nothing uncommitted
check_copy() {
    local r b
    [[ -d $copy ]] || die "no copy $copy"
    for r in "${ALL[@]}"; do
        b=$(git -C "$copy/$r" symbolic-ref -q --short HEAD)
        [[ $b == "$branch" ]] || die "$(label "$r") of the copy is on '$b', not on $branch"
        # in kbool a submodule's newer commit is not an uncommitted file here
        [[ -z $(git -C "$copy/$r" status --porcelain --untracked-files=no --ignore-submodules=all) ]] ||
            die "$(label "$r") of the copy has uncommitted changes"
    done
}

update_copy() {
    local r tip out left
    check_copy
    for r in "${ALL[@]}"; do
        git -C "$copy/$r" fetch -q main main:refs/remotes/main/main || die "$(label "$r"): fetch failed"
    done
    for r in "${SUBS[@]}"; do
        tip=$(sha "$copy/$r" refs/remotes/main/main)
        if has "$copy/$r" "$tip" HEAD; then
            printf '%-7s nothing new\n' "$r"
            continue
        fi
        out=$(git -C "$copy/$r" merge -m "Merge the main folder's main into $branch" "$tip" 2>&1) ||
            { printf '%s\n' "$out" >&2; die "$r: resolve it in $copy/$r, commit, run update again"; }
        printf '%-7s merged %s\n' "$r" "${tip:0:7}"
    done
    tip=$(sha "$copy" refs/remotes/main/main)
    if has "$copy" "$tip" HEAD; then
        printf '%-7s nothing new\n' kbool
    else
        if ! out=$(git -C "$copy" merge -m "Merge the main folder's main into $branch" "$tip" 2>&1); then
            # both sides moved a submodule: the copy's commit holds them both by now
            git -C "$copy" add -- "${SUBS[@]}" 2>/dev/null
            left=$(git -C "$copy" diff --name-only --diff-filter=U)
            [[ -z $left ]] && git -C "$copy" rev-parse -q --verify MERGE_HEAD >/dev/null &&
                git -C "$copy" commit -q --no-edit ||
                { printf '%s\n' "$out" >&2; die "kbool: resolve it in $copy, commit, run update again"; }
        fi
        printf '%-7s merged %s\n' kbool "${tip:0:7}"
    fi
    printf 'updated; run the tests again before land\n'
}

land_copy() {
    local r old new f n
    local -A to=()
    check_copy
    for r in "${ALL[@]}"; do
        n=$(label "$r")
        [[ $(git -C "$here/$r" symbolic-ref -q --short HEAD) == main ]] || die "$n of $here is not on main"
        old=$(sha "$here/$r" HEAD)
        new=$(sha "$copy/$r" HEAD)
        git -C "$here/$r" fetch -q "$copy/$r" "$branch" || die "$n: fetch failed"
        has "$here/$r" "$old" "$new" || die "$n of $here has commits the copy lacks: run update, then the tests"
        [[ $r == . || $(git -C "$copy" rev-parse "HEAD:$r") == "$new" ]] ||
            die "kbool of the copy does not name $r's last commit ${new:0:7}: commit the bump first"
        while IFS= read -r -d '' f; do
            [[ -z $(git -C "$here/$r" status --porcelain --ignore-submodules=all -- "$f") ]] ||
                die "$n: $f is changed in $here and not committed"
        done < <(git -C "$here/$r" diff --name-only --no-renames -z "$old" "$new")
        to[$n]=$new
    done
    for r in "${ALL[@]}"; do
        n=$(label "$r")
        old=$(sha "$here/$r" HEAD)
        if [[ $old == "${to[$n]}" ]]; then
            printf '%-7s nothing new\n' "$n"
            continue
        fi
        git -C "$here/$r" merge -q --ff-only "${to[$n]}" >/dev/null ||
            die "$n did not take ${to[$n]:0:7}; what is printed above has landed"
        printf '%-7s %s -> %s\n' "$n" "${old:0:7}" "${to[$n]:0:7}"
    done
    printf 'landed in %s (not pushed)\n' "$here"
}

case $cmd in
    make) make_copy ;;
    update) update_copy ;;
    land) land_copy ;;
    *) usage ;;
esac
