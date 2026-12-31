#!/bin/sh
# Windowed run that saves screenshots to .playtest/NAME. Usage: game/tests/shots.sh NAME bots=4 floor=2 room=boss every=0.5 secs=20
G="$(cd "$(dirname "$0")/.." && pwd)"; O="$G/../.playtest"; n=$1; shift
mkdir -p "$O"; rm -rf "${O:?}/$n"
# Fail fast: a script that does not parse would leave an empty window open.
if godot --headless --path "$G" --quit-after 2 2>&1 | grep -E -A3 'SCRIPT ERROR|SHADER ERROR' | head -12 | grep .; then echo "$n: not started"; exit 1; fi
perl -e 'alarm 100; exec @ARGV' godot --path "$G" --resolution 1920x1080 -- shots="$O/$n" "$@" > "$O/$n.log" 2>&1
echo "$n: $(grep -cE 'SCRIPT ERROR|SHADER ERROR|Parse' "$O/$n.log") errors, $(grep fps "$O/$n.log")"
grep -A3 -E 'SCRIPT ERROR|SHADER ERROR' "$O/$n.log" | head -8
