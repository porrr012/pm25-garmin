#!/bin/zsh
# Switches what the simulator opens: the app's pages or its glance.
#   tools/sim/mode.sh normal | glance
case ${1:?normal or glance} in
  normal) item="Launch in Normal Mode" ;;
  glance) item="Launch in Glance Mode" ;;
  *) echo "normal or glance" >&2; exit 1 ;;
esac
osascript -e "tell application \"System Events\" to tell (first process whose name contains \"simulator\")
 set frontmost to true
 delay 0.5
 click menu item \"$item\" of menu 1 of menu item \"Glance Launch Mode\" of menu 1 of menu bar item \"Settings\" of menu bar 1
end tell" >/dev/null
