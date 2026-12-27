#!/bin/zsh
# Captures the simulator window to a PNG. Retries while Stage Manager shows the
# window shrunk (narrower than 800 px). Needs the screen unlocked.
#   tools/sim/shot.sh out.png
dir=$(dirname "$0")
out=${1:?output png}
for i in 1 2 3 4 5 6; do
  read id wd ht <<< "$(swift "$dir/winid.swift" | sort -k2 -n | tail -1)"
  [ -n "$id" ] && screencapture -x -o -l $id "$out"
  W=$(sips -g pixelWidth "$out" 2>/dev/null | awk '/pixelWidth/{print $2}')
  [ -n "$W" ] && [ "$W" -gt 800 ] && exit 0
  osascript -e 'tell application "System Events" to set frontmost of (first process whose name contains "simulator") to true' >/dev/null 2>&1
  sleep 1
done
echo "capture failed (is the screen locked?)" >&2
exit 1
