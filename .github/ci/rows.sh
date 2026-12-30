#!/bin/sh
# .github/ci/rows.sh -- the rows of ci.yml's matrix, and which of them a run gets
# (POSIX sh; ci.yml's job `rows`). Reads GATE_ROWS (the manual run's `rows` input;
# push, pull_request and workflow_call leave it empty) and prints, for
# GITHUB_OUTPUT, one line per platform with the matrix entries as JSON:
#   linux=[{"name":"debian 13","slug":"debian-13","image":"debian:13"}]
#   macos=[]            (no row of this platform: its job is skipped)
#   freebsd=... windows=...
#
# GATE_ROWS: words split on spaces and commas, any mix of
#   <platform>-<slug>   one row (linux-debian-13, macos-bsd, windows-git-bash: the
#                       name of the row's artifact without `gate-`)
#   linux | macos | freebsd | windows    every row of the platform
#   quick               the five rows of QUICK below: a check between two commits
#   all, or nothing     every row
# An unknown word: exit 2, a message with every name on stderr, nothing on stdout.
# So a typing error is a red run, not a green one that tested nothing.
#
# Any word but `all` makes the run a PARTIAL gate (verdict.sh and the job names say
# so): never the gate that closes a phase.
#
#     sh .github/ci/rows.sh                       # by hand: every row
#     GATE_ROWS='quick freebsd' sh .github/ci/rows.sh
set -uf

# the oldest and a current bash on Linux (musl and glibc), Apple's tools, and the two
# Windows runtimes people use
QUICK='linux-debian-13 linux-alpine-51 macos-bsd windows-git-bash windows-msys2'

# platform|slug|name|key=value|...
# The names are the required checks of the branch rules ("linux (debian 13)"): renaming
# a row or adding one means changing the rules on GitHub too.
# No `"`, `\` or `|` in a value: they go into the JSON as they are.
# freebsd-gnu: clean + the GNU list of provision/pkg.sh.
TABLE='linux|ubuntu-host|ubuntu host, system bash|image=
linux|alpine-51|alpine, bash 5.1|image=bash:5.1.16-alpine3.22
linux|alpine-52|alpine, bash 5.2|image=bash:5.2.37-alpine3.22
linux|alpine-53|alpine, bash 5.3|image=bash:5.3.20-alpine3.24
linux|debian-13|debian 13|image=debian:13
linux|ubuntu-2204|ubuntu 22.04|image=ubuntu:22.04
linux|ubuntu-2404|ubuntu 24.04|image=ubuntu:24.04
linux|fedora-44|fedora 44|image=fedora:44
macos|bsd|bsd tools, brew bash|brew=bash|gnubin=no
macos|gnu|gnu tools, brew bash|brew=bash coreutils gnu-sed gawk findutils grep diffutils netcat socat gnu-tar sevenzip xz zstd|gnubin=yes
freebsd|clean|clean, pkg bash|pkgs=bash git curl perl5
freebsd|gnu|gnu, pkg bash|pkgs=bash git curl perl5 coreutils gsed gawk findutils gnugrep diffutils netcat socat gtar 7-zip
windows|git-bash|git-bash
windows|msys2|msys2
windows|cygwin|cygwin'

nl='
'
# every row's name, space separated, a space at both ends
names=' '
IFS=$nl
for row in $TABLE; do
    rest=${row#*|}
    names="$names${row%%|*}-${rest%%|*} "
done

# want: the chosen names, a space at both ends
want=' '
IFS=' ,'
for w in ${GATE_ROWS:-}; do
    case $w in
        '') continue ;;
        all) want="$want$names" ;;
        quick) want="$want$QUICK " ;;
        linux | macos | freebsd | windows)
            for n in $names; do
                case $n in "$w"-*) want="$want$n " ;; esac
            done ;;
        *)
            case $names in
                *" $w "*) want="$want$w " ;;
                *)
                    echo "rows.sh: no row '$w'. Rows: quick (= $QUICK), linux, macos, freebsd, windows, or one of:$names" >&2
                    exit 2 ;;
            esac ;;
    esac
done
[ "$want" != ' ' ] || want=$names

linux='' macos='' freebsd='' windows=''
IFS=$nl
for row in $TABLE; do
    platform=${row%%|*}
    rest=${row#*|}
    slug=${rest%%|*}
    case $want in *" $platform-$slug "*) ;; *) continue ;; esac
    rest=${rest#*|}
    json="{\"name\":\"${rest%%|*}\",\"slug\":\"$slug\""
    while :; do
        case $rest in *'|'*) rest=${rest#*|} ;; *) break ;; esac
        kv=${rest%%|*}
        json="$json,\"${kv%%=*}\":\"${kv#*=}\""
    done
    json="$json}"
    case $platform in
        linux) linux="$linux${linux:+,}$json" ;;
        macos) macos="$macos${macos:+,}$json" ;;
        freebsd) freebsd="$freebsd${freebsd:+,}$json" ;;
        windows) windows="$windows${windows:+,}$json" ;;
    esac
done
printf '%s\n' "linux=[$linux]" "macos=[$macos]" "freebsd=[$freebsd]" "windows=[$windows]"
