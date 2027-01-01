#!/bin/sh
# .github/ci/sshtools.sh [-m] [-u USER] -- ssh and sshd of a CI row, for kcl/tremote.
# Prints which there are. The tests start an sshd of their own on 127.0.0.1 as the
# ordinary user; where there is none they skip, so a row that must have one says so:
#   -m       both must be there: one missing is exit 5
#   -u USER  (root, a container that is thrown away) USER made, with a password, and an
#            sshd of root's on 127.0.0.1:42090 that lets USER in by password: only root's
#            can check one. Its host key's public half: /etc/ssh/kt_host.pub
# KT_SSHD   the sshd program, when it is not in the usual places
set -u

must='' user=''
while [ $# -gt 0 ]; do
    case $1 in
        -m) must=1 ;;
        -u) user=${2-}; shift ;;
        *) echo "sshtools: unknown word: $1"; exit 2 ;;
    esac
    shift
done

rc=0
if p=$(command -v ssh 2>/dev/null); then echo "sshtools: ssh = $p: $("$p" -V 2>&1 </dev/null | head -n 1)"
else echo "sshtools: ssh: none"; rc=5; fi
d=${KT_SSHD-}
if [ -z "$d" ]; then
    for p in /usr/sbin/sshd /usr/bin/sshd /sbin/sshd /usr/local/sbin/sshd; do
        if [ -x "$p" ]; then d=$p; break; fi
    done
fi
if [ -n "$d" ] && [ -x "$d" ]; then echo "sshtools: sshd = $d"
else echo "sshtools: sshd: none"; rc=5; fi
if [ "$rc" != 0 ]; then
    if [ -n "$must" ]; then echo "sshtools: this row must have ssh and sshd"; exit "$rc"; fi
    exit 0
fi

if [ -n "$user" ]; then
    useradd -m -s /bin/sh "$user" || exit 5
    echo "$user:kt pass %&\"^word" | chpasswd || exit 5
    mkdir -p /run/sshd /etc/ssh || exit 5
    ssh-keygen -q -t ed25519 -N '' -C kt -f /etc/ssh/kt_host || exit 5
    cat > /etc/ssh/kt_sshd_config <<C || exit 5
Port 42090
ListenAddress 127.0.0.1
HostKey /etc/ssh/kt_host
PidFile /run/sshd/kt.pid
AllowUsers $user
PasswordAuthentication yes
KbdInteractiveAuthentication no
PubkeyAuthentication no
UsePAM no
C
    "$d" -f /etc/ssh/kt_sshd_config -E /run/sshd/kt.log || { cat /run/sshd/kt.log; exit 5; }
    echo "sshtools: an sshd with passwords for $user on 127.0.0.1:42090"
fi
exit 0
