#!/bin/zsh
# Captures the simulator window to a PNG. Retries while Stage Manager shows the
# window shrunk (under 500 points wide). The image is 2x on a Retina display and
# 1x otherwise. Needs the screen unlocked.
#   tools/sim/shot.sh out.png
dir=$(dirname "$0")
out=${1:?output png}
for i in 1 2 3 4 5 6; do
  read id wd ht <<< "$(swift "$dir/winid.swift" | sort -k2 -n | tail -1)"
  if [ -n "$id" ] && [ "${wd%.*}" -ge 500 ]; then
    screencapture -x -o -l $id "$out" && exit 0
  fi
  osascript -e 'tell application "System Events" to set frontmost of (first process whose name contains "simulator") to true' >/dev/null 2>&1
  sleep 1
done
echo "capture failed (is the screen locked?)" >&2
exit 1
