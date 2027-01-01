# Tumbledeep environment models

Run from the repository root with Blender 5.3 and Godot 4.8.

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --python-exit-code 1 --python modelkit/props/build.py
godot --headless --path game --import
godot --path game res://props/gallery.tscn -- --capture
```

The Blender script starts with an empty scene, paints a nearest-filtered atlas from the game's Resurrect 64 palette and generates the geometry in `game/props/enamel.glb`. Godot extracts the embedded atlas to `game/props/enamel_Enamel.png`. Keep both assets and their import settings. Open the GLB in Blender to inspect the meshes. Edit the generator to make changes that survive a rebuild.

Coordinates in the script use 24 units per tile with Y up and positive Z toward the player. The exporter converts to Blender axes. `start(kind)` starts a model and `part(id)` starts an independently animated mesh in its local pivot space. The Godot loader splits object names at `__`, reuses the meshes and assigns a shared toon material per glow level.

The gallery writes 3× nearest-neighbour captures to `.playtest/godot-props/`. Omit `--capture` to cycle through animated pages. Village rows show levels 0 through 3. The doors page pairs each gate with its matching frame at the same origin and shows the two frames separately. Only the gate should sink when opening.

Additional placement kinds are `pine`, `blossom`, `barrel`, `crate`, `banner`, `lantern` and `glowcap`. The broadleaf variant remains `tree`. Use `gate` or `gate_boss` with `doorframe`, and append `_side` to both kinds for the longer Z-facing passage.

The Frozen Larder and Clockwork Deep sheets (`larder.png` and `clockwork.png`) show each prop at 1× and 2× model scale. The `finds.png` sheet shows the six new relics and two projectiles at gameplay scale. Capture mode prints the unscaled `PropModel.height` values, including the fixed gameplay heights for relics and projectiles.
