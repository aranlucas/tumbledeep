<img src="game/icon.svg" width="64" height="64" alt="">

# Tumbledeep

A couch co-op dungeon romp for 1 to 4 players on one screen, inspired by *Rogue Heroes: Ruins of Tasos*. Everything is throwable, including your friends. Five floors a run out of seven, five boss fights, about 15 minutes. The road forks twice, and the party votes with its feet.

![The Knight throws the Ranger across a pit to stand on a switch](docs/media/throw.gif)

**[Watch the 67-second trailer, with sound](docs/media/trailer.mp4)**

| | |
|---|---|
| ![Title screen with the controls](docs/media/title.png) | ![The village, with its six shops built](docs/media/village.png) |
| ![Four heroes brawling in the Mossy Cellar](docs/media/cellar.png) | ![Bombugs exploding around Mother Morel](docs/media/mushrooms.png) |
| ![The Slime King's shockwave](docs/media/slime-king.gif) | ![The Hungry Titan being fed bombs](docs/media/titan.gif) |
| ![Snowmen and penguins on the ice of the Frozen Larder](docs/media/larder.png) | ![Big Chill, the yeti, charging and throwing snow](docs/media/big-chill.gif) |
| ![Spinning clockwork soldiers between the belts of the Clockwork Deep](docs/media/clockwork.png) | ![Tick tries to wind Tock back up and is stopped by a heavy hit](docs/media/twins.gif) |
| ![Two sets of stairs with signs: Spore Garden or Tidal Grotto](docs/media/crossroads.png) | ![A wave sweeps the Tidal Grotto while heroes shelter behind rocks](docs/media/tide.gif) |
| ![Ghosts and candles in the Moonlit Manor](docs/media/manor.png) | ![Lady Looking-Glass splits into three, and only one of them is real](docs/media/which-witch.gif) |
| ![Barrels ride the wave into their docks](docs/media/drydock.gif) | ![Archers taking aim over lava](docs/media/brawl.gif) |
| ![Throwing chickens home across a pit](docs/media/chickens.gif) | |

All of this footage is computer players using the same buttons people do. Made with Godot 4.8.

## Play

```sh
godot --headless --path game --import   # once, after downloading
godot --path game
```

Press Attack to join. Two people can share a keyboard, and every connected controller is another seat.

| | Move | Attack | Skill | Dodge | Grab / throw |
|---|---|---|---|---|---|
| Left keys | WASD | F | R | Space | G |
| Right keys | Arrows | . | L | , | / |
| Controller | Stick | X | Y | A | B |

Esc or Start opens the menu: CPU buddies, leaving, volume, full screen.

## Work on it

- `game/sim` is the whole game with no drawing in it. Every tuning number is in `game/sim/data.gd`, every room in `game/sim/rooms.gd`.
- `game/view`, `game/ui` and `game/audio` draw and play what the simulation reports.
- `game/tests/playtest.sh runs=2 skill=0.6` has bots play full runs at every party size and prints win rates, times and stalls. Add `fork=1` for the Grotto and the Manor, and `trouble=5 upgrades=3` for the hardest setting.
- `godot --headless --path game -s tests/unstick.gd` checks nobody can be trapped inside a wall, `tests/relics.gd` that people joining or leaving never block the stairs, `tests/grab.gd` that Grab picks objects before friends, `tests/party.gd` that people leaving take their skulls and relics with them, `tests/menu.gd` that closing the menu does not also make a hero act, and `tests/forks.gd` that every party can settle on a road and every mirror works.
- `game/tests/shots.sh NAME bots=4 floor=2 room=boss every=0.5 secs=20` saves screenshots to `.playtest/NAME`.
- `godot --path game --fixed-fps 60 --write-movie OUT/f.png --quit-after 1800 -- bots=4 floor=2 room=boss seed=13` records 30 seconds of play as frames plus sound. `OUT` must be a full path to a folder that exists.
- `modelkit/blender` and `modelkit/props` are Blender scripts that build every character, building and prop. Each has its own instructions.
- `game/pixel` turns the 3D scene into pixel art: outlines, one 64-colour palette, and hand-drawn-style room tiles. After a palette change, run `godot --headless --path game -s pixel/bake_table.gd`.
- `bun tools/make_audio.ts` regenerates all sound and music.
- The design is in [docs/DESIGN.md](docs/DESIGN.md).

## License

MIT, see [LICENSE](LICENSE). The fonts are not covered by it: Press Start 2P and Silkscreen keep their own licences, in `game/ui/fonts`. The palette is Resurrect 64 by Kerrie Lake.
