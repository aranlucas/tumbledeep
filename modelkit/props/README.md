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

## Crossroads placement guide

The `grotto.png` and `manor.png` sheets show scenery at 1× and 2× and smaller props at gameplay size. `crossroads.png` shows the mirror pair, signs, bard projectile and relics. The last column of `village.png` shows the four tavern stages.

Use `mirror_a` for pink and `mirror_b` for teal. The generic `mirror` kind defaults to pink. Both lie on the floor with the long axis along Z. Building names follow the existing level suffix convention.

The table gives the unscaled mesh's X and Z extents before pose rotation, then the height returned by `PropModel` in world units. Shots and relics use fixed gameplay heights.

| Kind | Width × depth | Height |
|---|---:|---:|
| `coralfan` | 2.26 × 0.65 | 1.604 |
| `coraltube` | 1.62 × 1.03 | 1.344 |
| `palm` | 2.25 × 2.16 | 2.292 |
| `shipwreck` | 2.53 × 1.09 | 2.602 |
| `shell` | 0.82 × 0.68 | 0.543 |
| `starfish` | 0.87 × 0.83 | 0.208 |
| `driftwood` | 1.01 × 0.75 | 0.313 |
| `bubble` | 0.64 × 0.72 | 0.280 |
| `deadtree` | 2.56 × 1.06 | 2.696 |
| `gravestone` | 1.00 × 0.77 | 1.237 |
| `ironfence` | 2.04 × 0.33 | 1.667 |
| `bookcase` | 1.94 × 1.23 | 2.737 |
| `candles` | 0.83 × 0.79 | 1.167 |
| `rugcorner` | 1.00 × 1.21 | 0.077 |
| `bookpile` | 0.82 × 0.72 | 0.654 |
| `mirror_a` | 1.25 × 1.75 | 0.212 |
| `mirror_b` | 1.25 × 1.75 | 0.212 |
| `shard` | 0.33 × 0.83 | 0.280 |
| `tavern0` | 2.71 × 1.69 | 1.283 |
| `tavern1` | 2.15 × 1.94 | 1.957 |
| `tavern2` | 2.71 × 2.10 | 2.896 |
| `tavern3` | 3.17 × 2.27 | 3.354 |
| `noticeboard` | 1.79 × 0.95 | 1.634 |
| `signpost` | 1.08 × 0.62 | 1.193 |
| `note` | 0.62 × 0.74 | 0.280 |
| `relic_anchor` | 0.83 × 0.23 | 0.951 |
| `relic_lantern` | 0.62 × 0.46 | 0.951 |
| `relic_cookie` | 0.75 × 0.25 | 0.951 |
| `relic_mirror` | 0.56 × 0.24 | 0.951 |
| `relic_whistle` | 0.79 × 0.33 | 0.951 |
| `relic_snowglobe` | 0.75 × 0.44 | 0.951 |
