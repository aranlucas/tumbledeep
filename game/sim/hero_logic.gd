class_name HeroLogic
## What the four buttons do.

static func _spend(h: Hero, cost: float) -> bool:
	if h.winded: return false
	h.stamina -= cost; h.regen_wait = 0.4
	if h.stamina <= 0.0: h.stamina = 0.0; h.winded = true
	return true

## Long enough that two Bards cannot keep a room stunned between them.
const CHORD := 6.0
static func _tuned(w: World, h: Hero) -> bool:
	if h.chord_cd <= 0.0 or h.kind != &"bard": return true
	h.buf = &""; w.emit(&"untuned", h.pos, {slot = h.slot})
	return false

static func skill_cost(w: World, h: Hero) -> float:
	return GameData.HEROES[h.kind].skill * (0.75 if w.level(&"tailor") >= 2 else 1.0)

## Turn a sloppy thumbstick into the shot the player meant.
static func _assist(w: World, h: Hero, reach: float, cone: float) -> void:
	# Which Countess to hit is for the player to say.
	if w.tricked(): cone = minf(cone, 0.21)
	var best: Foe = null; var bs := 1e9
	for e in w.foes:
		if not e.active() or e.held_by: continue
		var d := h.pos.distance_to(e.pos) - e.r; var a := absf(angle_difference(h.face, (e.pos - h.pos).angle()))
		if d > reach or a > cone: continue
		if d + a * 4.0 < bs: bs = d + a * 4.0; best = e
	if best: h.face = (best.pos - h.pos).angle()

static func _strike(w: World, h: Hero) -> void:
	var d := Vector2.from_angle(h.face); var fin := h.combo == 2
	match h.kind:
		&"knight": Combat.sweep(w, h, 1.75 if fin else 1.5, 3.4 if fin else 2.3, 5.0 if fin else 3.0, {heavy = fin}, 11.0 if fin else 4.0)
		&"reaper": Combat.sweep(w, h, 2.2, 3.7, 6.5 if fin else 4.2, {heavy = fin}, 8.0 if fin else -2.0)
		&"ranger": w.shoot({kind = &"arrow", pos = h.pos + d * 0.5, vel = d * 17.0, r = 0.22, dmg = 4.0 if fin else 2.4, pierce = 2 if fin else 0, heavy = fin, life = 0.75, owner = h})
		&"mage": w.shoot({kind = &"bolt", pos = h.pos + d * 0.5, vel = d * 11.0, r = 0.3, dmg = 4.0 if fin else 2.7, heavy = fin, life = 0.7, owner = h})
		# A note: weak on its own, but it skips from foe to foe.
		&"bard": w.shoot({kind = &"note", pos = h.pos + d * 0.5, vel = d * 12.0, r = 0.28, dmg = 4.2 if fin else 2.4, pierce = 3 if fin else 2, heavy = fin, life = 0.62, owner = h})
	if fin and h.has(&"echo"): w.shoot({kind = &"wave", pos = h.pos + d, vel = d * 12.0, r = 0.8, dmg = 4.0, pierce = 9, life = 0.6, owner = h})
	w.emit(&"swing", h.pos, {slot = h.slot, a = h.face, n = h.combo, s = h.kind, z = h.z})

static func _skill(w: World, h: Hero) -> void:
	w.emit(&"skill", h.pos, {slot = h.slot, a = h.face, s = h.kind, z = h.z})
	match h.kind:
		&"knight": Combat.sweep(w, h, 2.4, 7.0, 6.0, {heavy = true, stun = 1.2}, 9.0)
		&"ranger":
			for i in range(-2, 3):
				var d := Vector2.from_angle(h.face + i * 0.16)
				w.shoot({kind = &"arrow", pos = h.pos + d * 0.5, vel = d * 19.0, r = 0.25, dmg = 3.0, pierce = 5, life = 0.75, owner = h})
		&"mage":
			for e: Foe in w.foes.duplicate(): if e.pos.distance_to(h.pos) < 3.1 + e.r: Combat.hurt_foe(w, e, 2.0, {by = h, freeze = 2.8, kick = (e.pos - h.pos).normalized() * 3.0})
		&"reaper":
			for e: Foe in w.foes.duplicate():
				var d := e.pos.distance_to(h.pos)
				if d < 4.8 + e.r and Combat.hurt_foe(w, e, 3.0, {by = h, stun = 0.8}) and not e.boss and e.kind != &"spitter": e.kick = (h.pos - e.pos).normalized() * maxf(0.0, d - 1.1) * 8.2
			for o in w.room.things: if o.kind == &"skull" and not o.held_by and o.pos.distance_to(h.pos) < 4.8: o.pos = h.pos + Vector2.from_angle(h.face) * 0.6
		&"bard":
			# A power chord: friends get their breath back and a spring in their step, foes cover their ears.
			h.chord_cd = CHORD
			for q in w.living():
				if q.pos.distance_to(h.pos) > 5.0: continue
				if q.pep <= 0.0: q.pep = 5.0
				w.emit(&"pep", q.pos, {slot = q.slot, id = q.id})
				if q != h: q.stamina = q.max_stamina; q.winded = false
			for e: Foe in w.foes.duplicate(): if e.pos.distance_to(h.pos) < 2.6 + e.r: Combat.hurt_foe(w, e, 2.0, {by = h, stun = 0.9, kick = (e.pos - h.pos).normalized() * 5.0})
	if h.has(&"storm"):
		var near := w.foes.filter(func(e: Foe) -> bool: return e.active() and e.pos.distance_to(h.pos) < 6.0)
		near.sort_custom(func(a: Foe, b: Foe) -> bool: return a.pos.distance_to(h.pos) < b.pos.distance_to(h.pos))
		for e: Foe in near.slice(0, 3): w.emit(&"zap", e.pos, {from = h.pos}); Combat.hurt_foe(w, e, 4.0, {by = h})

## The best thing Grab would act on right now: {ent, label, act}
static func grab_target(w: World, h: Hero) -> Dictionary:
	var best := {}; var bs := [1e9]
	var consider := func(e: Ent, label: String, act: StringName, bias: float, reach := 1.0) -> void:
		var d := h.pos.distance_to(e.pos) - e.r
		if d > reach: return
		var s := d + absf(angle_difference(h.face, (e.pos - h.pos).angle())) * 0.35 + bias
		if s < bs[0]: bs[0] = s; best.ent = e; best.label = label; best.act = act
	for o in w.room.things:
		if o.dead or o.held_by or o.air or absf(o.pos.x - h.pos.x) > 3.0 or absf(o.pos.y - h.pos.y) > 3.0: continue
		match o.kind:
			&"skull": consider.call(o, "Rescue!", &"lift", -2.0, 1.2)
			&"pot", &"chicken": if o.data != &"home": consider.call(o, "Lift", &"lift", 0.0)
			&"barrel": if o.data != &"home" and o.surge <= 0.0: consider.call(o, "Lift", &"lift", 0.0)
			&"board":
				if int(w.meta.get("peak", 0)) > 0: consider.call(o, "Trouble %d: %s" % [w.trouble(), GameData.TROUBLE[w.trouble()].name], &"use", 0.0, 1.3)
				else: consider.call(o, "Win a run to unlock Trouble", &"no", 0.0, 1.3)
			&"bomb": consider.call(o, "Lift", &"lift", -0.5)
			&"plant": if not o.on: consider.call(o, "Bomb", &"lift", -0.4)
			&"chest": if not o.on: consider.call(o, "Open", &"use", -1.0)
			&"pedestal": if not o.on: consider.call(o, "Take", &"use", -1.0)
			&"stand":
				if GameData.UNLOCK.has(o.data) and w.level(GameData.UNLOCK[o.data]) < 1: consider.call(o, "Needs the %s" % GameData.BUILDINGS[GameData.UNLOCK[o.data]].name, &"no", 0.0)
				elif h.kind != o.data: consider.call(o, "Be the %s" % GameData.HEROES[o.data].name, &"use", -0.5)
			&"plot":
				if w.level(o.data) < 3: consider.call(o, "Hold to give gems", &"pour", 0.2, 1.6)
	for e in w.foes: if (e.state == &"stun" or e.state == &"frozen" or (e.kind == &"puffer" and e.state == &"attack")) and GameData.GRABBABLE.has(e.kind) and not e.held_by and not e.air: consider.call(e, "Grab", &"lift", -0.6, 0.9)
	# Friends come strictly last, so nobody is kidnapped by someone reaching for a pot. Only things right behind you give way.
	if best.has("ent") and absf(angle_difference(h.face, (best.ent.pos - h.pos).angle())) < 2.0: return best
	for q in w.heroes: if q != h and not q.held_by and q.lift_cd <= 0.0 and not q.carry and (q.state == &"normal" or q.state == &"attack" or q.state == &"iced"): consider.call(q, "Lift friend", &"lift", 0.45, 0.75)
	return best

static func _lift(w: World, h: Hero, ent: Ent) -> void:
	var e := ent
	if e is Thing and e.kind == &"plant":
		e.on = true; e.t = 5.0
		e = w.add_thing(&"bomb", ent.pos); e.t = 2.8
		w.emit(&"fuse", ent.pos)
	if e is Thing and e.kind == &"barrel": e.on = true
	if e is Hero: e.state = &"held"; e.t = 0.0; e.kick = Vector2.ZERO; e.held_atk = 0.0; e.z = 1.15
	if e is Foe:
		if e.state != &"frozen": e.state = &"held"
		e.kick = Vector2.ZERO
	e.held_by = h; e.air = false; h.carry = e
	w.emit(&"lift", h.pos, {slot = h.slot, s = e.cls})

static func throw_speed(h: Hero) -> float:
	return 12.5 if h.has(&"arms") else 9.6

## Facing, gently bent towards foes, altars (for skulls) and gongs.
static func throw_angle(w: World, h: Hero) -> float:
	var c := h.carry; var best := 0.4; var a := h.face
	if _heavy(c): return a
	var marks: Array = []
	if c is Thing and c.kind == &"skull": marks.append_array(w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"altar"))
	else:
		marks.append_array(w.foes.filter(func(e: Foe) -> bool: return e != c and e.active()))
		marks.append_array(w.room.things.filter(func(o: Thing) -> bool: return (o.kind == &"gong" and not o.on) or (_lands(c) and island_mark(w, o))))
	for m: Ent in marks:
		var d := absf(angle_difference(h.face, (m.pos - h.pos).angle()))
		if d < best and h.pos.distance_to(m.pos) < 8.0: best = d; a = (m.pos - h.pos).angle()
	return a

## The thing worth landing a friend, or a chicken, on in the island puzzles.
static func island_mark(w: World, o: Thing) -> bool:
	if w.room.cleared: return false
	if o.kind == &"nest": return true
	return (o.kind == &"chest" and not o.on and w.room.tpl == &"island") or (o.kind == &"plate" and w.room.tpl == &"plates" and absf(o.pos.x - 11.0) < 1.0 and absf(o.pos.y - 6.5) < 1.0)

## Barrels are set down with a shove rather than hurled.
static func _heavy(c: Ent) -> bool: return c is Thing and c.kind == &"barrel"
static func throw_lift(h: Hero) -> float: return 2.0 if _heavy(h.carry) else 3.4

static func _lands(c: Ent) -> bool: return c is Hero or (c is Thing and c.kind == &"chicken")

## A friend thrown at an island lands on it, rather than sailing over the far side.
static func throw_velocity(w: World, h: Hero) -> Vector2:
	var a := throw_angle(w, h); var v := 3.0 if _heavy(h.carry) else throw_speed(h)
	if _lands(h.carry):
		for o in w.room.things:
			if island_mark(w, o) and absf(angle_difference(a, (o.pos - h.pos).angle())) < 0.02: v = clampf(h.pos.distance_to(o.pos) / 0.647, v * 0.45, v * 1.1)
	return Vector2.from_angle(a) * v

static func throw_carry(w: World, h: Hero) -> void:
	var c := h.carry
	if not c: return
	var v := throw_velocity(w, h); var a := v.angle(); var lift := throw_lift(h)
	h.carry = null; c.held_by = null; c.pos = h.pos; c.z = 1.15
	if c is Hero: h.stats.friends += 1; c.stats.thrown += 1
	if c is Hero and h.has(&"cookie") and h.cookie_cd <= 0.0: h.cookie_cd = 15.0; Combat.heal(w, h, 1); Combat.heal(w, c, 1)
	if c is Foe and c.state != &"frozen": c.enter(&"thrown", 9.0)
	Combat.launch(w, c, v, lift, h)
	h.face = a; h.grab_cd = 0.2
	w.emit(&"throw", h.pos, {slot = h.slot, s = c.cls})

static func _use(w: World, h: Hero, o: Thing) -> void:
	match o.kind:
		&"chest":
			o.on = true; o.solid = false; w.fields.clear(); w.emit(&"chest", o.pos)
			if o.data == &"key": w.drop(&"key", o.pos + Vector2(0, 0.8)); w.room.cleared = true; w.fields.clear(); w.emit(&"solved", o.pos)
			for i in (8 if o.data == &"key" else 14 + 4 * w.depth): w.drop(&"gem", o.pos + Vector2(0, 0.6))
			for i in (2 if w.heroes.size() > 2 else 1): w.drop(&"heart", o.pos + Vector2(0, 0.6), 2)
		&"pedestal":
			if h.stats.get("relic_floor", -1) == w.floor_n: w.emit(&"deny", h.pos); return
			h.stats.relic_floor = w.floor_n
			o.on = true; h.relics.append(o.data); w.apply_levels(h)
			w.emit(&"relic", h.pos, {slot = h.slot, s = o.data})
		&"board":
			var t := (w.trouble() + 1) % (int(w.meta.get("peak", 0)) + 1)
			w.meta.trouble = t; w.emit(&"trouble", o.pos, {n = t})
		&"stand": h.kind = o.data; h.combo = 0; w.emit(&"outfit", h.pos, {slot = h.slot})

static func _pour(w: World, h: Hero, o: Thing, dt: float) -> void:
	var lv := w.level(o.data)
	if lv >= 3 or w.meta.gems <= 0: return
	h.pour += dt * 40.0
	while h.pour >= 1.0 and w.meta.gems > 0:
		h.pour -= 1.0; w.meta.gems -= 1; o.n += 1
		w.meta.plots[String(o.data)] = o.n
		if o.n % 2 == 0: w.emit(&"pour", h.pos, {to = o.pos})
		if o.n >= GameData.BUILDINGS[o.data].costs[lv]:
			w.meta.levels[String(o.data)] = lv + 1; o.n = 0; w.meta.plots[String(o.data)] = 0; h.pour = 0.0
			w.emit(&"built", o.pos, {s = o.data, n = lv + 1})
			for q in w.heroes: w.apply_levels(q, true)
			return

static func _ghost(w: World, h: Hero, i: HeroInput, hit: bool, dt: float) -> void:
	h.pos = (h.pos + i.move * 5.6 * dt).clamp(Vector2.ONE, Vector2(21, 12))
	if i.move: h.face = i.move.angle()
	h.ghost_cd -= dt
	var pot: Thing = null
	for o in w.room.things: if o.kind == &"pot" and not o.dead and not o.air and not o.held_by and o.pos.distance_to(h.pos) < 1.3 and (not pot or o.pos.distance_to(h.pos) < pot.pos.distance_to(h.pos)): pot = o
	h.prompt = "" if h.ghost_cd > 0.0 else "Haunt pot" if pot else "Boo!"
	if h.ghost_cd > 0.0 or not hit: return
	var foe: Foe = null
	for e in w.foes: if e.active() and (not foe or e.pos.distance_to(h.pos) < foe.pos.distance_to(h.pos)): foe = e
	if pot:
		var a := (foe.pos - pot.pos).angle() if foe and foe.pos.distance_to(pot.pos) < 9.0 else h.face
		Combat.launch(w, pot, Vector2.from_angle(a) * 11.0, 4.0, h); pot.z = 0.6
		h.ghost_cd = 0.8; w.emit(&"haunt", h.pos, {slot = h.slot})
	else:
		h.ghost_cd = 2.2; h.stats.boos += 1; w.emit(&"boo", h.pos, {slot = h.slot})
		# Rattling a living friend gives them their breath back.
		for q in w.living():
			if q.pos.distance_to(h.pos) < 1.9: q.stamina = q.max_stamina; q.winded = false; w.emit(&"rattle", q.pos, {slot = q.slot, id = q.id})
		for e in w.foes:
			if e.active() and not e.boss and e.pos.distance_to(h.pos) < 1.9:
				e.kick = (e.pos - h.pos).normalized() * 8.0
				if e.kind != &"bombug": e.enter(&"stun", 0.9)

## Walking stops at ledges; only dodges, throws and knockback can put you over one.
static func step(w: World, h: Hero, raw: HeroInput, dt: float) -> void:
	var i := h.inp; var was := h.prev
	was.copy_from(i); i.copy_from(raw)
	i.move = Vector2.ZERO if i.move.length() < 0.18 else i.move.limit_length()
	h.prompt = ""
	for b: StringName in [&"attack", &"skill", &"dodge", &"grab"]: if i.get(b) and not was.get(b): h.buf = b; h.buf_t = 0.18
	var tap := h.buf_t == 0.18
	h.buf_t -= dt
	if h.buf_t <= 0.0: h.buf = &""
	h.iframes = maxf(0.0, h.iframes - dt); h.grab_cd = maxf(0.0, h.grab_cd - dt); h.lift_cd = maxf(0.0, h.lift_cd - dt); h.held_atk = maxf(0.0, h.held_atk - dt)
	h.combo_wait -= dt; h.regen_wait -= dt
	h.pep = maxf(0.0, h.pep - dt); h.chord_cd = maxf(0.0, h.chord_cd - dt); h.pinch_cd = maxf(0.0, h.pinch_cd - dt); h.cookie_cd = maxf(0.0, h.cookie_cd - dt); h.whistle_cd = maxf(0.0, h.whistle_cd - dt)
	if h.regen_wait <= 0.0: h.stamina = minf(h.max_stamina, h.stamina + dt * 48.0 * (1.6 if h.has(&"lungs") else 1.0) * (1.6 if h.pep > 0.0 else 1.0) * (2.0 if w.scene == &"town" else 1.0))
	if h.winded and h.stamina > 30.0: h.winded = false
	if h.state == &"ghost": _ghost(w, h, i, tap and h.buf != &"dodge", dt); return
	if h.stop > 0.0: h.stop -= dt; return
	h.t += dt

	if h.gulp > 0.0:
		h.gulp -= dt; h.iframes = 1.5
		if h.gulp <= 0.0: Combat.belch(w, h)
		return
	if h.state == &"thrown": Combat.fly(w, h, dt); return
	if h.state == &"fall":
		if h.t < h.dur: return
		var friendly := h.thrower != null
		h.thrower = null; h.ice = 0.0; h.glide = Vector2.ZERO; h.safe = w.ashore(h.safe); h.pos = h.safe; h.state = &"normal"; h.iframes = 1.2; h.z = 0.0
		# Being thrown in is a joke; walking in stings, but never kills.
		if not friendly and w.scene == &"dungeon" and h.hp > 1: h.hp -= 1; w.emit(&"ouch", h.pos, {slot = h.slot, n = 1})
		return
	if h.state == &"held": _held(w, h, i); return
	if h.state == &"pinched":
		# In a crab's claw: mash out, or have a friend hit the crab.
		var c := h.pincher
		h.pinch -= dt + (0.3 if tap else 0.0); h.prompt = "Mash!"
		if c and c.state == &"hold" and h.pinch > 0.0:
			h.pos = c.pos + Vector2.from_angle(c.face) * (c.r + 0.35); h.z = 0.45
			return
		h.z = 0.0; h.pincher = null; h.state = &"normal"; h.iframes = 1.0; h.pinch_cd = 6.0
		h.pos = w.dry(h.pos)
		if c and c.state == &"hold": c.enter(&"idle"); c.cd = 1.6
		w.emit(&"unpinch", h.pos, {slot = h.slot})
		return
	if h.state == &"iced":
		# Mash to break out alone; the block slides if it is pushed.
		h.ice -= dt + (0.22 if tap else 0.0); h.prompt = "Mash!"
		if h.ice <= 0.0: Combat.thaw(w, h, null); return
		if h.kick.length() > 0.1: w.move(h, h.kick * dt, true); h.kick *= exp(-2.0 * dt)
		return

	# A sword lunge stops at the brink. Being knocked about does not.
	if h.kick.length() > 0.1: w.move(h, h.kick * dt, h.state == &"attack"); h.kick *= exp(-9.0 * dt)
	if i.move and h.state == &"normal": h.face = i.move.angle()
	var spec: Dictionary = GameData.HEROES[h.kind]
	var mul := 0.85 if h.carry else 0.72 if h.winded else 1.0
	match h.state:
		&"attack":
			mul = 0.6 if h.kind in [&"ranger", &"mage", &"bard"] else 0.45
			if not h.did_hit and h.t >= (0.14 if h.kind == &"reaper" else 0.06):
				h.did_hit = true; _strike(w, h); h.strikes += 1
				if h.has(&"mirror") and h.strikes % 4 == 0: _strike(w, h); w.emit(&"echo", h.pos, {slot = h.slot})
			if h.t >= h.dur: h.state = &"normal"; h.combo_wait = 0.32
		&"skill":
			mul = 0.0
			if h.kind == &"knight": h.z = sin(minf(1.0, h.t / h.dur) * PI) * 1.3; w.move(h, Vector2.from_angle(h.face) * 7.0 * dt)
			if not h.did_hit and h.t >= (h.dur if h.kind == &"knight" else 0.16): h.did_hit = true; h.z = 0.0; _skill(w, h)
			if h.t >= h.dur: h.state = &"normal"; h.z = 0.0
		&"dodge":
			mul = 0.0
			w.move(h, Vector2.from_angle(h.face) * 11.2 * dt); h.z = sin(minf(1.0, h.t / h.dur) * PI) * 0.35
			if h.has(&"thorns"):
				for e: Foe in w.foes.duplicate():
					if e.active() and e.pos.distance_to(h.pos) < e.r + 0.7 and e.air_hits.get(-10 - h.slot, 0.0) < w.time: e.air_hits[-10 - h.slot] = w.time + 0.5; Combat.hurt_foe(w, e, 5.0, {by = h})
			if h.has(&"whistle") and h.whistle_cd <= 0.0:
				for q in w.living():
					if q == h or h.whistle_cd > 0.0 or q.pos.distance_to(h.pos) > 1.0: continue
					h.whistle_cd = 5.0
					for p: Hero in [h, q]: p.stamina = minf(p.max_stamina, p.stamina + 25.0); p.winded = false; w.emit(&"rattle", p.pos, {slot = p.slot, id = p.id})
			if h.t >= h.dur:
				h.state = &"normal"; h.z = 0.0; h.iframes = maxf(h.iframes, 0.06)
				if h.has(&"anchor"):
					w.emit(&"thump", h.pos, {slot = h.slot})
					for e: Foe in w.foes.duplicate(): if e.pos.distance_to(h.pos) < 1.5 + e.r: Combat.hurt_foe(w, e, 3.0, {by = h, heavy = true, kick = (e.pos - h.pos).normalized() * 6.0})
		&"hurt":
			mul = 0.3
			if h.t >= h.dur: h.state = &"normal"
	var want: Vector2 = i.move * spec.speed * mul * (1.2 if h.pep > 0.0 else 1.0)
	if h.z <= 0.01 and w.tile(h.pos) == World.ICE and mul > 0.0:
		# Ice: slow to start, slow to stop, slightly faster once going.
		h.glide = h.glide.lerp(want * 1.15, minf(1.0, dt * (3.4 if i.move else 1.5)))
		if h.glide.length() > 0.05: w.move(h, h.glide * dt, true)
	else: h.glide = Vector2.from_angle(h.face) * 7.0 if h.state == &"dodge" else want
	if mul > 0.0 and i.move:
		if w.tile(h.pos) != World.ICE: w.move(h, want * dt, true)
		w.corner_slide(h, i.move, spec.speed * 0.6 * dt)
	if h.z <= 0.01: w.push_out(h)
	if h.carry:
		var c := h.carry
		c.pos = h.pos; c.z = 1.15
		if not c is Hero: c.face = h.face
		if c is Thing and c.kind == &"skull":
			for o in w.room.things: if o.kind == &"altar" and o.pos.distance_to(h.pos) < 1.3: Combat.dunk(w, c, o, h); break
	if h.z <= 0.01 and h.state != &"dodge" and h.state != &"skill":
		var tl := w.tile(h.pos)
		if w.pit(tl):
			Combat.let_go(w, h); h.state = &"fall"; h.t = 0.0; h.dur = 0.55; h.thrower = null; h.stats.pits += 1; w.emit(&"fall", h.pos, {slot = h.slot}); return
		# Only remember ground with some margin, so nobody respawns on a ledge and slips straight back in.
		if [Vector2.ZERO, Vector2(0.6, 0), Vector2(-0.6, 0), Vector2(0, 0.6), Vector2(0, -0.6)].all(func(o: Vector2) -> bool: return World.ground(w.tile(h.pos + o))): h.safe = h.pos

	var free := h.state == &"normal" or (h.state == &"attack" and h.t > h.dur * 0.72)
	# Dodge cancels attacks: the escape button always works while there is breath.
	if h.buf == &"dodge" and not h.carry and (free or (h.state == &"attack" and h.did_hit)) and _spend(h, 11.0 if h.has(&"feather") else 22.0):
		h.buf = &""
		if i.move: h.face = i.move.angle()
		h.state = &"dodge"; h.t = 0.0; h.dur = 0.34 if h.has(&"feather") else 0.26; w.emit(&"dodge", h.pos, {slot = h.slot}); return
	if h.carry:
		h.prompt = "To the altar!" if h.carry is Thing and h.carry.kind == &"skull" else "Set down" if _heavy(h.carry) else "Throw"
		if h.buf == &"attack" or h.buf == &"grab": h.buf = &""; throw_carry(w, h)
		return
	if free and not h.bot or h.buf == &"grab":
		var target := grab_target(w, h) if free else {}
		if not target.is_empty():
			h.prompt = target.label
			if target.act == &"pour":
				if i.grab and w.scene == &"town": _pour(w, h, target.ent, dt)
			elif h.buf == &"grab" and h.grab_cd <= 0.0:
				h.buf = &""
				if target.act == &"lift": _lift(w, h, target.ent)
				elif target.act == &"use": _use(w, h, target.ent)
				else: w.emit(&"deny", h.pos)
				return
	if h.buf == &"attack" and free and _spend(h, spec.cost):
		h.buf = &""
		h.combo = (h.combo + 1) % 3 if h.combo_wait > 0.0 or h.state == &"attack" else 0
		h.state = &"attack"; h.t = 0.0; h.did_hit = false; h.dur = spec.tempo[h.combo] * (0.78 if h.pep > 0.0 else 1.0)
		_assist(w, h, 2.0 if h.kind == &"knight" else 2.6 if h.kind == &"reaper" else 10.0, 0.6 if h.kind == &"ranger" else 0.7 if h.kind == &"mage" else 1.0)
		if h.kind == &"knight": h.kick += Vector2.from_angle(h.face) * 3.2
	elif h.buf == &"skill" and free and _tuned(w, h) and _spend(h, skill_cost(w, h)):
		h.buf = &""; _assist(w, h, 6.0, 0.6)
		h.state = &"skill"; h.t = 0.0; h.did_hit = false; h.dur = 0.42 if h.kind == &"knight" else 0.4
		w.emit(&"windskill", h.pos, {slot = h.slot, s = h.kind})

## Riding on a friend's head: a mobile turret that can hop off for free at any time.
static func _held(w: World, h: Hero, i: HeroInput) -> void:
	var by := h.held_by
	h.pos = by.pos; h.z = 1.15
	if h.ice > 0.0:
		h.ice -= World.TICK; h.prompt = "Friend-sicle!"
		# Even a block of ice may hop off. It is still frozen when it lands.
		if h.buf == &"dodge": h.buf = &""; Combat.launch(w, h, i.move * 6.0, 4.0, null); h.lift_cd = 2.0; w.emit(&"hop", h.pos, {slot = h.slot}); return
		if h.buf: h.buf = &""; h.ice -= 0.22
		if h.ice <= 0.0: Combat.thaw(w, h, null)
		return
	if i.move: h.face = i.move.angle()
	h.prompt = "Attack!  Dodge = hop off"
	if h.buf == &"dodge":
		h.buf = &""; Combat.launch(w, h, i.move * 6.0, 4.0, null); h.lift_cd = 2.0; w.emit(&"hop", h.pos, {slot = h.slot})
	elif h.buf == &"attack" and h.held_atk <= 0.0 and _spend(h, GameData.HEROES[h.kind].cost * 0.7):
		h.buf = &""; _assist(w, h, 2.4 if h.kind == &"knight" or h.kind == &"reaper" else 10.0, 3.2)
		h.combo = (h.combo + 1) % 3; _strike(w, h); h.held_atk = 0.34
	elif h.buf == &"skill" and h.held_atk <= 0.0 and _tuned(w, h) and _spend(h, skill_cost(w, h)):
		h.buf = &""
		if h.kind == &"knight": Combat.launch(w, h, Vector2.from_angle(h.face) * 7.0, 4.0, by)
		else: _skill(w, h); h.held_atk = 0.5
