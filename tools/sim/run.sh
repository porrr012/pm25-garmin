#!/bin/zsh
# Runs a .prg in the simulator (starting the simulator if needed), waits, and
# saves its println output.
#   tools/sim/run.sh fr170m [PRG] [SECONDS]
# PRG defaults to bin/sim/<device>.prg; output goes to bin/sim/<prg name>.log.
source "$(dirname "$0")/common.sh"
dev=${1:?device}
prg=${2:-$OUT/$dev.prg}
wait=${3:-14}
if ! pgrep -f "ConnectIQ.app" >/dev/null; then
  ("$SDK/connectiq" &) ; sleep 6
fi
pkill -f monkeydo; sleep 1
"$SDK/monkeydo" "$prg" "$dev" > "$OUT/$(basename "$prg" .prg).log" 2>&1 &
sleep "$wait"
cat "$OUT/$(basename "$prg" .prg).log"
