class_name World extends RefCounted
## The whole game state and its 60 Hz step. Knows nothing about rendering: the view reads this and drains `events`.
const W := 22
const H := 13
const TICK := 1.0 / 60.0
enum { FLOOR, WALL, PIT, SPIKE, BRIDGE, CRACK, ICE, BELT_E, BELT_W }
const BELT_SPEED := 2.3
const DIR := {&"n": Vector2(0, -1), &"s": Vector2(0, 1), &"e": Vector2(1, 0), &"w": Vector2(-1, 0)}
const OPP := {&"n": &"s", &"s": &"n", &"e": &"w", &"w": &"e"}
const DOOR_TILES := {&"n": [Vector2i(10, 0), Vector2i(11, 0)], &"s": [Vector2i(10, 12), Vector2i(11, 12)], &"w": [Vector2i(0, 5), Vector2i(0, 6), Vector2i(0, 7)], &"e": [Vector2i(21, 5), Vector2i(21, 6), Vector2i(21, 7)]}
const DOOR_AT := {&"n": Vector2(11, 0.5), &"s": Vector2(11, 12.5), &"w": Vector2(0.5, 6.5), &"e": Vector2(21.5, 6.5)}

var rng := RandomNumberGenerator.new()
var time := 0.0
## town, dungeon, over, victory
var scene := &"town"
var scene_t := 0.0
var meta := {}
var next_id := 1
var heroes: Array[Hero] = []
var foes: Array[Foe] = []
var shots: Array[Dictionary] = []
var zones: Array[Dictionary] = []
var events: Array[Dictionary] = []
var rooms: Array[Room] = []
var room: Room
## Which place in GameData.FLOORS this is, and how many floors down the party has come.
var floor_n := 0
var depth := 0
## The wave of the grotto: seconds into its cycle, and which way it runs.
var tide_t := 0.0
var tide_dir := -1.0
var fork_t := 0.0
## Where a party made only of computer players likes to go.
var fork_pick := 0
var warped := {}
var ghosted := false
## True while relic pedestals stand in this room.
var relics_out := false
var keys := 0
var run_gems := 0
var run_time := 0.0
var wave := 0
var wave_t := 0.0
var room_t := 0.0
var hitstop := 0.0
var door_t := 0.0
var door_dir := &""
var door_for := &""
var trans := {}
var winds := 0
var wipe_t := 0.0
var puzzle_started := false
var fields := {}
## Rooms already met in this run, so a longer run keeps showing new ones.
var seen := {}

func _init(seed_value: int, saved := {}) -> void:
	rng.seed = seed_value
	meta = saved if not saved.is_empty() else GameData.new_meta()
	enter_town()

# --- helpers -------------------------------------------------------------------------------------------------------
func emit(type: StringName, pos: Vector2, more := {}) -> void:
	more.type = type; more.pos = pos
	events.append(more)

func chance(p: float) -> bool:
	return rng.randf() < p

func pick(a: Array) -> Variant:
	return a[rng.randi() % a.size()]

func shuffled(a: Array) -> Array:
	var o := a.duplicate()
	for i in range(o.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var k: Variant = o[i]; o[i] = o[j]; o[j] = k
	return o

func level(b: StringName) -> int:
	return int(meta.levels[String(b)])

func tile(p: Vector2) -> int:
	var i := floori(p.x); var j := floori(p.y)
	return WALL if i < 0 or j < 0 or i >= W or j >= H else room.grid[j * W + i]

## Somewhere a foe can appear or a hero can be put back.
static func ground(t: int) -> bool:
	return t == FLOOR or t == ICE or t == BELT_E or t == BELT_W

static func solid(t: int) -> bool:
	return t == WALL or t == CRACK

## A bridge tile is a gap for a party but a plank for a lone hero, or once the puzzle is solved.
func pit(t: int) -> bool:
	return t == PIT or (t == BRIDGE and not room.cleared and not _planks())

## Planks rise for a lone hero, and whenever a friend is down, so a skull can never be stranded across a gap.
func _planks() -> bool:
	if heroes.size() < 2: return true
	for h in heroes: if h.state == &"ghost": return true
	return false

func living() -> Array[Hero]:
	return heroes.filter(func(h: Hero) -> bool: return h.alive())

func targets() -> Array[Hero]:
	return heroes.filter(func(h: Hero) -> bool: return h.targetable())

## The nearest floor to a point, for putting people back on their feet.
func dry(p: Vector2) -> Vector2:
	if ground(tile(p)): return p
	var best := p; var bd := 1e9
	for j in range(1, H - 1):
		for i in range(1, W - 1):
			var c := Vector2(i + 0.5, j + 0.5)
			if ground(room.grid[j * W + i]) and c.distance_to(p) < bd: bd = c.distance_to(p); best = c
	return best

## Where somebody who fell should come back: never marooned on a puzzle island.
func ashore(p: Vector2) -> Vector2:
	var at := dry(p)
	if room.type != &"puzzle" or room.cleared: return at
	for o in room.things:
		if o.kind != &"altar": continue
		var bank := dry(o.pos + Vector2(0, 1.3))
		if field(8100, bank)[floori(at.y) * W + floori(at.x)] >= 1e5: return bank
	return at

func _bad(p: Vector2, r: float, avoid: bool) -> bool:
	if solid(tile(p + Vector2(-r, -r))) or solid(tile(p + Vector2(r, -r))) or solid(tile(p + Vector2(-r, r))) or solid(tile(p + Vector2(r, r))):
		return true
	return avoid and pit(tile(p))

## The nearest clear spot to somebody who has ended up inside a wall (spat out into a pillar, caught by a closing gate).
func _free(p: Vector2, r: float) -> Vector2:
	var fallback := p
	for ring in range(1, 21):
		for k in 16:
			var q := p + Vector2.from_angle(TAU * k / 16.0) * ring * 0.1
			if _bad(q, r, false): continue
			if not pit(tile(q)): return q
			if fallback == p: fallback = q
	return fallback

## Move with wall sliding. Returns true when something was in the way.
func move(e: Ent, d: Vector2, avoid_pits := false) -> bool:
	var hit := false
	var r := minf(e.r, 0.42)
	if _bad(e.pos, r, false): e.pos = _free(e.pos, r)
	var steps := maxi(1, ceili(d.length() / 0.3))
	var s := d / steps
	for i in steps:
		var a := Vector2(e.pos.x + s.x, e.pos.y)
		if _bad(a, r, avoid_pits): hit = hit or s.x != 0.0
		else: e.pos = a
		var b := Vector2(e.pos.x, e.pos.y + s.y)
		if _bad(b, r, avoid_pits): hit = hit or s.y != 0.0
		else: e.pos = b
	return hit

## Walking into the edge of a gap slides you into it, so narrow corridors never snag.
func corner_slide(e: Ent, d: Vector2, amount: float) -> void:
	var r := minf(e.r, 0.42)
	var fwd := Vector2.ZERO; var side := Vector2.ZERO
	if absf(d.x) > absf(d.y) * 2.0: fwd = Vector2(signf(d.x) * 0.12, 0); side = Vector2(0, 1)
	elif absf(d.y) > absf(d.x) * 2.0: fwd = Vector2(0, signf(d.y) * 0.12); side = Vector2(1, 0)
	else: return
	if not _bad(e.pos + fwd, r, false): return
	for k: float in [1.0, -1.0]:
		if not _bad(e.pos + fwd + side * k * 0.5, r, false):
			move(e, side * k * amount)
			return

func push_out(e: Ent) -> void:
	for o in room.things:
		if not o.solid or o.dead or o.held_by or o.air: continue
		var d := e.pos.distance_to(o.pos); var least := o.r + e.r * 0.8
		if d < least and d > 0.001: move(e, (e.pos - o.pos) / d * (least - d))

func line_clear(a: Vector2, b: Vector2, walk := true) -> bool:
	var d := a.distance_to(b); var n := ceili(d / 0.3)
	var lanes: Array[Vector2] = [Vector2.ZERO]
	if walk and d > 0.8:
		var o := (b - a).orthogonal() / d * 0.34
		lanes = [o, -o]
	for o in lanes:
		for i in range(1, n):
			var t := tile(a + o + (b - a) * i / n)
			if solid(t) or (walk and pit(t)): return false
	return true

## Breadth-first distance to a point, cached briefly.
func field(key: int, to: Vector2) -> PackedFloat32Array:
	if fields.has(key) and time - fields[key].t < 0.3: return fields[key].d
	var d := PackedFloat32Array(); d.resize(W * H); d.fill(1e6)
	var blocked := PackedByteArray(); blocked.resize(W * H)
	for i in W * H: blocked[i] = 1 if solid(room.grid[i]) or pit(room.grid[i]) else 0
	for o in room.things:
		if o.solid and not o.dead and not o.held_by and not o.air: blocked[floori(o.pos.y) * W + floori(o.pos.x)] = 1
	var q := PackedInt32Array([clampi(floori(to.y), 0, H - 1) * W + clampi(floori(to.x), 0, W - 1)])
	d[q[0]] = 0.0
	var h := 0
	while h < q.size():
		var i := q[h]; h += 1
		var x := i % W
		for n: int in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
			if n < 0 or n >= W * H or blocked[n] or d[n] <= d[i] + 1.0: continue
			d[n] = d[i] + 1.0; q.append(n)
	fields[key] = {t = time, d = d}
	return d

## An altar or the like between here and there, unless it is the very thing we are after.
func _in_the_way(from: Vector2, to: Vector2) -> bool:
	for o in room.things:
		if not o.solid or o.dead or o.held_by or o.air or o.kind == &"pot" or o.pos.distance_to(to) < 1.0 or o.pos.distance_to(from) > from.distance_to(to): continue
		if Geometry2D.get_closest_point_to_segment(o.pos, from, to).distance_to(o.pos) < o.r + 0.3: return true
	return false

## Direction to walk to reach a point, going round pits, pillars and altars.
func steer(from: Vector2, key: int, to: Vector2) -> Vector2:
	if line_clear(from, to) and not _in_the_way(from, to): return (to - from).normalized()
	var f := field(key, to)
	var cx := floori(from.x); var cy := floori(from.y)
	var best := 1e6; var at := to
	for j in range(-1, 2):
		for i in range(-1, 2):
			var x := cx + i; var y := cy + j
			if x < 0 or y < 0 or x >= W or y >= H: continue
			if i and j and (f[cy * W + x] >= 1e6 or f[y * W + cx] >= 1e6): continue
			var v := f[y * W + x] + (0.4 if i and j else 0.0)
			if v < best: best = v; at = Vector2(x + 0.5, y + 0.5)
	return (at - from).normalized()

func shoot(s: Dictionary) -> Dictionary:
	s.id = next_id; next_id += 1; s.hit = {}
	s.merge({fire = false, heavy = false, pierce = 0, foe = false, owner = null})
	shots.append(s)
	return s

func zone(kind: StringName, pos: Vector2, r: float, dur: float, dmg := 0, more := {}) -> Dictionary:
	more.merge({id = next_id, kind = kind, pos = pos, r = r, dur = dur, dmg = dmg, t = 0.0, hit = {}})
	next_id += 1
	zones.append(more)
	return more

func add_foe(kind: StringName, pos: Vector2, hp_mul := 1.0) -> Foe:
	var d: Dictionary = GameData.FOES[kind]
	var e := Foe.new()
	e.id = next_id; next_id += 1
	e.cls = Ent.FOE; e.kind = kind; e.pos = pos; e.r = d.r
	e.boss = GameData.BOSSES.has(kind)
	e.max_hp = roundf(d.hp * hp_mul); e.hp = e.max_hp
	e.dur = 1.4 if e.boss else 0.45
	e.cd = rng.randf_range(0.5, 1.4); e.wander = rng.randf_range(0, TAU)
	foes.append(e)
	return e

const THING_R := {&"pot": 0.36, &"bomb": 0.34, &"plant": 0.38, &"skull": 0.36, &"chest": 0.5, &"altar": 0.55, &"plate": 0.65, &"gong": 0.45, &"brazier": 0.36, &"pedestal": 0.45, &"plot": 1.1, &"stand": 0.4, &"dummy": 0.42, &"chicken": 0.32, &"stairs": 1.2, &"nest": 2.0, &"mirror": 0.6, &"barrel": 0.42, &"dock": 0.7, &"board": 0.5}
func make_thing(kind: StringName, pos: Vector2, data := &"", n := 0) -> Thing:
	var o := Thing.new()
	o.id = next_id; next_id += 1
	o.kind = kind; o.pos = pos; o.data = data; o.n = n; o.r = THING_R[kind]
	o.solid = not (kind in [&"plate", &"skull", &"chicken", &"stairs", &"bomb", &"nest", &"mirror", &"barrel", &"dock"])
	return o

func add_thing(kind: StringName, pos: Vector2, data := &"", n := 0) -> Thing:
	var o := make_thing(kind, pos, data, n)
	room.things.append(o)
	return o

func drop(kind: StringName, pos: Vector2, value := 1) -> void:
	room.pickups.append({id = next_id, kind = kind, pos = pos, z = 0.4, vel = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1, 3.2), vz = rng.randf_range(3, 5), t = 0.0, value = value, gone = false})
	next_id += 1

# --- floors --------------------------------------------------------------------------------------------------------
func build_room(id: int, cell: Vector2i, type: StringName, tpl: Dictionary) -> Room:
	var rm := Room.new()
	rm.id = id; rm.cell = cell; rm.type = type; rm.tpl = tpl.id; rm.mix = tpl.mix
	rm.cleared = type in [&"start", &"treasure", &"town"]
	rm.grid.resize(W * H); rm.grid.fill(WALL)
	var flip := type != &"boss" and type != &"town" and not tpl.has("fixed") and chance(0.5)
	var TILES := {"#": WALL, "o": PIT, "^": SPIKE, "=": BRIDGE, "X": CRACK, "i": ICE, ">": BELT_W if flip else BELT_E, "<": BELT_E if flip else BELT_W}
	const KINDS := {"P": &"pot", "B": &"plant", "T": &"brazier", "A": &"altar", "p": &"plate", "G": &"gong", "C": &"chest", "K": &"chicken", "N": &"nest", "1": &"mirror", "2": &"mirror", "b": &"barrel", "D": &"dock"}
	for j in 11:
		for i in 20:
			var ch: String = tpl.rows[j][19 - i if flip else i]
			rm.grid[(j + 1) * W + i + 1] = TILES.get(ch, FLOOR)
			if KINDS.has(ch): rm.things.append(make_thing(KINDS[ch], Vector2(i + 1.5, j + 1.5), (&"key" if type == &"puzzle" else &"gems") if ch == "C" else &"a" if ch == "1" else &"b" if ch == "2" else &""))
	if floor_n == 2 and type != &"boss" and type != &"town": _frost(rm)
	return rm

## The larder is never quite dry: every room there gets a few frozen puddles.
func _frost(rm: Room) -> void:
	for k in rng.randi_range(2, 3):
		var w := rng.randi_range(3, 5); var x := rng.randi_range(3, 18 - w); var y := rng.randi_range(2, 8)
		for j in range(y, y + 3): for i in range(x, x + w): if rm.grid[j * W + i] == FLOOR and not ((i == x or i == x + w - 1) and j != y + 1): rm.grid[j * W + i] = ICE

## Rooms for one floor, best last: those made for this floor, then any not met yet this run.
func _room_list(all: Array) -> Array:
	var ok := shuffled(all.filter(func(f: Dictionary) -> bool: return f.floor <= depth and f.get("only", floor_n) == floor_n))
	var score := func(f: Dictionary) -> int: return 2 if f.has("only") else 0 if seen.has(f.id) else 1
	var out := []
	for s in 3: out.append_array(ok.filter(func(f: Dictionary) -> bool: return score.call(f) == s))
	return out

## A small tree of rooms: start, fights, a side treasure, a puzzle holding the key, and the boss behind a lock.
func build_floor() -> void:
	for attempt in 400:
		var cells: Array[Dictionary] = [{p = Vector2i.ZERO, parent = -1, dir = &"n", depth = 0, kids = 0}]
		var total := 7 if depth == 0 else 8
		var guard := 0
		while cells.size() < total and guard < 200:
			guard += 1
			var pi := cells.size() - 1 if chance(0.55) else rng.randi() % cells.size()
			var dir: StringName = pick([&"n", &"n", &"e", &"w", &"s"])
			var at: Vector2i = cells[pi].p + Vector2i(DIR[dir])
			if at.y > 0 or cells[pi].kids >= 2 or cells.any(func(c: Dictionary) -> bool: return c.p == at): continue
			cells[pi].kids += 1
			cells.append({p = at, parent = pi, dir = dir, depth = cells[pi].depth + 1, kids = 0})
		var leaves := range(1, cells.size()).filter(func(i: int) -> bool: return cells[i].kids == 0)
		# The titan sits against the top wall, so boss rooms are always entered from below.
		var bosses := leaves.filter(func(i: int) -> bool: return cells[i].dir == &"n" and cells[i].depth >= 3)
		if cells.size() < total or leaves.size() < 3 or bosses.is_empty(): continue
		bosses.sort_custom(func(a: int, b: int) -> bool: return cells[a].depth > cells[b].depth)
		var boss: int = bosses[0]
		leaves.erase(boss)
		var side := shuffled(leaves)
		var fights := _room_list(Rooms.FIGHTS)
		rooms.clear()
		for i in cells.size():
			var c := cells[i]
			if i == 0: rooms.append(build_room(i, c.p, &"start", Rooms.SPECIAL.start))
			elif i == boss: rooms.append(build_room(i, c.p, &"boss", Rooms.SPECIAL[GameData.FLOORS[floor_n].boss]))
			elif i == side[0]: rooms.append(build_room(i, c.p, &"puzzle", _room_list(Rooms.PUZZLES).back()))
			elif i == side[1]: rooms.append(build_room(i, c.p, &"treasure", Rooms.SPECIAL.treasure))
			else:
				var rm := build_room(i, c.p, &"fight", fights.pop_back())
				rm.waves = 1 if depth == 0 and c.depth < 2 else 3 if depth >= 3 else 2
				rooms.append(rm)
		for i in range(1, cells.size()):
			rooms[cells[i].parent].doors.append({dir = cells[i].dir, to = i, locked = i == boss})
			rooms[i].doors.append({dir = OPP[cells[i].dir], to = cells[i].parent, locked = false})
		for r in rooms: seen[r.tpl] = true
		return
	push_error("floor generation failed")

func set_doors(rm: Room, open: bool) -> void:
	rm.open = open
	for d in rm.doors:
		for t: Vector2i in DOOR_TILES[d.dir]: rm.grid[t.y * W + t.x] = FLOOR if open and not d.locked else WALL

func relic_choices(n: int) -> Array:
	var ids := GameData.RELICS.keys()
	if heroes.size() < 2: ids = ids.filter(func(r: StringName) -> bool: return not GameData.RELICS[r].has("coop"))
	return shuffled(ids).slice(0, n)

# --- players -------------------------------------------------------------------------------------------------------
func add_hero(slot: int, kind: StringName, bot := false) -> Hero:
	var h := Hero.new()
	h.id = next_id; next_id += 1
	h.cls = Ent.HERO; h.slot = slot; h.kind = kind; h.bot = bot; h.r = 0.36
	var near := living()
	h.pos = _beside(near[0].safe) if not near.is_empty() else Vector2(9.5 + slot, 7.5)
	h.safe = h.pos
	heroes.append(h)
	heroes.sort_custom(func(a: Hero, b: Hero) -> bool: return a.slot < b.slot)
	apply_levels(h, true)
	if relics_out: _stock_relics()
	emit(&"join", h.pos, {slot = slot})
	return h

## Heroes who still have a relic to choose here, counted live because people come and go.
func relics_left() -> int:
	var free := room.things.filter(func(o: Thing) -> bool: return o.kind == &"pedestal" and not o.on).size()
	return mini(free, heroes.filter(func(h: Hero) -> bool: return h.stats.get("relic_floor", -1) != floor_n).size())

## Someone joined while relics were being chosen: set out more until everybody still has a choice of two.
func _stock_relics() -> void:
	var peds := room.things.filter(func(o: Thing) -> bool: return o.kind == &"pedestal")
	var free := peds.filter(func(o: Thing) -> bool: return not o.on).size()
	var owed := heroes.filter(func(h: Hero) -> bool: return h.stats.get("relic_floor", -1) != floor_n).size()
	var ids := relic_choices(99).filter(func(r: StringName) -> bool: return not peds.any(func(o: Thing) -> bool: return o.data == r))
	for x: float in [9.7, 12.3, 7.1, 14.9, 8.4, 13.6]:
		if free > owed or ids.is_empty(): return
		var at := Vector2(x, 9.9)
		if room.things.any(func(o: Thing) -> bool: return not o.dead and o.pos.distance_to(at) < 1.2): continue
		add_thing(&"pedestal", at, ids.pop_back()); free += 1

## Free ground next to a friend, so joining never stacks people inside each other.
func _beside(at: Vector2) -> Vector2:
	for reach: float in [1.3, 1.9, 2.5]:
		for i in 8:
			var p := at + Vector2.from_angle(PI / 2 + i * TAU / 8) * reach
			if _bad(p, 0.42, true) or not ground(tile(p)) or not line_clear(at, p): continue
			if heroes.any(func(q: Hero) -> bool: return q.pos.distance_to(p) < 0.9): continue
			if room.things.any(func(o: Thing) -> bool: return not o.dead and o.solid and o.pos.distance_to(p) < o.r + 0.5): continue
			return p
	return at

func remove_hero(slot: int) -> void:
	for h: Hero in heroes.duplicate():
		if h.slot != slot: continue
		Combat.let_go(self, h)
		if h.held_by: h.held_by.carry = null; h.held_by = null
		for o in room.things:
			if o.kind != &"skull" or o.n != slot: continue
			o.dead = true
			if o.held_by: o.held_by.carry = null; o.held_by = null
		heroes.erase(h)

func hero(slot: int) -> Hero:
	for h in heroes: if h.slot == slot: return h
	return null

func apply_levels(h: Hero, full := false) -> void:
	var most := 10 + 2 * level(&"clinic") - (2 if h.has(&"crown") else 0)
	h.hp = most if full else mini(most, h.hp + maxi(0, most - h.max_hp))
	h.max_hp = most
	h.max_stamina = 100.0 + 25.0 * level(&"dojo")
	if full: h.stamina = h.max_stamina

func _reset_heroes() -> void:
	for h in heroes:
		Combat.let_go(self, h)
		h.held_by = null; h.air = false; h.z = 0.0; h.state = &"normal"; h.kick = Vector2.ZERO; h.iframes = 1.0; h.thrower = null; h.winded = false; h.gulp = 0.0; h.gulper = null; h.ice = 0.0; h.glide = Vector2.ZERO; h.surge = 0.0; h.pincher = null; h.pep = 0.0; h.chord_cd = 0.0; h.quilt_floor = -1
		apply_levels(h, true)

# --- scenes --------------------------------------------------------------------------------------------------------
func enter_town() -> void:
	scene = &"town"; scene_t = 0.0; relics_out = false; foes.clear(); shots.clear(); zones.clear(); tide_t = 0.0; warped.clear(); trans = {}; door_t = 0.0; door_dir = &""; fields.clear()
	var rm := build_room(0, Vector2i.ZERO, &"town", Rooms.SPECIAL.town)
	rooms = [rm]; room = rm; rm.visited = true
	for id: StringName in GameData.PLOT_AT: add_thing(&"plot", GameData.PLOT_AT[id], id, int(meta.plots.get(String(id), 0)))
	for i in GameData.HERO_ORDER.size(): add_thing(&"stand", Vector2(7.2 + i * 1.9, 11.0), GameData.HERO_ORDER[i])
	add_thing(&"board", Vector2(13.3, 6.7))
	add_thing(&"dummy", Vector2(14.3, 7.4)); add_thing(&"dummy", Vector2(15.6, 8.7))
	add_thing(&"stairs", Vector2(11, 2), &"dungeon")
	for i in 3: add_thing(&"chicken", Vector2(7 + i * 2, 5.5 + (i % 2)))
	for h in heroes: h.relics.clear()
	_reset_heroes()
	for i in heroes.size(): heroes[i].pos = Vector2(9.5 + i, 7.5); heroes[i].safe = heroes[i].pos
	emit(&"scene", Vector2.ZERO, {s = &"town"})

func start_run() -> void:
	seen.clear(); scene = &"dungeon"; floor_n = 0; depth = 0; run_gems = 0; run_time = 0.0; meta.runs += 1
	_reset_heroes()
	for h in heroes:
		h.relics.clear(); h.stats = Hero.new_stats(); h.kill_count = 0
		if level(&"tailor") >= 3: h.relics.append(relic_choices(1)[0]); apply_levels(h, true)
	start_floor()

func start_floor() -> void:
	keys = 0; winds = 1
	build_floor()
	enter_room(rooms[0], &"")
	emit(&"floor", Vector2.ZERO, {n = depth, s = GameData.FLOORS[floor_n].name})

func enter_room(rm: Room, dir: StringName) -> void:
	var skulls := room.things.filter(func(o: Thing) -> bool: return o.kind == &"skull" and not o.dead)
	for h in heroes:
		Combat.let_go(self, h)
		h.air = false; h.z = 0.0; h.kick = Vector2.ZERO; h.gulp = 0.0; h.gulper = null; h.ice = 0.0; h.glide = Vector2.ZERO; h.surge = 0.0; h.pincher = null; h.iframes = maxf(h.iframes, 0.8)
		if h.alive(): h.state = &"normal"
	# Whatever was still on the floor comes along. A key left behind would lock the party out of the boss.
	if room and room != rm:
		for k in room.pickups:
			if k.kind == &"key": keys += 1; emit(&"key", Vector2(11, 6.5), {slot = heroes[0].slot if not heroes.is_empty() else 0})
			elif k.kind == &"gem": meta.gems += k.value; run_gems += k.value
		room.pickups.clear()
	if room != rm: room.things = room.things.filter(func(o: Thing) -> bool: return o.kind != &"skull" and o.kind != &"bomb")
	room = rm
	foes.clear(); shots.clear(); zones.clear(); fields.clear()
	relics_out = rm.things.any(func(o: Thing) -> bool: return o.kind == &"pedestal"); door_t = 0.0; door_dir = &""; wave = 0; room_t = 0.0; puzzle_started = false; wave_t = 0.9; tide_t = 2.0; warped.clear(); ghosted = false; fork_t = 0.0
	var at: Vector2 = DOOR_AT[OPP[dir]] if dir else Vector2(11, 8)
	var fwd: Vector2 = DIR[dir] if dir else Vector2.ZERO
	var side := Vector2(0, 1) if fwd.x else Vector2(1, 0)
	for i in heroes.size():
		var h := heroes[i]
		var off := (i - (heroes.size() - 1) / 2.0) * 1.15
		h.pos = at + fwd * 1.05 + side * off
		if _bad(h.pos, 0.42, true) or rm.things.any(func(o: Thing) -> bool: return o.solid and not o.dead and o.pos.distance_to(h.pos) < o.r + 0.4): h.pos = at + fwd * 1.05 + side * clampf(off, -0.9, 0.9)
		h.safe = h.pos
		if dir: h.face = fwd.angle()
	# Skulls travel with the party; nobody is left behind.
	for o: Thing in skulls:
		o.held_by = null; o.air = false; o.z = 0.0; o.pos = at + fwd * 1.4
		if not rm.things.has(o): rm.things.append(o)
	var first := not rm.visited
	rm.visited = true
	set_doors(rm, rm.cleared or rm.type == &"puzzle")
	emit(&"enter", Vector2.ZERO, {s = rm.type, first = first, dir = dir})
	if rm.type == &"boss" and not rm.cleared:
		var f: Dictionary = GameData.FLOORS[floor_n]
		var cast: Array = f.get("cast", [f.boss])
		for i in cast.size(): add_foe(cast[i], Vector2(11 + (i - (cast.size() - 1) / 2.0) * 7.0, 2.6 if f.boss == &"titan" else 4.0), GameData.PARTY_BOSS_HP[heroes.size() - 1] * (1.0 + GameData.TROUBLE_BOSS * trouble()))
		emit(&"boss", Vector2(11, 4), {s = f.boss_name})

func spawn_wave(budget: float, mix: Array) -> void:
	var b: float = budget * GameData.PARTY_BUDGET[maxi(0, heroes.size() - 1)] * (1.0 + GameData.TROUBLE_MORE * trouble())
	var spots: Array[Vector2] = []
	for j in range(1, H - 1):
		for i in range(1, W - 1):
			var c := Vector2(i + 0.5, j + 0.5)
			if not ground(room.grid[j * W + i]): continue
			if living().any(func(h: Hero) -> bool: return h.pos.distance_to(c) < 4.0): continue
			if room.things.any(func(o: Thing) -> bool: return not o.dead and o.pos.distance_to(c) < 0.9): continue
			spots.append(c)
	# Never seal a foe inside a vault or on an island where nobody can get at it.
	var lead := living()
	if not lead.is_empty():
		var reach := field(-7, lead[0].safe)
		var ok := spots.filter(func(c: Vector2) -> bool: return reach[floori(c.y) * W + floori(c.x)] < 1e5)
		if not ok.is_empty(): spots.assign(ok)
	var i := 0
	while b > 0.4 and i < 14 and not spots.is_empty():
		var kinds := mix.filter(func(k: StringName) -> bool: return GameData.FOES[k].cost <= b + 0.6)
		if kinds.is_empty(): break
		var kind: StringName = pick(kinds)
		zone(&"spawn", spots.pop_at(rng.randi() % spots.size()), 0.55, 0.8 + i * 0.07, 0, {spawn = kind, champ = i == 0 and trouble() >= 2 and kind != &"bombug"})
		b -= GameData.FOES[kind].cost; i += 1

func _clear_room() -> void:
	room.cleared = true; fields.clear(); set_doors(room, true)
	emit(&"clear", Vector2(11, 6))
	for h in heroes:
		if not h.alive():
			var at := h.safe
			for o in room.things: if o.kind == &"skull" and o.n == h.slot: at = o.pos
			Combat.revive(self, h, 2, null, at)
	if room.type != &"boss": return
	if not last_floor():
		var n := maxi(3, heroes.size() + 1) + (1 if level(&"tavern") >= 3 else 0); var ids := relic_choices(n)
		for o in room.things: if o.kind == &"pot" and absf(o.pos.y - 7.6) < 1.0: o.dead = true
		for i in n: add_thing(&"pedestal", Vector2(11 + (i - (n - 1) / 2.0) * 2.6, 7.6), ids[i])
		for o in room.things: if o.kind == &"mirror": o.dead = true
		relics_out = true
		var ways: Array = GameData.PATHS[depth + 1]; fork_pick = rng.randi() % ways.size()
		for i in ways.size(): add_thing(&"stairs", Vector2(11 + (i - (ways.size() - 1) / 2.0) * 7.0, 3.6), &"next", ways[i])
	else:
		scene = &"victory"; scene_t = 0.0; meta.wins += 1
		if trouble() == int(meta.get("peak", 0)) and trouble() < GameData.TROUBLE.size() - 1: meta.peak = trouble() + 1; emit(&"peak", Vector2(11, 6), {n = meta.peak})
		if not meta.best or run_time < meta.best: meta.best = roundi(run_time)
		for i in 40: drop(&"gem", Vector2(11 + rng.randf_range(-3, 3), 5))

func latches_needed() -> int:
	return mini(5, maxi(3, heroes.size() + 1)) if room.tpl == &"plates" else mini(4, heroes.size() + 1)

func _step_room(dt: float) -> void:
	room_t += dt
	var hostile := foes.any(func(e: Foe) -> bool: return e.state != &"dead") or zones.any(func(z: Dictionary) -> bool: return z.kind == &"spawn")
	var f: Dictionary = GameData.FLOORS[floor_n]
	if not room.cleared and room.type == &"fight" and not hostile:
		wave_t -= dt
		if wave_t <= 0.0:
			if wave < room.waves:
				spawn_wave(f.budget * (0.72 if room.waves > 1 else 1.0), room.mix if not room.mix.is_empty() else f.kinds)
				wave += 1; wave_t = 0.35
				if wave > 1: emit(&"wave", Vector2(11, 6))
			elif foes.is_empty(): _clear_room()
	if not room.cleared and room.type == &"boss" and not foes.any(func(e: Foe) -> bool: return e.boss): _clear_room()
	if room.type == &"puzzle" and not room.cleared:
		if wave == 0 and (room.tpl == &"island" or room.tpl == &"vault" or puzzle_started):
			wave_t -= dt
			if wave_t <= 0.0: wave = 1; spawn_wave(2.4 + depth, [&"bat", &"archer", &"slime"] if room.tpl == &"gongs" else [&"slime", &"bat", &"bombug"])
		if room.tpl == &"coop": _step_coop(dt)
		if room.tpl == &"drydock": _step_docks()
		var latches := room.things.filter(func(o: Thing) -> bool: return (o.kind == &"plate" or o.kind == &"gong") and not o.dead)
		if not latches.is_empty():
			var need := latches_needed()
			if room_t <= dt * 1.5: for i in range(need, latches.size()): latches[i].dead = true
			var lit := 0; var live := 0
			for o: Thing in latches:
				if o.dead: continue
				live += 1
				if o.kind == &"plate" and heroes.any(func(h: Hero) -> bool: return h.alive() and h.z < 0.1 and h.pos.distance_to(o.pos) < 0.8): Combat.ring(self, o)
				if o.on:
					lit += 1; o.t -= dt
					if o.t <= 0.0: o.on = false; emit(&"unlatch", o.pos)
			if live and lit == live:
				room.cleared = true; fields.clear()
				var at := Vector2(11, 4.2)
				# Not on the plates' island: it would plug the only way across.
				if room.tpl == &"plates": at = Vector2(8.5, 10.5)
				add_thing(&"chest", at, &"key")
				emit(&"solved", at)
	if room.type == &"puzzle" and room.cleared and not hostile:
		for h in heroes: if not h.alive(): Combat.revive(self, h, 2, null, h.safe)
	# Pots come back where they are needed: for ghosts to haunt, and for puzzles that eat them.
	var pots := room.things.filter(func(o: Thing) -> bool: return o.kind == &"pot" and not o.dead).size()
	if pots < 4 and chance(dt / 2.0) and (room.type == &"boss" or (room.type == &"puzzle" and not room.cleared) or living().size() < heroes.size()):
		var p := Vector2(pick([1.5, 2.5, 19.5, 20.5]), pick([1.5, 2.5, 10.5, 11.5]))
		if tile(p) == FLOOR and room.things.all(func(o: Thing) -> bool: return o.dead or o.pos.distance_to(p) > 0.8):
			add_thing(&"pot", p, &"respawned"); emit(&"poof", p)

## Chickens home to roost: throw every one of them onto the island.
func _step_coop(dt: float) -> void:
	var birds := room.things.filter(func(o: Thing) -> bool: return o.kind == &"chicken" and not o.dead)
	if room_t <= dt * 1.5: for i in range(mini(5, heroes.size() + 2), birds.size()): birds[i].dead = true
	if birds.any(func(o: Thing) -> bool: return not o.dead and o.data != &"home"): return
	room.cleared = true; fields.clear()
	add_thing(&"chest", Vector2(4.5, 10.5), &"key"); emit(&"solved", Vector2(11, 6.5))

## People decide when to move on; CPU buddies just come along.
func deciders() -> Array:
	var ps := living()
	return ps.filter(func(h: Hero) -> bool: return not h.bot) if ps.any(func(h: Hero) -> bool: return not h.bot) else ps

## Whose vote counts for these stairs: on their own two feet, not on somebody's head.
func voters(o: Thing) -> Array:
	return deciders().filter(func(h: Hero) -> bool: return not h.held_by and h.state != &"thrown" and h.z < 0.1 and h.pos.distance_to(o.pos) < 1.6)

## Moving on is a group decision: one player in a doorway starts a count, everyone there goes at once.
func _step_exits(dt: float) -> void:
	var ps := deciders()
	if ps.is_empty(): return
	var who: Array[Hero] = []
	var dir := &""; var to := -1; var wait := 1.5; var stairs: Thing = null
	if scene == &"dungeon" and room.open:
		for d in room.doors:
			var c: Vector2 = DOOR_AT[d.dir]
			var near := ps.filter(func(h: Hero) -> bool:
				var o := (h.pos - c).abs()
				return h.state != &"thrown" and (o.x < 0.95 and o.y < 1.7 if DIR[d.dir].x else o.y < 0.98 and o.x < 1.3))
			if near.is_empty(): continue
			if d.locked:
				if keys > 0: keys -= 1; d.locked = false; set_doors(room, true); emit(&"unlock", c)
				else: for h: Hero in near: h.prompt = "Locked: find the key"
				continue
			who.assign(near); dir = d.dir; to = d.to
			break
	if who.is_empty():
		var ways := room.things.filter(func(o: Thing) -> bool: return o.kind == &"stairs")
		if ways.size() > 1: stairs = _vote(ways, ps, dt)
		elif not ways.is_empty(): stairs = ways[0]
		if stairs:
			wait = 3.0 if scene == &"town" else 4.0
			who.assign(voters(stairs) if ways.size() > 1 else ps.filter(func(h: Hero) -> bool: return h.pos.distance_to(stairs.pos) < 1.25))
			var left := relics_left()
			if stairs.data == &"next" and left > 0 and not who.is_empty():
				for h in who: h.prompt = "%d relic%s still to choose" % [left, "s" if left > 1 else ""]
				who.clear()
	if who.is_empty(): door_t = 0.0; door_dir = &""; return
	# Each exit has its own countdown.
	var going := dir if dir else StringName("stairs%d" % stairs.n)
	if going != door_for: door_t = 0.0; door_for = going
	door_dir = dir
	# Everyone there goes at once, except at a fork: that leaves a moment to jump off again.
	door_t += dt * ((2.7 if stairs and fork() else 5.0) if who.size() == ps.size() else 1.0) / wait
	if door_t >= 1.0:
		trans = {t = 0.0, dur = 0.9 if stairs else 0.5, dir = dir, to = to if not stairs else stairs.n, done = false, scene = &"" if not stairs else (&"dungeon" if stairs.data == &"dungeon" else &"floor")}
		emit(&"leave", Vector2.ZERO, {dir = dir})

func fork() -> bool: return room.things.filter(func(o: Thing) -> bool: return o.kind == &"stairs").size() > 1

## Two ways down: most of the people have to agree. A tie is settled by a coin after five seconds.
func _vote(ways: Array, ps: Array, dt: float) -> Thing:
	var best: Thing = null; var most := 0; var on := 0
	for o: Thing in ways:
		var n := voters(o).size()
		on += n
		if n > most: most = n; best = o
	if not best: fork_t = 0.0; return null
	if most * 2 > ps.size(): fork_t = 0.0; return best
	if on < ps.size() or relics_left() > 0: fork_t = 0.0; for h: Hero in ps: if on and h.pos.y < 5.0: h.prompt = "Waiting for more votes" if relics_left() == 0 else "Relics first"
	if on < ps.size() or relics_left() > 0: return null
	fork_t += dt
	for h: Hero in ps: h.prompt = "A tie! Tossing a coin: %d" % ceili(5.0 - fork_t)
	if fork_t < 5.0: return null
	var o: Thing = pick(ways); fork_t = 0.0
	trans = {t = 0.0, dur = 0.9, dir = &"", to = o.n, done = false, scene = &"floor"}; emit(&"leave", Vector2.ZERO, {dir = &""})
	return null

func last_floor() -> bool: return depth >= GameData.PATHS.size() - 1
func trouble() -> int: return int(meta.get("trouble", 0))

## Foes hurry once a fight drags on, at Trouble 3 and up.
func haste() -> float:
	return 1.25 if trouble() >= 3 and not room.cleared and room_t > (75.0 if room.type == &"boss" else 35.0) else 1.0

# --- the tide ------------------------------------------------------------------------------------------------------
const TIDE_WARN := 1.8
const TIDE_CROSS := 1.6
func tide_every() -> float: return 5.0 if room.tpl == &"drydock" else 9.0

func tidal() -> bool:
	return scene == &"dungeon" and floor_n == GameData.GROTTO and not room.cleared and (room.type == &"fight" or room.type == &"boss" or room.tpl == &"drydock")

## Where the crest is now, or -1 while the water is calm.
func crest() -> float:
	if not tidal() or tide_t < tide_every(): return -1.0
	var u := (tide_t - tide_every()) / TIDE_CROSS * W
	return u if tide_dir > 0.0 else W - u

func tide_warning() -> float:
	return clampf((tide_t - tide_every() + TIDE_WARN) / TIDE_WARN, 0.0, 1.0) if tidal() and tide_t < tide_every() else 0.0

## Anything solid just upstream breaks the wave.
func sheltered(p: Vector2) -> bool:
	for k: float in [0.7, 1.3, 1.9]:
		var q := p - Vector2(tide_dir * k, 0)
		# The outer walls do not count: that is where the wave comes from.
		if q.x >= 1.0 and q.x < W - 1.0 and solid(tile(q)): return true
	return false

func _step_tide(dt: float) -> void:
	if not tidal(): return
	var every := tide_every(); var was := crest(); var before := tide_t
	tide_t += dt
	if before < every - TIDE_WARN and tide_t >= every - TIDE_WARN:
		tide_dir = 1.0 if room.tpl == &"drydock" else -tide_dir
		emit(&"bell", Vector2(1.0 if tide_dir > 0.0 else W - 1.0, 6.5))
	if before < every and tide_t >= every: emit(&"tide", Vector2(11, 6.5))
	var now := crest()
	if now >= 0.0:
		if was < 0.0: was = 0.0 if tide_dir > 0.0 else float(W)
		var lo := minf(was, now); var hi := maxf(was, now); var push := Vector2(tide_dir, 0)
		for h in heroes:
			if not h.alive() or h.surge > 0.0 or h.pos.x < lo or h.pos.x >= hi or h.z > 0.25 or h.state in [&"dodge", &"held", &"fall", &"thrown", &"pinched"]: continue
			if h.carry is Hero or h.has(&"anchor") or sheltered(h.pos): emit(&"brace", h.pos, {slot = h.slot}); continue
			h.surge = 0.45; h.surge_to = push; emit(&"swept", h.pos, {slot = h.slot})
		for e: Foe in foes.duplicate():
			if not e.active() or e.held_by or e.air or e.pos.x < lo or e.pos.x >= hi: continue
			if e.kind == &"hermit" and e.state == &"shell": BossLogic.crack(self, e); continue
			# Crabs dig their feet in, and bats are above all this.
			if e.boss or e.kind == &"crab" or e.kind == &"bat" or sheltered(e.pos): continue
			e.kick = push * 28.0; e.burn = 0
		for o in room.things:
			if o.held_by or o.air or o.pos.x < lo or o.pos.x >= hi or o.data == &"home": continue
			if o.kind == &"barrel" and o.on: o.surge = 3.0; o.surge_to = push
			elif o.kind in [&"bomb", &"skull", &"chicken"] and not sheltered(o.pos): o.surge = 0.45; o.surge_to = push
	if tide_t >= every + TIDE_CROSS: tide_t = 0.0
	for h in heroes: if h.surge > 0.0 and h.alive() and not h.air: h.surge -= dt; move(h, h.surge_to * 7.8 * dt, true)
	for o in room.things:
		if o.surge <= 0.0 or o.held_by: continue
		o.surge -= dt
		if o.kind != &"barrel": move(o, o.surge_to * 7.8 * dt, true); continue
		# Barrels float: they ride all the way over, and come back if they miss.
		var wet := pit(tile(o.pos))
		if move(o, o.surge_to * 7.0 * dt): o.surge = 0.0
		if wet and not pit(tile(o.pos)) : o.surge = minf(o.surge, 0.12)
		elif not wet and not pit(tile(o.pos)) and o.surge < 2.5: o.surge = 0.0

## Float every barrel into a dock on the far bank.
func _step_docks() -> void:
	var docks := room.things.filter(func(o: Thing) -> bool: return o.kind == &"dock" and not o.dead)
	var barrels := room.things.filter(func(o: Thing) -> bool: return o.kind == &"barrel" and not o.dead)
	if room_t <= TICK * 1.5:
		for i in range(2 if heroes.size() < 2 else 3, docks.size()): docks[i].dead = true
	docks = docks.filter(func(o: Thing) -> bool: return not o.dead)
	for o: Thing in barrels:
		if o.data == &"home" or o.held_by or o.air: continue
		for d: Thing in docks:
			if d.on or absf(o.pos.y - d.pos.y) > 0.8 or absf(o.pos.x - d.pos.x) > 0.8: continue
			d.on = true; o.data = &"home"; o.surge = 0.0; o.pos = d.pos; puzzle_started = true; emit(&"dock", o.pos); break
		if o.data != &"home" and o.surge <= 0.0 and (pit(tile(o.pos)) or o.pos.x > 14.0):
			emit(&"splash", o.pos); o.on = false; o.pos = Vector2(1.6 + rng.randi() % 3 * 0.9, pick([3.5, 6.0, 8.4, 10.6])); emit(&"poof", o.pos)
	if docks.all(func(d: Thing) -> bool: return d.on):
		room.cleared = true; fields.clear(); add_thing(&"chest", Vector2(4.5, 6.5), &"key"); emit(&"solved", Vector2(4.5, 6.5))

# --- mirrors -------------------------------------------------------------------------------------------------------
func mirror_mate(o: Thing) -> Thing:
	for q in room.things: if q != o and q.kind == &"mirror" and q.data == o.data: return q
	return null

func mirror_at(p: Vector2) -> Thing:
	if floor_n != GameData.MANOR: return null
	for o in room.things: if o.kind == &"mirror" and o.pos.distance_to(p) < 0.62: return o
	return null

## Step on a mirror and you come out of its twin, still going the same way. You have to step off before it works again.
func _step_mirrors() -> void:
	if floor_n != GameData.MANOR or scene != &"dungeon": return
	var through := func(id: int, p: Vector2) -> Vector2:
		var o := mirror_at(p)
		if not o: if warped.has(id) and warped[id] < time: warped.erase(id)
		if not o or warped.has(id): return Vector2.INF
		var m := mirror_mate(o)
		if not m: return Vector2.INF
		warped[id] = time + 0.65; emit(&"warp", p, {to = m.pos, s = o.data})
		return m.pos + (p - o.pos) * 0.5
	for h in heroes:
		if not h.alive() or h.held_by or h.state in [&"fall", &"pinched"] or h.z > 1.6: continue
		var at: Vector2 = through.call(h.id, h.pos)
		if at != Vector2.INF: h.pos = at; h.iframes = maxf(h.iframes, 0.45); fields.clear()
	for e in foes:
		if not e.active() or e.held_by or e.kind == &"reflection" or (e.boss and (e.state != &"attack2" or e.glass)): continue
		var at: Vector2 = through.call(e.id, e.pos)
		if at != Vector2.INF:
			if e.boss: at.y = BossLogic._room_for(at).y
			e.pos = at
			if e.boss:
				# She picks somebody near the way out, and shows it before she moves again.
				var near := targets(); near.sort_custom(func(a: Hero, b: Hero) -> bool: return a.pos.distance_to(at) < b.pos.distance_to(at))
				if not near.is_empty(): e.aim = (near[0].pos - at).angle()
				e.face = e.aim; e.glass = true; e.enter(&"windup2", 0.55); emit(&"windup", e.pos, {s = e.kind})
	for o in room.things:
		if o.held_by or not o.air: continue
		var at: Vector2 = through.call(o.id, o.pos)
		if at != Vector2.INF: o.pos = at
	for s in shots:
		if s.has("warped"): continue
		var at: Vector2 = through.call(s.id, s.pos)
		if at != Vector2.INF: s.pos = at; s.warped = true

## At Trouble 4 and up the ceiling joins in with every boss.
func _step_trouble(dt: float) -> void:
	if trouble() >= 4 and room.type == &"boss" and not room.cleared and room_t > 6.0 and fmod(room_t, 6.0) < dt:
		for q in targets(): zone(&"glob", q.pos, 1.0, 1.3, 1, {from = q.pos})

func nested(p: Vector2) -> bool:
	return room.things.any(func(o: Thing) -> bool: return o.kind == &"nest" and absf(o.pos.x - p.x) < 3.4 and absf(o.pos.y - p.y) < 1.6)

func twin(e: Foe) -> Foe:
	for o in foes: if o.kind == GameData.TWIN.get(e.kind, &"") and o.state != &"dead": return o
	return null

func _step_shots(dt: float) -> void:
	for s in shots:
		s.life -= dt
		# Nothing seeks anybody while the Countess plays her trick: that would give the answer away.
		if s.kind == &"bolt" and not tricked():
			var best: Foe = null; var bd := 3.6
			for e in foes: if e.active() and e.pos.distance_to(s.pos) < bd: best = e; bd = e.pos.distance_to(s.pos)
			if best: s.vel = s.vel.lerp((best.pos - s.pos).normalized() * s.vel.length(), minf(1.0, dt * 7.0))
		s.pos += s.vel * dt
		if solid(tile(s.pos)): s.life = 0.0; emit(&"tink", s.pos); continue
		if s.foe:
			for h in heroes:
				if h.targetable() and h.state != &"held" and h.state != &"thrown" and h.pos.distance_to(s.pos) < h.r + s.r and (Combat.ice_hero(self, h, s) if s.kind == &"snowball" else Combat.hurt_hero(self, h, s.dmg, s.pos - s.vel, 5.0)): s.life = 0.0; break
			continue
		for h in heroes: if h.ice > 0.0 and h != s.owner and h.pos.distance_to(s.pos) < h.r + s.r + 0.2: Combat.thaw(self, h, s.owner); s.life = 0.0
		if not s.fire and s.kind != &"wave":
			for o in room.things:
				if o.kind == &"brazier" and o.pos.distance_to(s.pos) < 0.75:
					s.fire = true; s.dmg += 1.5; emit(&"ignite", s.pos)
					if s.owner: s.owner.stats.combos += 1
		for e in foes:
			if s.hit.has(e.id) or not e.active() or e.held_by or e.pos.distance_to(s.pos) > e.r + s.r + 0.08: continue
			s.hit[e.id] = true
			Combat.hurt_foe(self, e, s.dmg, {by = s.owner, fire = s.fire, heavy = s.heavy, from = s.pos - s.vel * 0.1, kick = s.vel.normalized() * 4.0})
			if s.kind == &"note": _next_note(s, e)
			s.pierce -= 1
			if s.pierce < 0: s.life = 0.0; break
		if s.life <= 0.0: continue
		for o in room.things:
			if o.dead or s.hit.has(o.id) or o.pos.distance_to(s.pos) > o.r + s.r: continue
			if o.kind == &"pot" and not o.held_by:
				s.hit[o.id] = true
				Combat.break_pot(self, o, s.owner)
				if s.pierce <= 0: s.life = 0.0
			elif o.kind == &"gong": s.hit[o.id] = true; Combat.ring(self, o); s.life = 0.0
			elif o.kind == &"dummy": s.hit[o.id] = true; Combat.hit_dummy(self, o, s.dmg, s.owner); s.life = 0.0
	shots = shots.filter(func(s: Dictionary) -> bool: return s.life > 0.0)

## A bard's note hops on to whoever is nearest and has not heard it yet.
func tricked() -> bool: return foes.any(func(e: Foe) -> bool: return e.kind == &"countess" and e.state == &"mimic")

func _next_note(s: Dictionary, e: Foe) -> void:
	if tricked(): return
	var best: Foe = null; var bd := 4.8
	for o in foes: if o.active() and not s.hit.has(o.id) and not o.held_by and o.pos.distance_to(e.pos) < bd: best = o; bd = o.pos.distance_to(e.pos)
	if best: s.vel = (best.pos - s.pos).normalized() * s.vel.length(); s.life = 0.6; emit(&"note", s.pos)

static func ring_radius(z: Dictionary) -> float:
	return z.r + z.t * 6.2

func _step_zones(dt: float) -> void:
	for z: Dictionary in zones.duplicate():
		z.t += dt
		match z.kind:
			&"ring":
				for h in heroes:
					if h.targetable() and not z.hit.has(h.id) and h.z < 0.25 and absf(h.pos.distance_to(z.pos) - ring_radius(z)) < 0.35: z.hit[h.id] = true; Combat.hurt_hero(self, h, z.dmg, z.pos)
			&"steam":
				for h in heroes:
					if not h.targetable(): continue
					var o: Vector2 = (h.pos - z.pos).rotated(-z.a).abs()
					if o.length() < 3.4 and minf(o.x, o.y) < 0.42: Combat.hurt_hero(self, h, z.dmg, z.pos, 6.0)
			&"fire":
				for h in heroes: if h.targetable() and h.pos.distance_to(z.pos) < z.r: Combat.hurt_hero(self, h, z.dmg, z.pos, 3.0)
				if crest() >= 0.0 and absf(crest() - z.pos.x) < 0.5: z.t = z.dur
				for e in foes: if not e.boss and e.burn <= 0 and e.active() and e.pos.distance_to(z.pos) < z.r: e.burn = 3
		if z.t < z.dur: continue
		match z.kind:
			&"slam", &"glob":
				if z.dmg:
					emit(&"smash" if z.kind == &"slam" else &"splat", z.pos, {r = z.r})
					for h in heroes: if h.targetable() and h.pos.distance_to(z.pos) < z.r: Combat.hurt_hero(self, h, z.dmg, z.pos, 9.0 if z.kind == &"slam" else 4.0)
			&"spawn":
				var e := add_foe(z.spawn, z.pos, GameData.PARTY_FOE_HP[maxi(0, heroes.size() - 1)] * (1.0 + 0.16 * depth) * (1.0 + GameData.TROUBLE_FOE * trouble()))
				if z.get("champ", false): e.champ = true; e.max_hp = roundf(e.max_hp * 2.2); e.hp = e.max_hp; e.r *= 1.2; emit(&"champ", z.pos)
				if z.get("weak", false): e.max_hp = 1.0; e.hp = 1.0
				emit(&"spawn", z.pos)
	zones = zones.filter(func(z: Dictionary) -> bool: return z.t < z.dur)

func _step_pickups(dt: float) -> void:
	var ps := living(); var calm := room.cleared and foes.is_empty()
	for k in room.pickups:
		k.t += dt
		if k.z > 0.0 or k.vz > 0.0:
			k.pos += k.vel * dt; k.z += k.vz * dt; k.vz -= 16.0 * dt
			if k.z <= 0.0: k.z = 0.0; k.vz = -k.vz * 0.4 if k.vz < -2.0 else 0.0; k.vel *= 0.5
		k.pos = k.pos.clamp(Vector2(1.2, 1.2), Vector2(W - 1.2, H - 1.2))
		if k.t < 0.45: continue
		var h: Hero = null; var d := 1e9
		for q in ps: if (k.kind != &"heart" or q.hp < q.max_hp) and q.pos.distance_to(k.pos) < d: h = q; d = q.pos.distance_to(k.pos)
		if not h: continue
		var reach := 40.0 if calm else 7.0 if h.has(&"magnet") else 2.4
		if d < reach: k.pos = k.pos.move_toward(h.pos, (5.0 + (reach - d) * 1.2 + k.t * 2.0) * dt)
		if d > 0.5: continue
		k.gone = true
		match k.kind:
			&"gem":
				var n: int = k.value * (2 if h.has(&"magnet") and chance(0.5) else 1)
				meta.gems += n; run_gems += n; h.stats.gems += n; emit(&"gem", h.pos, {slot = h.slot})
			&"heart":
				if h.has(&"soup"):
					for q in ps: Combat.heal(self, q, k.value)
				else: Combat.heal(self, h, k.value)
			&"key": keys += 1; emit(&"key", h.pos, {slot = h.slot})
	room.pickups = room.pickups.filter(func(k: Dictionary) -> bool: return not k.gone)

func spikes_up() -> bool: return fmod(time, 3.2) > 2.1
func spikes_warn() -> bool: return fmod(time, 3.2) > 1.5 and not spikes_up()

func _step_things(dt: float) -> void:
	for o: Thing in room.things.duplicate():
		if o.dead: continue
		if o.kind == &"bomb":
			o.t -= dt
			if o.t <= 0.0:
				if o.held_by: o.pos = o.held_by.pos; o.held_by.carry = null; o.held_by = null
				o.dead = true; Combat.explode(self, o.pos, o.thrower); continue
		if o.air: Combat.fly(self, o, dt)
		match o.kind:
			&"plant": if o.on: o.t -= dt; if o.t <= 0.0: o.on = false; emit(&"poof", o.pos)
			&"dummy": o.t = maxf(0.0, o.t - dt)
			&"chicken":
				if not o.held_by and not o.air and o.data != &"home":
					o.t -= dt
					if o.t <= 0.0: o.t = rng.randf_range(0.5, 2.2); o.face = rng.randf() * TAU; o.n = 1 if chance(0.5) else 0
					if o.n: move(o, Vector2.from_angle(o.face) * 1.2 * dt, true)
	room.things = room.things.filter(func(o: Thing) -> bool: return not o.dead)
	_step_belts(dt)
	if spikes_up():
		for h in heroes: if h.targetable() and h.z < 0.1 and h.state != &"held" and tile(h.pos) == SPIKE: Combat.hurt_hero(self, h, 1, h.pos - Vector2.from_angle(h.face), 3.0)
		for e in foes: if e.z < 0.1 and e.kind != &"bat" and not e.held_by and tile(e.pos) == SPIKE and not e.air_hits.has(-1): e.air_hits[-1] = true; Combat.hurt_foe(self, e, 5, {heavy = true, by = e.last_hit, raw = true})
	else: for e in foes: e.air_hits.erase(-1)

## Belts carry whatever stands on them, but never tip anybody into a pit.
func _step_belts(dt: float) -> void:
	if floor_n != 4 or scene == &"town": return
	# An anchor is stronger than any belt.
	var drag := func(e: Ent) -> void:
		var t := tile(e.pos)
		if t == BELT_E or t == BELT_W: move(e, Vector2(BELT_SPEED * dt * (1.0 if t == BELT_E else -1.0), 0), true)
	for h in heroes: if h.targetable() and h.z < 0.1 and not h.held_by and not h.air and not h.has(&"anchor"): drag.call(h)
	for e in foes: if e.active() and not e.boss and e.kind != &"bat" and not e.held_by and not e.air: drag.call(e)
	for o in room.things: if (o.kind == &"bomb" or o.kind == &"skull") and not o.held_by and not o.air: drag.call(o)

func step(inputs: Array[HeroInput], dt := TICK) -> void:
	time += dt; scene_t += dt
	if not trans.is_empty():
		trans.t += dt
		if not trans.done and trans.t >= trans.dur / 2.0:
			trans.done = true
			match trans.scene:
				&"dungeon": start_run()
				&"town": enter_town()
				&"floor":
					floor_n = trans.to; depth += 1
					for h in heroes:
						if not h.alive(): Combat.revive(self, h, 2, null, h.safe)
						Combat.heal(self, h, 4)
					start_floor()
				_: enter_room(rooms[trans.to], trans.dir)
		if not trans.is_empty() and trans.t >= trans.dur: trans = {}
		return
	if scene == &"over" or (scene == &"victory" and scene_t > 2.0):
		for h in heroes:
			var i := inputs[h.slot]
			if scene_t > 3.0 and (i.attack or i.grab) and not (h.prev.attack or h.prev.grab): trans = {t = 0.0, dur = 0.9, dir = &"", to = 0, done = false, scene = &"town"}
			h.prev.copy_from(i)
		if scene == &"over": return
	if hitstop > 0.0: hitstop -= dt; return
	if scene == &"dungeon": run_time += dt
	for h in heroes: HeroLogic.step(self, h, inputs[h.slot], dt)
	for e: Foe in foes.duplicate(): FoeLogic.step(self, e, dt)
	foes = foes.filter(func(e: Foe) -> bool: return e.state != &"dead" or e.t < e.dur)
	_step_shots(dt); _step_zones(dt); _step_things(dt); _step_tide(dt); _step_mirrors(); _step_pickups(dt)
	# Friends jostle rather than overlap.
	for a in heroes:
		for b in heroes:
			if a.id >= b.id or not a.alive() or not b.alive() or a.z > 0.2 or b.z > 0.2: continue
			var d := a.pos.distance_to(b.pos)
			if d < 0.95 and d > 0.01: var k := (a.pos - b.pos) / d * (0.95 - d) * 0.12; move(a, k, true); move(b, -k, true)
	if scene == &"dungeon":
		_step_room(dt); _step_trouble(dt)
		if not heroes.is_empty() and living().is_empty():
			wipe_t += dt
			if heroes.size() == 1 and winds > 0:
				if wipe_t > 1.3: winds -= 1; wipe_t = 0.0; Combat.revive(self, heroes[0], 6, null, heroes[0].safe); emit(&"wind", heroes[0].pos, {slot = heroes[0].slot})
			elif wipe_t > 1.4: scene = &"over"; scene_t = 0.0; wipe_t = 0.0; emit(&"over", Vector2.ZERO)
		else: wipe_t = 0.0
	if scene != &"victory" and scene != &"over": _step_exits(dt)
