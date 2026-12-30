# bash linux2.sh KBOOL_DIR DIR/tjob.sh   (bash 5.1 on Linux)
export KBOOL_IMAGE=off
source "$1/kbool.sh"; source "$2" || exit
echo "bash $BASH_VERSION NG=$__TJ_NG"
spin() { local e=$(( ${EPOCHREALTIME/./} + $1 )); while (( ${EPOCHREALTIME/./} < e )); do :; done; }
cnt() { SG=0; trap '__TJ_WK=1; SG=$((SG+1))' USR1; }
tjob.new; tjob._wdon
cnt; tjob.guard 0.05; spin 4500000; echo "1 an open guard: USR1 $SG"
cnt; tjob.guard 0.05; ( tjob._tell ); spin 4500000; echo "2 the same, the tool's own p after it: USR1 $SG"
tjob._wd 'p 0'; tjob.end
drv() { while tjob.isRunning; do tjob.poll 0; done; tjob.guard 0.05; }
tjob.new; tjob.onWait drv; tjob.add true; tjob.run
r=0; sleep 4 & wait $! || r=$?; echo "3 the caller's wait after such a run: rc $r"; tjob.end
# a healthy timed read under a storm of USR1: no byte may be lost
trap 'U=$((U+1))' USR1; U=0 got='' want='' me=$BASHPID
for i in {100..399}; do want+=$i; done
exec {k}< <(for i in {100..399}; do printf %s "$i"; sleep 0.01; done)
( while kill -USR1 $me 2>/dev/null; do sleep 0.003; done ) & s=$!
while :; do c='' r=0; IFS= read -r -n1 -d '' -t 0.02 -u $k c || r=$?; got+=$c; if (( r && r <= 128 )); then break; fi; done
kill $s; wait $s 2>/dev/null
if [[ $got == "$want" ]]; then echo "4 bytes kept (USR1 $U)"; else echo "4 BYTES LOST: ${#got} of ${#want} (USR1 $U)"; fi
trap - USR1
