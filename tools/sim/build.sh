#!/bin/zsh
# Builds a debug .prg for one watch.
#   tools/sim/build.sh fr170m            -> bin/sim/fr170m.prg (from the project)
#   tools/sim/build.sh vivoactive5 DIR   -> builds the project copy in DIR instead
# Prints BUILD SUCCESSFUL or the errors.
source "$(dirname "$0")/common.sh"
dev=${1:?device: fr170m or vivoactive5}
src=${2:-$ROOT}
name=${3:-$dev}
(cd "$src" && "$SDK/monkeyc" -f monkey.jungle -d "$dev" -y "$KEY" -o "$OUT/$name.prg" 2>&1 | grep -v "^WARNING")
