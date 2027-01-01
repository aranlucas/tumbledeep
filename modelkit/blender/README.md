# Tumbledeep characters

Use Blender 5.3.1 and Godot 4.8. Run these commands from the repository root. Set `BLENDER` to the executable if Blender is installed outside the default macOS location.

```sh
modelkit/blender/run.sh
# To regenerate only selected characters
modelkit/blender/run.sh mage ranger
# Optional editable overview of the current exports
"${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}" --background --factory-startup --python-exit-code 1 --python modelkit/blender/lineup.py
```

Edit `build.py` to change the meshes, pixel stamps, palette or joint animation. It builds Blender mesh data, writes GLBs and regenerates `game/characters/heights.gd`. Godot extracts each embedded paint atlas during import. Keep the PNGs, import settings and UIDs with the assets. Regenerating `lineup.blend` overwrites manual edits to the overview.

Models face +Z and stand on Y = 0. Use `CharacterModel.create(kind, tint)`, then call `pose` at 15 Hz with normalized state progress and speed, and dt in seconds. The hero combo uses attack0 through attack2. The hero attack2 state selects secondary.

```sh
godot --headless --path game --script res://characters/verify_models.gd
godot --path game --resolution 1920x1080 characters/gallery.tscn -- --capture
godot --path game --resolution 1920x1080 characters/gallery.tscn -- --stress
```

Capture saves 3× nearest-neighbor sheets under `.playtest/godot-models/`. The first eight directions start at +Z. The second set adds 22.5°. Boss sheets split each set across two images. Omit the flags for live playback. Stress measures four heroes and fourteen foes over five seconds after warmup.

Add `--new` after `--capture` for just the Frozen Larder and Clockwork Deep sheets. The new foe sheet shows idle, move, windup, three points in the attack, held and stun. Boss pose sheets show idle, move, windup and attack, then windup2, attack2, skill and stun.

Add `--crossroads` after `--capture` for the Bard in four seat colours, the barkeep and alternative-floor cast. Their special poses use `skill` for the power chord, captive lift, inflation, face cover, shell retreat and mirror summon. The simulation owns projectiles and any captured hero.
