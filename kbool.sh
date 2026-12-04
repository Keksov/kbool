#!/usr/bin/env bash
# kbool.sh — the kbool startup file (kklass/USES_PLAN.md U1, U2, U4, P1, P3).
#
#     source /path/to/kbool/kbool.sh        # or `source kbool.sh` through $PATH (U3)
#
# Loads the system units — kuse (the unit loader: kk.unit, kk.uses, kk.defined)
# and klib, kerr, kvar, kcfg — and registers them, so `kk.uses klib` is a no-op.
# Everything else is an ordinary unit: `kk.uses kklass`, `kk.uses tlist`.
# A unit's first header line sources this file when kbool is not loaded yet
# (U27), so `source some/unit.sh` in a bare shell works too.
#
# The kbool root is this file's own folder, taken lexically from BASH_SOURCE (no
# cd, no fork) and exported as KBOOL_HOME (P1: a unit outside the tree finds
# kbool.sh through it). KBOOL_HOME means only that (U38): a preset value naming
# another folder is overwritten with one WARNING. The system search path for
# `kk.uses NAME` is $KBOOL_HOME/kkore, $KBOOL_HOME/kklass and every folder of
# $KBOOL_HOME/kcl (U4).
#
# Then the configuration is read (U1b, kuse.sh "Configuration"): the system
# (/etc/kbool/config, else $ProgramData/kbool/config), user (~/.kbool/config,
# else $USERPROFILE/.kbool/config) and $KBOOL_CONFIG levels; no config at all
# means the built-in defaults (U4). kk.project adds the project level later.
#
# rc 0 = loaded (or already loaded); rc != 0 on EVERY failure path (P3) — a
# missing or failing kkore module, a KBOOL_CONFIG naming no file, an unreadable
# config — with the registry emptied and KBOOL_HOME restored, so the loader
# guard stays off and a later source can try again.

# The loader guard (C3): non-empty __KK_UNITS (an assoc with the sentinel [kbool]).
# A source of ANOTHER copy of kbool.sh while one is loaded is a no-op with one
# WARNING (the registry, KBOOL_HOME and the search paths stay the first copy's).
# __KK_BASH_OK first: on a bash below the floor it is unset, so the 4.4 ${…@a} never expands.
if [ "${__KK_BASH_OK-}" = 1 ] && [[ ${__KK_UNITS[@]@a} == A* ]]; then
    if [[ ${__KK_UNITS[kbool]-} != "${BASH_SOURCE[0]}" && ! ${__KK_UNITS[kbool]-} -ef ${BASH_SOURCE[0]} \
          && ${VERBOSE_KKLASS:-} != quiet ]]; then
        printf 'kbool: WARNING: %s is ignored: kbool is already loaded from %s\n' \
            "${BASH_SOURCE[0]}" "${__KK_UNITS[kbool]-?}" >&2
    fi
    return 0
fi

# The bash guard: POSIX syntax only, so it runs (and refuses) under any sh
# and any old bash before a line of newer syntax is reached. The floor is
# __KK_BASH_MIN (major.minor); every later command may assume it. A passed
# check sets __KK_BASH_OK; the loader guard above tests it first, so a re-source
# of a loaded kbool never reaches (or parses) this block.
if [ -z "${BASH_VERSION-}" ]; then
    echo "kbool: bash is required (this shell is not bash)" >&2
    return 2 2>/dev/null || exit 2
fi
case :${SHELLOPTS-}: in
    *:posix:*)
        echo "kbool: bash in POSIX mode (sh, --posix, POSIXLY_CORRECT) is not supported; run it as bash" >&2
        return 2 2>/dev/null || exit 2 ;;
esac
__KK_BASH_MIN=5.1
if [ "${BASH_VERSINFO[0]}" -lt "${__KK_BASH_MIN%.*}" ] || {
       [ "${BASH_VERSINFO[0]}" -eq "${__KK_BASH_MIN%.*}" ] &&
       [ "${BASH_VERSINFO[1]}" -lt "${__KK_BASH_MIN#*.}" ]; }; then
    echo "kbool: bash >= $__KK_BASH_MIN is required, this is $BASH_VERSION ($BASH)" >&2
    echo "kbool: on macOS install a current bash (brew install bash) and run scripts with it" >&2
    return 2 2>/dev/null || exit 2
fi
__KK_BASH_OK=1

# The kbool release (kklass/docs/dev/archive/IMAGE_PLAN.md §7.6): the newest `## X.Y.Z`
# heading of CHANGELOG.md, bumped with it (CONTRIBUTING.md "Releasing"; a kkore
# test compares the two). Not exported: a child shell sources kbool.sh itself.
# A preset exported or integer KBOOL_VERSION (or `set -a`) is turned back into a
# plain string; a READONLY preset is not supported (bash refuses the assignment,
# and under `set -e` that ends the shell).
declare -g +x +i KBOOL_VERSION=0.1.1
export -n KBOOL_VERSION

# Executed instead of sourced? Exact: a function called from a SOURCED file's top
# level sees FUNCNAME[1] == source (also for `bash -c 'source "$0"' kbool.sh`);
# called from an executed script's top level it sees `main`.
kk._kbool_sourced() { [[ ${FUNCNAME[1]-} == source ]]; }
if ! kk._kbool_sourced; then
    unset -f kk._kbool_sourced
    printf 'kbool: error: kbool.sh must be sourced, not executed (source %s)\n' "$0" >&2
    exit 2
fi
unset -f kk._kbool_sourced

# The work runs in a function: it gets locals and its own (empty) positional
# parameters — a plain `set --` here would clear the CALLER's, and kerr.sh must
# not see a caller's `set_trap` (C10).
kk._kbool_boot() {
    local __kk_src=$1 __kk_root __kk_n __kk_m __kk_f __kk_rc=0 \
          __kk_hs=${KBOOL_HOME+1} __kk_hv=${KBOOL_HOME-} \
          __kk_ds=${KK_UNIT_DIR+1} __kk_dv=${KK_UNIT_DIR-}
    set --
    case $__kk_src in
        */*|*\\*)
            __kk_root=${__kk_src%[/\\]*}
            if [[ -z $__kk_root ]]; then __kk_root=/; fi
            ;;
        *) __kk_root=. ;;
    esac
    if [[ $__kk_root == . ]]; then
        __kk_root=$PWD
    elif [[ $__kk_root != /* && $__kk_root != [A-Za-z]:* ]]; then
        __kk_root=$PWD/$__kk_root
    fi

    # 1. the loader itself, by plain source (it cannot carry a unit header)
    if [[ ! -f $__kk_root/kkore/kuse.sh ]]; then
        printf 'kbool: error: the unit loader %s is missing\n' "$__kk_root/kkore/kuse.sh" >&2
        return 2
    fi
    source "$__kk_root/kkore/kuse.sh" || {
        __kk_rc=$?
        printf 'kbool: error: loading %s failed (rc=%s)\n' "$__kk_root/kkore/kuse.sh" "$__kk_rc" >&2
        return "$__kk_rc"
    }
    if ! declare -F kk.unit kk.uses kk._unit_reset kk._unit_register kk._unit_lexnorm kk._ns_declare \
            kk._cfg_boot >/dev/null; then
        printf 'kbool: error: %s does not define the unit loader\n' "$__kk_root/kkore/kuse.sh" >&2
        return 2
    fi

    # 2. KBOOL_HOME: the lexically normalised root when it is the same folder
    kk._unit_lexnorm "$__kk_root"
    if [[ $__kk_n != "$__kk_root" && $__kk_n/kbool.sh -ef $__kk_src ]]; then
        __kk_root=$__kk_n
    fi
    export KBOOL_HOME=$__kk_root

    # 3. the registry: the sentinel first — from here on the guard holds, so a
    #    system unit's own header line 1 (U3) does not re-enter this file.
    #    __KK_LOADED (a one-element ASSOC) marks the registry as THIS shell's: a
    #    child bash may inherit the loader FUNCTIONS (`set -a` exports them too,
    #    and `bash -c` may exec the child in the parent's PID, so $$ proves
    #    nothing) but never an array. Every entry point checks it with
    #    `${__KK_LOADED[@]@a} == A` (set -u safe, O(1)) BEFORE it subscripts a
    #    registry table by a non-literal key — on a non-assoc table that key would
    #    be evaluated as ARITHMETIC (a path `d[$(cmd)]` would run cmd; R14).
    kk._unit_reset
    __KK_UNITS[kbool]=$__kk_root/kbool.sh
    __KK_UNIT_SYS[kbool]=1
    declare -gA __KK_LOADED=([on]=1)
    # U43: the files on the stack now (the script that loads kbool, the unit
    # whose header bootstraps it) — a RELATIVE spelling is later resolved against
    # this PWD, even after the script cd's
    for __kk_f in "${BASH_SOURCE[@]}"; do
        case $__kk_f in
            ''|main|environment|/*|[A-Za-z]:*) ;;
            *) __KK_FILE_PWD[$__kk_f]=$PWD ;;
        esac
    done
    __KK_UNIT_SYSPATH=("$__kk_root/kkore" "$__kk_root/kklass" "$__kk_root/kcl/*")
    kk._unit_register kuse "$__kk_root/kkore/kuse.sh"

    # 4. the system units (U1). Since uses U3 klib, kerr, kvar and kcfg carry the
    #    two unit header lines: line 1 passes (the guard holds from step 3), line
    #    2 `kk.unit NAME` registers the unit while it loads (and sets KK_UNIT_DIR,
    #    restored below); a header error makes the source return 2.
    #    kk._unit_register then marks it complete and a system unit (a module
    #    without a header would be registered here alone). After each one, one
    #    function it must define: a module that returns 0 having defined nothing
    #    fails the boot (C2).
    for __kk_m in klib:kk.isInt kerr:ke.setTrap kvar:kv.framePush kcfg:kc.alias; do
        __kk_n=${__kk_m#*:}
        __kk_m=${__kk_m%%:*}
        __kk_f=$__kk_root/kkore/$__kk_m.sh
        if [[ ! -f $__kk_f ]]; then
            printf 'kbool: error: system unit %s is missing (%s)\n' "$__kk_m" "$__kk_f" >&2
            __kk_rc=2
            break
        fi
        source "$__kk_f" || __kk_rc=$?
        if (( __kk_rc != 0 )); then
            printf 'kbool: error: loading system unit %s failed (rc=%s, %s)\n' "$__kk_m" "$__kk_rc" "$__kk_f" >&2
            break
        fi
        if ! declare -F "$__kk_n" >/dev/null; then
            printf 'kbool: error: system unit %s did not define %s (%s; a stale re-source guard variable?)\n' \
                "$__kk_m" "$__kk_n" "$__kk_f" >&2
            __kk_rc=2
            break
        fi
        kk._unit_register "$__kk_m" "$__kk_f"
    done
    # the kkore function namespaces (uses U2b, U40): kklass refuses a class or an
    # instance named like one (kuse.sh "Declared namespaces"); and every system
    # unit's own name, as kk.unit declares it for any unit — kuse has no header,
    # and klib's own kk.unit runs before kk._is_ident exists (uses U3)
    if (( __kk_rc == 0 )); then
        for __kk_m in kuse klib kerr kvar kcfg; do
            kk._ns_declare "$__kk_m" "$__kk_m" "$__kk_root/kkore/$__kk_m.sh"
        done
        kk._ns_declare kk kuse "$__kk_root/kkore/kuse.sh"
        kk._ns_declare kl klib "$__kk_root/kkore/klib.sh"
        kk._ns_declare ke kerr "$__kk_root/kkore/kerr.sh"
        kk._ns_declare kv kvar "$__kk_root/kkore/kvar.sh"
        kk._ns_declare kc kcfg "$__kk_root/kkore/kcfg.sh"
    fi
    # the system units are not "used units" in the kk.project sense (U37), though
    # kk.unit registered them through their headers (U3)
    __KK_UNIT_USED=""
    # their headers set KK_UNIT_DIR: the caller's value (or none) comes back
    if [[ -n $__kk_ds ]]; then KK_UNIT_DIR=$__kk_dv; else unset KK_UNIT_DIR; fi
    # 5. the configuration (U1b): system, user and KBOOL_CONFIG levels; a
    #    KBOOL_CONFIG naming no file or an unreadable config fails the load (P3)
    if (( __kk_rc == 0 )); then
        kk._cfg_boot || __kk_rc=$?
    fi
    if (( __kk_rc != 0 )); then
        kk._unit_reset
        if [[ -n $__kk_hs ]]; then
            KBOOL_HOME=$__kk_hv
        else
            unset KBOOL_HOME
        fi
        return "$__kk_rc"
    fi
    __KK_UNIT_DONE[kbool]=1
    # U38: KBOOL_HOME is where THIS kbool lives; a preset naming another folder
    # is overwritten with one WARNING (the config chain head is KBOOL_CONFIG)
    if [[ -n $__kk_hv && $__kk_hv != "$__kk_root" && ! $__kk_hv -ef $__kk_root ]]; then
        kk._unit_warn "KBOOL_HOME=$__kk_hv is ignored: kbool is loaded from $__kk_root"
    fi
    return 0
}

# __kk_unit_rc carries the rc past the cleanup (no file-scope `set --`: it would
# clear the caller's positional parameters).
kk._kbool_boot "${BASH_SOURCE[0]}" || {
    __kk_unit_rc=$?
    unset -f kk._kbool_boot
    return "$__kk_unit_rc"
}
unset -f kk._kbool_boot
return 0
