#!/bin/zsh
# Makes a throwaway copy of the project for a test build, so test-only edits
# (forced values, println lines, a different first page) never touch the
# real source.
#   DIR=$(tools/sim/copy.sh)   then edit files in $DIR, then
#   tools/sim/build.sh fr170m "$DIR" test_fr170m
source "$(dirname "$0")/common.sh"
dir="$OUT/copy"
rm -rf "$dir"; mkdir -p "$dir"
cp -R "$ROOT/source" "$ROOT"/resources* "$ROOT/monkey.jungle" "$ROOT/manifest.xml" "$dir/"
echo "$dir"
