#!/bin/sh
set -e
cd "$(dirname "$0")"
"${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}" --background --factory-startup --python-exit-code 1 --python build.py -- "$@"
cd ../../game
mkdir -p ../.playtest/godot-models
godot --headless --import > ../.playtest/godot-models/import.log 2>&1
if grep -E "ERROR:.*characters/" ../.playtest/godot-models/import.log; then exit 1; fi
