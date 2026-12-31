#!/bin/sh
# Every party size at once, two processes each. Usage: game/tests/playtest.sh runs=4 skill=0.6 upgrades=0 team=1   (runs is per process)
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d)
for n in 1 2 3 4; do for s in 1 2; do godot --headless --path . -s tests/playtest.gd -- seed=$s "$@" players=$n > "$D/$n$s" 2>&1 & done; done
wait
for f in "$D"/*; do grep -vE '^$|^Godot Engine' "$f" | head -${LINES_EACH:-9}; done
rm -r "$D"
