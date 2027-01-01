# Tumbledeep: design

An original couch co-op dungeon romp for 1–4 players on one screen, in the spirit of *Rogue Heroes: Ruins of Tasos*.

## What we take from Rogue Heroes (researched from reviews)
- Loop: town → shuffled Zelda-like dungeon → die or win → spend gems → town visibly grows. You keep gems on death.
- Floors of small handcrafted rooms in random order, each ending in a big boss.
- Attack-then-back-off stamina rhythm. Classes are outfits swapped in town.
- Shared gems, carry a fallen friend's skull to an altar, mischievous ghosts.
- Cosy SNES-era look, low stress, "comfort food".

## What reviewers disliked, and our answer
- Starting stamina too short → generous from the start.
- Too many weak upgrades/skill trees → six buildings, three levels, each clearly felt. No menus at all.
- Classes too alike → different basic attacks *and* skills, with cross-class combos.
- Clunky item switching → no inventory. Everything is one verb: **grab and throw**.
- Climb/stairs animation locks → the party moves rooms together, quickly.

## The co-op hook: everything is throwable, including your friends
Four buttons: **Attack, Skill, Dodge, Grab**.
Grab picks up pots, bomb plants, stunned bombugs, a fallen friend's skull, and *living friends*. Attack or Grab throws.
- A thrown friend is a cannonball: damages and knocks over enemies, crosses pits, and is briefly invulnerable. A held friend can still attack from on top; dodge hops off.
- A fallen friend drops a skull. Throw or carry it into the room's soul-fire altar to revive them. Meanwhile they are a ghost that can possess pots and fling them at enemies. Clearing the room revives everyone with 1 heart.
- The party shares one screen always (each room fits the screen). Doors: when anybody stands in an open door a short countdown starts and everybody goes; instant if all are there.
- Everything shared: gems, keys. No friendly fire damage, but bombs and throws bump friends.
- Drop in / out at any time. Puzzles and enemy counts scale to who is present; solo is completable.

## Classes
- Knight: 3-hit wide sword combo. Skill: leap slam, stuns in an area. Shatters frozen enemies.
- Ranger: arrows with aim assist, damage at range. Skill: a triple piercing volley. Arrows through fire become fire arrows.
- Mage: short-range spark bolts. Skill: frost burst which freezes in an area.
- Reaper: slow wide scythe. Skill: spinning hook that drags enemies to them (gather for friends).
- Bard: notes that skip from foe to foe. Skill: a power chord that stuns what is close and peps up friends: full stamina, quicker feet and hands. Six seconds to tune up again, so two Bards cannot stun a room for ever.

## Run
| Floor | What is new there | Boss |
|---|---|---|
| 1 Mossy Cellar | The basics | The Slime King |
| 2 Spore Garden | Bombugs to throw | Mother Morel, who calls in bombugs |
| 2 or Tidal Grotto | Waves that sweep the room, crabs that hold you | Captain Pinch, whose shell only cracks for a throw, a bomb or the tide |
| 3 Frozen Larder | Ice you slide on, snowmen that freeze you solid | Big Chill, a yeti who rolls up into a snowball |
| 4 Ember Vault | Lava, and three waves a fight from here on | The Titan: throw bombs, or friends, into its open mouth |
| 4 or Moonlit Manor | Linked mirrors, ghosts that hide when looked at | Lady Looking-Glass, who splits into three |
| 5 Clockwork Deep | Moving belts, clockwork soldiers, steam kettles | Tick and Tock, two bosses at once |

Each floor is about 5–7 rooms: fights, a co-op puzzle (plates, throw-a-friend over the pit, chickens home to roost), treasure, key + locked boss door. Rooms the party has not seen this run come first.
After each floor boss: relic pedestals, one more than there are players; everyone picks one.
Bots take about 13–14 minutes to finish a run. End screen gives silly per-player awards.

### Rules the later floors add
- **Ice** keeps you gliding after you let go. Anything knocked down on it slides further, so a thrown friend is a curling stone.
- **Frozen**: a snowman's snowball turns a hero into an ice block. Mash buttons to get out, or have a friend break or throw you. A frozen friend hits harder when thrown.
- **Belts** carry heroes, enemies, bombs and skulls. Bosses and bats ignore them.
- **Steam kettles** blow steam in a cross. The cross is drawn on the floor first.
- **Tick and Tock**: a beaten twin stops, and after a few seconds the other starts winding it back up. A heavy hit on the winder spoils it, and the fight ends when both are down together.
- **Chickens**: throw every one onto the nest.
- **The fork**: after floors 1 and 3 there are two ways down, each with a sign. Most feet wins; a tie is settled by a coin after five seconds. Somebody being carried has no vote.
- **The tide**: blue arrows show which way the wave will run. Stand behind a rock (the pale patches), dodge through it, or carry a friend for the weight. It hurts nobody but takes you with it, and most foes, bombs and barrels too.
- **Crabs** hold a hero in their claw. Mash to get out, or have a friend hit the crab. **Puffers** blow up and bounce round the room when hit.
- **Drydock**: line barrels up with the docks and let the wave carry them over.
- **Mirrors** in the same colour are joined. Heroes, foes, shots and thrown friends all go through.
- **Ghosts** hide from anyone who looks at them, so let a friend go behind. They cannot keep it up for long, least of all against a lone hero.
- **Lady Looking-Glass**: the real one wears a gold glove. Hitting her ends the trick; hitting a reflection sends splinters. Nothing aims for you while it lasts. She stops and shows her line whenever she comes out of a mirror.

### Trouble
Winning a run unlocks the next level, up to five, set at the village noticeboard. Each adds a twist to all those before it: ghosts that come back, golden champions, foes that hurry when a fight drags on, a falling ceiling in boss rooms, and scarce hearts with deeper wounds. Each also adds 9% to foes' health, 5% to their number and 11% to bosses' health, because a full village had made the top level easier than a first run.

## Town (Hearthhollow)
A walkable single-screen village. Stand on a building plot and hold Grab to pour shared gems in.
Smithy (+damage), Clinic (+heart), Dojo (+stamina), Tailor (unlocks Reaper, then dodge/skill upgrades), Bomb garden (more bombs, bigger bangs), Tavern (unlocks the Bard, then more hearts, then one more relic to choose from).
Outfit stands change class. Training dummies and throwable friends to muck about with.

## Fairness rules learned from playtests
- Walking never drops you in a pit. Only dodges, throws and knockback do, and being thrown in costs nothing.
- Dodge hops off a friend's head for free. For 2 seconds nobody can lift you again, but you can still grab.
- Grab always picks an object over a friend, unless the object is right behind you.
- Relic pedestals keep up with the party: a late joiner gets a choice too, and nobody who leaves holds up the stairs.
- Every hero carries a numbered marker, and markers shuffle apart in a pile.
- Everything that is about to hurt has a bright rim with a dark line around it.
- Bosses keep clear of the far wall, so the player cards never hide their face.
- Heroes hidden behind a boss show as a silhouette in their own colour.
- The landing marker follows the real flight, bounces included, and turns amber over a pit.
- Planks rise for a lone hero, or whenever a friend is down, so no skull is stranded.
- Loose keys and gems come along when the party changes room.
- Every exit has its own countdown.
- Falling off a puzzle island puts you back on the altar side, never stranded.

## Look
Pixel art, made from 3D models. The game renders at 640×360 and is scaled up by whole numbers only, so every pixel is square.

- One 64-colour palette (Resurrect 64) for everything on screen, including effects and text.
- A tile is exactly 24×24 pixels and a hero about 40 pixels tall. The camera moves in whole pixels.
- Models are Blender-built with painted palette textures, lit in four hard bands with a dark one-pixel outline.
- Poses change 15 times a second and characters face 16 directions, so they move like sprites.
- Floors and walls are painted per room from the seed: cut slabs, cracks, moss, glowing fungus, lava veins.
- Each floor has its own wilds beyond the walls: forest, giant mushrooms, snowy pines, crystals and bones, gears and boilers. Nothing out there can hide a hero.
- News that arrives mid-fight is a small sign over the far wall. Only calm moments get the big banner.
- A hero behind something shows through as a silhouette in their player colour.
