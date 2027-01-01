extends SceneTree
## Every party can settle on a way down, and every mirror lets you through and back. godot --headless --path game -s tests/forks.gd
var bad := 0
var tried := 0
func _init() -> void:
	for start in [0, 2]:
		# How many stand at the first stairs, how many at the second, and how many at neither.
		for v: Array in [[1, 0, 0], [0, 1, 0], [2, 0, 0], [1, 1, 0], [2, 1, 0], [1, 2, 0], [2, 2, 0], [1, 3, 0], [3, 0, 1], [0, 3, 1]]: _vote(start, v)
	for id: StringName in [&"ballroom", &"library", &"chasm", &"sender", &"countess"]: _mirrors(id)
	_riders(); _bards(); _lunge()
	print("forks: %d tried, %d problems" % [tried, bad]); quit(1 if bad else 0)

func _fail(s: String) -> void: bad += 1; print("  ", s)

func _idle() -> Array[HeroInput]:
	var l: Array[HeroInput] = []
	for i in 4: l.append(HeroInput.new())
	return l

func _vote(start: int, v: Array) -> void:
	tried += 1
	var w := World.new(start + 3); var n: int = v[0] + v[1] + v[2]
	for i in n: w.add_hero(i, &"knight")
	w.start_run(); w.floor_n = start; w.depth = start; w.start_floor()
	for r in w.rooms: if r.type == &"boss": w.enter_room(r, &"n")
	w.foes.clear(); w.room.cleared = true; w._clear_room()
	for h in w.heroes: HeroLogic._use(w, h, w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"pedestal" and not o.on)[0])
	var ways := w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"stairs")
	if ways.size() != 2: _fail("floor %d has %d ways down" % [start + 1, ways.size()]); return
	var to := [ways[0].n, ways[1].n]
	for tick in 900:
		if w.floor_n != start: break
		if w.trans.is_empty():
			for i in n: w.heroes[i].pos = (ways[0].pos if i < v[0] else ways[1].pos if i < v[0] + v[1] else Vector2(11, 9)) + Vector2(0.2 * i - 0.3, 0)
		w.step(_idle()); w.events.clear()
	if w.floor_n == start: _fail("floor %d: nobody left with votes %s" % [start + 1, v]); return
	if not w.floor_n in to: _fail("floor %d led to %d" % [start + 1, w.floor_n])
	if v[0] != v[1] and w.floor_n != (to[0] if v[0] > v[1] else to[1]): _fail("floor %d: votes %s were not followed" % [start + 1, v])

func _mirrors(id: StringName) -> void:
	for s in 30:
		var w := World.new(s + 1); w.add_hero(0, &"knight"); w.start_run(); w.floor_n = GameData.MANOR; w.depth = 3; w.start_floor()
		var rm: Room = null
		for r in w.rooms: if r.tpl == id or r.type == id or (id == &"countess" and r.type == &"boss"): rm = r
		if not rm: continue
		tried += 1
		w.enter_room(rm, &"n")
		# The boss sleeps through this; without her the room is won and the glass goes dark.
		for e in w.foes: e.enter(&"stun", 99.0); e.pos = Vector2(11, 6.5)
		var h := w.heroes[0]
		for m: Thing in rm.things.filter(func(o: Thing) -> bool: return o.kind == &"mirror"):
			var mate := w.mirror_mate(m)
			if not mate: _fail("%s: a mirror leads nowhere" % id); continue
			for there: Thing in [m, mate]:
				var out := w.mirror_mate(there)
				w.warped.clear(); h.state = &"normal"; h.pos = there.pos; h.hp = h.max_hp; w.zones.clear()
				if id != &"countess": w.foes.clear()
				w.step(_idle()); w.events.clear()
				if h.pos.distance_to(out.pos) > 0.7: _fail("%s: a mirror did not let the hero through" % id)
				elif w._bad(h.pos, h.r, true): _fail("%s: a mirror comes out in a wall or a pit" % id)
		return
	_fail("never met %s" % id)

## Somebody carried to the stairs has not voted for them.
func _riders() -> void:
	tried += 1
	var w := World.new(3)
	for i in 3: w.add_hero(i, &"knight")
	w.start_run(); w.start_floor()
	for r in w.rooms: if r.type == &"boss": w.enter_room(r, &"n")
	w.foes.clear(); w.room.cleared = true; w._clear_room()
	var o: Thing = w.room.things.filter(func(q: Thing) -> bool: return q.kind == &"stairs")[0]
	for h in w.heroes: h.pos = o.pos
	w.heroes[1].held_by = w.heroes[0]; w.heroes[2].z = 1.0
	if w.voters(o).size() != 1: _fail("a carried or flying hero counts as a vote")

## Two Bards taking turns cannot keep a foe on its knees.
func _bards() -> void:
	tried += 1
	var w := World.new(4); w.add_hero(0, &"bard"); w.add_hero(1, &"bard"); w.start_run(); w.start_floor()
	for r in w.rooms: if r.type == &"fight": w.enter_room(r, &"n"); break
	w.foes.clear(); w.zones.clear(); w.wave = 99
	var e := w.add_foe(&"skeleton", Vector2(11, 6), 999.0); var still := 0; var chords := 0
	for tick in 1200:
		var inputs := _idle()
		for i in 2: w.heroes[i].hp = 10; w.heroes[i].pos = Vector2(10.3 + i * 1.4, 6); inputs[i].skill = tick % 10 == i * 5
		w.step(inputs); e.pos = Vector2(11, 6)
		chords += w.events.filter(func(v: Dictionary) -> bool: return v.type == &"skill").size(); w.events.clear()
		if e.state == &"stun": still += 1
	if chords < 4 or chords > 8 or still > 480: _fail("two Bards played %d chords in 20 s and stunned a foe for %.1f s" % [chords, still / 60.0])

## Out of the mirror, the Countess stands still and shows her line first.
func _lunge() -> void:
	tried += 1
	var w := World.new(6); w.add_hero(0, &"knight"); w.start_run(); w.floor_n = GameData.MANOR; w.depth = 3; w.start_floor()
	for r in w.rooms: if r.type == &"boss": w.enter_room(r, &"n")
	# Bosses keep off the far wall, so she goes in at the near side.
	var e := w.foes[0]; var m: Thing = w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"mirror" and o.pos.y > 6.0)[0]
	w.heroes[0].pos = Vector2(11, 8); e.pos = m.pos; e.enter(&"attack2", 0.75)
	w.step(_idle()); var aim := e.aim; var at := e.pos; var waited := 0
	while e.state == &"windup2" and waited < 200:
		w.heroes[0].pos = Vector2(11 + sin(waited * 0.2), 8); w.step(_idle()); waited += 1
		if e.state == &"windup2" and (not is_equal_approx(e.aim, aim) or e.pos.distance_to(at) > 0.2): _fail("the Countess moved off her line"); break
	if waited < 27: _fail("the Countess gave %.2f s of warning after a mirror" % (waited / 60.0))
