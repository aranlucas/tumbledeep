class_name Combat
## Damage, revives, explosions and everything about flying through the air.

## h: by, kick (Vector2), heavy, stun, freeze, fire, from (Vector2), raw
static func hurt_foe(w: World, e: Foe, amount: float, h := {}) -> bool:
	# A stopped twin is out of the fight until it is rewound.
	if e.down: w.emit(&"clank", e.pos); return false
	if not e.active(): return false
	var by: Hero = h.get("by"); var heavy: bool = h.get("heavy", false); var kick: Vector2 = h.get("kick", Vector2.ZERO)
	var dmg := amount
	if by and not h.has("raw"):
		dmg *= 1.0 + 0.2 * w.level(&"smithy")
		if by.has(&"crown"): dmg *= 1.45
		if by.has(&"bff") and w.heroes.any(func(p: Hero) -> bool: return p != by and p.alive() and p.pos.distance_to(by.pos) < 3.0): dmg *= 1.35
		if w.heroes.any(func(p: Hero) -> bool: return p.has(&"lantern") and p.alive() and p.pos.distance_to(e.pos) < 3.0 + e.r): dmg *= 1.25
	if e.kind == &"reflection": BossLogic.shatter(w, e, h.has("smash")); return true
	# Shut in his shell, only something thrown or something that goes bang will do.
	if e.state == &"shell":
		if h.has("smash"): BossLogic.crack(w, e)
		else: w.emit(&"clank", e.pos)
		return h.has("smash")
	# A bashful ghost hides from whoever is looking: sneak round, or hit it hard.
	if e.kind == &"boo" and e.state == &"shy" and not heavy and not h.has("stun") and not h.has("freeze") and h.has("from") and absf(angle_difference(e.face, (h.from - e.pos).angle())) < 1.2:
		w.emit(&"clank", e.pos); return false
	# Anybody else hitting the crab sets its catch free.
	if e.kind == &"crab" and e.state == &"hold" and by and by.pincher != e: e.enter(&"stun", 1.2); e.cd = 1.5; w.emit(&"foiled", e.pos); by.stats.combos += 1
	if e.kind == &"puffer" and e.state == &"attack": kick *= 2.2
	var helpless := e.state in [&"stun", &"frozen", &"thrown", &"held"]
	# Skeletons block from the front. Go round, go heavy, or throw something.
	if e.kind == &"skeleton" and not helpless and not heavy and e.state != &"attack" and h.has("from"):
		if absf(angle_difference(e.face, (h.from - e.pos).angle())) < 1.05:
			w.emit(&"clank", e.pos); e.kick += kick * 0.5
			return false
	# A spinning cogling turns light hits aside.
	if e.kind == &"cogling" and e.state == &"attack" and not heavy:
		w.emit(&"clank", e.pos); return false
	# A heavy hit knocks a twin off winding up the other.
	if e.state == &"rewind" and heavy: e.enter(&"stun", 1.4); e.cd = 2.5; w.emit(&"foiled", e.pos)
	if e.kind == &"titan": dmg *= 1.6 if e.state == &"stun" else 0.6
	elif e.boss and e.state == &"stun": dmg *= 1.5
	if e.state == &"frozen" and heavy:
		dmg = dmg * 2.0 + 5.0
		w.emit(&"shatter", e.pos)
		if by: by.stats.combos += 1
		w.hitstop = maxf(w.hitstop, 0.05)
		e.enter(&"idle")
		for o in w.foes:
			if o != e and o.active() and o.pos.distance_to(e.pos) < 2.2: o.kick += (o.pos - e.pos) * 3.0; damage(w, o, 4.0, by)
	if (h.get("fire", false) or (by and by.has(&"ember") and not h.has("raw") and w.chance(0.25))) and e.burn <= 0: e.burn = 3; e.burn_t = 0.5
	e.kick += kick * (0.08 if e.boss else 0.5 if e.kind == &"boar" else 0.0 if e.kind == &"spitter" else 1.0)
	e.stop = 0.085 if heavy else 0.04
	w.emit(&"hit", e.pos, {n = roundi(dmg), id = e.id, heavy = heavy, r = e.r})
	if e.kind == &"bombug" and e.state != &"frozen":
		# Bombugs never just die: they curl up, light their fuse and become ammunition.
		if not helpless: e.enter(&"stun", 99.0); e.fuse = 3.2; w.emit(&"fuse", e.pos)
		e.last_hit = by
		return true
	damage(w, e, dmg, by)
	# Hit the real Countess while she hides among her reflections and the whole trick falls apart.
	if e.kind == &"countess" and e.state == &"mimic": BossLogic.unmask(w, e)
	if e.state != &"dead" and not e.boss:
		if h.has("freeze"): e.enter(&"frozen", h.freeze); w.emit(&"freeze", e.pos)
		elif h.has("stun"): e.enter(&"stun", h.stun)
		# A heavy hit interrupts; light hits do not, so telegraphs still matter.
		elif heavy and (e.state == &"windup" or e.state == &"move"): e.enter(&"idle")
	return true

static func damage(w: World, e: Foe, dmg: float, by: Hero) -> void:
	if e.state == &"dead" or e.down: return
	if by: by.stats.damage += minf(dmg, e.hp); e.last_hit = by
	e.hp -= dmg; e.flash = 1.0
	if e.hp > 0.0: return
	var other := w.twin(e)
	if other and not other.down:
		e.hp = 0.0; e.down = true; e.z = 0.0; e.burn = 0; e.enter(&"stun", 999.0); w.emit(&"stopped", e.pos, {s = e.kind}); w.hitstop = 0.12
		return
	kill(w, e, by if by else e.last_hit)
	if other: kill(w, other, by)

static func kill(w: World, e: Foe, by: Hero) -> void:
	if e.state == &"dead": return
	if e.held_by: e.held_by.carry = null; e.held_by = null
	e.air = false
	e.enter(&"dead", 2.2 if e.boss else 0.45)
	w.emit(&"bossdead" if e.boss else &"die", e.pos, {s = e.kind})
	if by:
		by.stats.kills += 1; by.kill_count += 1
		if by.has(&"drum") and by.alive(): by.stamina = minf(by.max_stamina, by.stamina + 20.0); by.winded = false
		if by.has(&"fang") and by.kill_count % 6 == 0 and by.alive(): heal(w, by, 1)
	var g: int = GameData.FOES[e.kind].gems + (6 if e.champ else 0)
	if e.champ: w.drop(&"heart", e.pos, 1)
	# Restless: the first to fall in each fight comes straight back as a ghost, frail but cross.
	if w.trouble() >= 1 and not w.ghosted and w.room.type == &"fight" and not e.kind in [&"boo", &"bombug"]:
		w.ghosted = true; w.zone(&"spawn", w.dry(e.pos), 0.55, 1.4, 0, {spawn = &"boo", weak = true})
	if e.boss:
		w.hitstop = 0.25
		for o in w.foes: if o != e and not o.boss: kill(w, o, by)
		w.zones.clear(); w.shots.clear()
		for i in 2 + w.heroes.size(): w.drop(&"heart", e.pos, 2)
	elif w.chance((0.12 if w.level(&"tavern") >= 2 else 0.07) * (0.4 if w.trouble() >= 5 else 1.0)): w.drop(&"heart", e.pos, 1)
	for i in mini(g, 25): w.drop(&"gem", e.pos, 2 if g > 25 else 1)

static func heal(w: World, h: Hero, n: int) -> void:
	if h.hp >= h.max_hp or not h.alive(): return
	h.hp = mini(h.max_hp, h.hp + n)
	w.emit(&"heal", h.pos, {slot = h.slot})

static func hurt_hero(w: World, h: Hero, dmg: int, from: Vector2, kick := 7.0) -> bool:
	if h.iframes > 0.0 or w.scene != &"dungeon" or h.state in [&"ghost", &"fall", &"held", &"thrown", &"dodge", &"iced", &"pinched"]: return false
	if h.state == &"skill" and h.kind == &"knight": return false
	# Lean Times: every wound is a whole heart or worse.
	if w.trouble() >= 5: dmg += 1
	h.hp -= dmg; h.iframes = 1.1
	h.kick = (h.pos - from).normalized() * kick
	w.emit(&"ouch", h.pos, {slot = h.slot, n = dmg})
	let_go(w, h)
	if h.hp <= 0 and h.has(&"quilt") and h.quilt_floor != w.floor_n: h.quilt_floor = w.floor_n; h.hp = 2; h.iframes = 2.0; w.emit(&"quilt", h.pos, {slot = h.slot})
	if h.hp <= 0: down(w, h)
	else: h.state = &"hurt"; h.t = 0.0; h.dur = 0.18; h.z = 0.0
	return true

## Snowballs sting, then lock you in a block of ice.
static func ice_hero(w: World, h: Hero, s: Dictionary) -> bool:
	if not hurt_hero(w, h, s.dmg, s.pos - s.vel, 4.0): return false
	if h.alive(): h.state = &"iced"; h.t = 0.0; h.ice = 2.6; h.z = 0.0; w.emit(&"iced", h.pos, {slot = h.slot})
	return true

static func thaw(w: World, h: Hero, by: Hero) -> void:
	h.ice = 0.0; h.iframes = maxf(h.iframes, 0.8)
	if h.state == &"iced": h.state = &"normal"
	w.emit(&"thaw", h.pos, {slot = h.slot})
	if not by or by == h: return
	by.stats.combos += 1
	for e: Foe in w.foes.duplicate(): if e.pos.distance_to(h.pos) < 1.9 + e.r: hurt_foe(w, e, 4.0, {by = by, heavy = true, stun = 0.8, kick = (e.pos - h.pos).normalized() * 7.0})

static func let_go(_w: World, h: Hero) -> void:
	var c := h.carry
	if not c: return
	h.carry = null; c.held_by = null; c.z = 0.0; c.pos = h.pos
	if c is Hero: c.state = &"iced" if c.ice > 0.0 else &"normal"; c.iframes = maxf(c.iframes, 0.5)
	elif c is Foe: c.enter(&"stun", 99.0 if c.kind == &"bombug" else 0.8)

static func down(w: World, h: Hero) -> void:
	if h.held_by: h.held_by.carry = null; h.held_by = null
	let_go(w, h)
	h.hp = 0; h.state = &"ghost"; h.t = 0.0; h.air = false; h.z = 0.0; h.kick = Vector2.ZERO; h.ghost_cd = 0.6; h.ice = 0.0
	h.stats.deaths += 1
	w.add_thing(&"skull", h.safe if w.pit(w.tile(h.pos)) else h.pos, &"", h.slot)
	w.emit(&"down", h.pos, {slot = h.slot})

static func revive(w: World, h: Hero, hp: int, by: Hero, at: Vector2) -> void:
	for o in w.room.things:
		if o.kind == &"skull" and o.n == h.slot:
			o.dead = true
			if o.held_by: o.held_by.carry = null; o.held_by = null
	h.state = &"normal"; h.t = 0.0; h.hp = mini(h.max_hp, hp); h.stamina = h.max_stamina; h.winded = false; h.iframes = 2.0; h.pos = at; h.z = 0.0; h.safe = at
	if by and by != h: by.stats.revives += 1
	w.emit(&"revive", at, {slot = h.slot})

static func dunk(w: World, skull: Thing, altar: Thing, by: Hero) -> void:
	var h := w.hero(skull.n)
	skull.dead = true
	if skull.held_by: skull.held_by.carry = null; skull.held_by = null
	if not h: return
	revive(w, h, h.max_hp if w.level(&"garden") >= 3 or (by and by.has(&"ladle")) else ceili(h.max_hp * 0.5), by, altar.pos + Vector2(0, 0.95))
	h.iframes = 2.5
	w.emit(&"dunk", altar.pos, {slot = h.slot, by = by.slot if by else -1})

static func break_pot(w: World, o: Thing, by: Hero) -> void:
	if o.dead: return
	o.dead = true
	if o.held_by: o.held_by.carry = null; o.held_by = null
	w.emit(&"pot", o.pos)
	if by: by.stats.pots += 1
	if by and o.air and by.has(&"popcorn"): explode(w, o.pos, by, true)
	if w.scene != &"dungeon" or o.data == &"respawned": return
	var r := w.rng.randf()
	if r < 0.5: w.drop(&"gem", o.pos)
	elif r < (0.54 if w.trouble() >= 5 else 0.62): w.drop(&"heart", o.pos)

static func hit_dummy(w: World, o: Thing, dmg: float, by: Hero) -> void:
	o.t = 0.4
	w.emit(&"hit", o.pos, {n = roundi(dmg * (1.0 + 0.2 * w.level(&"smithy") if by else 1.0)), id = o.id, heavy = dmg > 4.0, r = 0.4})

static func ring(w: World, o: Thing) -> void:
	if w.room.cleared: return
	if not o.on: w.emit(&"latch", o.pos)
	o.on = true
	# Fewer hands, more time.
	o.t = [8.0, 4.4, 3.8, 3.6][clampi(w.heroes.size() - 1, 0, 3)] * (2.2 if o.kind == &"gong" else 1.0)
	o.vel.x = o.t
	w.puzzle_started = true

static func explode(w: World, at: Vector2, by: Hero, small := false) -> void:
	var r := (1.7 if small else 2.4) * (1.25 if w.level(&"garden") >= 1 else 1.0)
	var dmg := (6.0 if small else 12.0) * (1.4 if w.level(&"garden") >= 2 else 1.0)
	w.emit(&"boom", at, {r = r})
	for e: Foe in w.foes.duplicate():
		if e.pos.distance_to(at) > r + e.r: continue
		if e.kind == &"bombug" and e.state == &"stun": e.fuse = minf(e.fuse, 0.15); continue
		hurt_foe(w, e, dmg, {by = by, heavy = true, smash = true, kick = (e.pos - at).normalized() * 13.0, stun = 0.6})
	# Friends are launched, never hurt.
	for h in w.heroes:
		if h.targetable() and h.state != &"held" and h.pos.distance_to(at) < r:
			var d := (h.pos - at).normalized()
			launch(w, h, (d if d else Vector2.RIGHT.rotated(w.rng.randf() * TAU)) * 7.0, 5.0, null)
	for o in w.room.things:
		if o.dead or o.pos.distance_to(at) > r + 0.3: continue
		match o.kind:
			&"pot": break_pot(w, o, by)
			&"bomb": if o.t > 0.12: o.t = 0.12
			&"gong": ring(w, o)
			&"dummy": hit_dummy(w, o, dmg, by)
	var cracked := false
	for j in World.H:
		for i in World.W:
			if w.room.grid[j * World.W + i] == World.CRACK and Vector2(i + 0.5, j + 0.5).distance_to(at) < r + 0.8: w.room.grid[j * World.W + i] = World.FLOOR; w.emit(&"crack", Vector2(i + 0.5, j + 0.5)); cracked = true
	if cracked: w.fields.clear()

## Put anything into ballistic flight.
static func launch(w: World, e: Ent, vel: Vector2, vz: float, by: Hero) -> void:
	if e is Hero: let_go(w, e); e.state = &"thrown"; e.t = 0.0; e.kick = Vector2.ZERO
	if e.held_by: e.held_by.carry = null; e.held_by = null
	e.air = true; e.vel = vel; e.vz = vz; e.thrower = by; e.air_hits = {}; e.bowled = 0; e.hops = 0
	e.z = maxf(e.z, 0.05)

static func _feed(w: World, titan: Foe, by: Hero, friend: bool) -> void:
	titan.enter(&"stun", 5.0)
	w.emit(&"fed", titan.pos + Vector2(0, 1.5), {friend = friend})
	if by: by.stats.combos += 1
	damage(w, titan, 12.0, by)

## The titan holds a swallowed friend for a beat, boots in the air, before giving them back.
static func belch(w: World, h: Hero) -> void:
	var from := h.gulper.pos if h.gulper else h.pos
	h.gulp = 0.0; h.gulper = null; h.pos = from + Vector2(0, 1.6)
	launch(w, h, Vector2(w.rng.randf_range(-3, 3), 9), 7.0, null); h.iframes = 1.5
	w.emit(&"belch", h.pos, {slot = h.slot})

## Where a throw will really go, bounces included: {path, pit}. The landing marker draws this.
static func forecast(w: World, c: Ent, from: Vector2, vel: Vector2, vz: float) -> Dictionary:
	var p := from; var z := 1.15; var path := PackedVector2Array()
	var pot: bool = c is Thing and c.kind == &"pot"
	var warped := false
	for i in 90:
		var glass := w.mirror_at(p) if not warped else null
		if glass and w.mirror_mate(glass): p = w.mirror_mate(glass).pos + (p - glass.pos) * 0.5; warped = true
		var s := vel * World.TICK
		var wx := World.solid(w.tile(Vector2(p.x + s.x + signf(s.x) * 0.3, p.y)))
		var bounce := 0.9 if c is Foe and c.kind == &"puffer" else 0.35
		if wx: vel.x *= -bounce
		else: p.x += s.x
		var wy := World.solid(w.tile(Vector2(p.x, p.y + s.y + signf(s.y) * 0.3)))
		if wy: vel.y *= -bounce
		else: p.y += s.y
		z += vz * World.TICK; vz -= 16.0 * World.TICK
		if i % 6 == 5: path.append(p)
		if z <= 0.0 or (pot and (wx or wy)): break
	return {path = path, at = p, pit = w.pit(w.tile(p))}

## Spring Heels only bounce at foes, and never off an island or into a pit.
static func _springy(w: World, h: Hero) -> bool:
	if not w.foes.any(func(e: Foe) -> bool: return e.active() and not e.down): return false
	var v := h.vel * 0.85; var p := h.pos
	for i in 12:
		p += v * 0.625 / 12.0
		if World.solid(w.tile(p)): return false
	return not w.pit(w.tile(p))

static func fly(w: World, e: Ent, dt: float) -> void:
	var step := e.vel * dt
	var bounce := 0.9 if e is Foe and e.kind == &"puffer" else 0.35
	var wall_x := World.solid(w.tile(Vector2(e.pos.x + step.x + signf(step.x) * 0.3, e.pos.y)))
	if wall_x: e.vel.x *= -bounce
	else: e.pos.x += step.x
	var wall_y := World.solid(w.tile(Vector2(e.pos.x, e.pos.y + step.y + signf(step.y) * 0.3)))
	if wall_y: e.vel.y *= -bounce
	else: e.pos.y += step.y
	e.z += e.vz * dt; e.vz -= 16.0 * dt
	var h := e as Hero; var o := e as Thing; var f := e as Foe
	var by: Hero = e.thrower if e.thrower else h
	var arms := 1.6 if e.thrower and e.thrower.has(&"arms") else 1.0
	if o and o.kind == &"skull":
		for a in w.room.things: if a.kind == &"altar" and a.pos.distance_to(o.pos) < 1.35: dunk(w, o, a, e.thrower); return
	if o and o.kind == &"pot" and (wall_x or wall_y): break_pot(w, o, by); return
	if e.z < 1.5 and not (o and (o.kind == &"skull" or o.kind == &"chicken")):
		for t: Foe in w.foes.duplicate():
			if t == e or not t.active() or t.held_by or e.air_hits.has(t.id) or t.pos.distance_to(e.pos) > t.r + e.r + 0.25: continue
			e.air_hits[t.id] = true
			if o and o.kind == &"bomb":
				if t.kind == &"titan" and t.state == &"windup2": _feed(w, t, by, false)
				o.dead = true; explode(w, o.pos, by); return
			if f and f.kind == &"bombug":
				if t.kind == &"titan" and t.state == &"windup2": _feed(w, t, by, false)
				f.fuse = 0.0; return
			if h and t.kind == &"titan" and t.state == &"windup2":
				_feed(w, t, by, true); h.gulp = 0.6; h.gulper = t; h.pos = t.pos + Vector2(0, 0.9); h.z = 0.0; return
			hurt_foe(w, t, (14.0 if h.has(&"bowling") else 8.0) * (1.6 if h.ice > 0.0 else 1.0) * arms if h else 7.0 * arms if f else 5.0 * arms, {by = by, heavy = true, smash = true, stun = 1.1, kick = e.vel.normalized() * 11.0})
			if by: by.stats.bowled += 1
			e.bowled += 1
			if e.bowled == 3: w.emit(&"strike", e.pos, {slot = by.slot if by else -1}); w.hitstop = maxf(w.hitstop, 0.09)
			if o and o.kind == &"pot": break_pot(w, o, by); return
			if f and f.kind != &"puffer": damage(w, f, 5.0 * arms, by); if f.state == &"dead": return
		for t: Thing in w.room.things.duplicate():
			if t == e or t.dead or t.held_by or e.air_hits.has(t.id) or t.pos.distance_to(e.pos) > t.r + e.r: continue
			if t.kind == &"gong":
				e.air_hits[t.id] = true; ring(w, t)
				if o and o.kind == &"pot": break_pot(w, o, by); return
			elif t.kind == &"pot" and not t.air: e.air_hits[t.id] = true; break_pot(w, t, by)
			elif t.kind == &"dummy": e.air_hits[t.id] = true; hit_dummy(w, t, 8.0, by)
	if e.z > 0.0: return
	e.z = 0.0
	var in_pit := w.pit(w.tile(e.pos))
	if h:
		h.air = false
		if in_pit: h.state = &"fall"; h.t = 0.0; h.dur = 0.55; h.stats.pits += 1; w.emit(&"fall", h.pos, {slot = h.slot}); return
		h.state = &"normal"; h.iframes = maxf(h.iframes, 0.35); h.lift_cd = maxf(h.lift_cd, 0.25)
		if h.ice > 0.0 and not h.thrower: h.state = &"iced"
		if h.thrower:
			w.emit(&"land", h.pos, {slot = h.slot})
			for t: Foe in w.foes.duplicate():
				if t.pos.distance_to(h.pos) < 1.7 + t.r and not h.air_hits.has(t.id): hurt_foe(w, t, 3.0 * arms, {by = h.thrower, heavy = true, smash = true, stun = 0.7, kick = (t.pos - h.pos).normalized() * 8.0})
			if h.ice > 0.0: thaw(w, h, h.thrower)
			if h.thrower.has(&"snowglobe"): _frost(w, h.pos, h.thrower)
			if h.thrower.has(&"spring") and h.hops == 0 and _springy(w, h):
				h.hops = 1; h.air = true; h.state = &"thrown"; h.z = 0.05; h.vz = 5.0; h.vel *= 0.85; h.air_hits = {}; w.emit(&"boing", h.pos, {slot = h.slot}); return
		if w.tile(h.pos) == World.ICE: h.glide = h.vel * 0.7
	elif f:
		f.air = false
		if in_pit: w.emit(&"fall", f.pos); kill(w, f, by); return
		if f.kind == &"bombug": f.fuse = 0.0; return
		if f.kind == &"puffer":
			# Pinball: three good bounces, then pop.
			if f.hops < 3: f.hops += 1; f.air = true; f.z = 0.02; f.vz = 4.6; f.air_hits = {}; w.emit(&"boing", f.pos); return
			kill(w, f, by); explode(w, f.pos, by, true); return
		f.enter(&"stun", 0.9); damage(w, f, 3.0 * arms, by)
		if w.tile(f.pos) == World.ICE: f.kick = f.vel; f.last_hit = by
	elif o.kind == &"pot":
		if in_pit: o.dead = true; w.emit(&"fall", o.pos); return
		break_pot(w, o, by)
		if by and by.has(&"snowglobe"): _frost(w, o.pos, by)
		for t: Foe in w.foes.duplicate(): if t.pos.distance_to(o.pos) < 1.0 + t.r and not o.air_hits.has(t.id): hurt_foe(w, t, 4.0 * arms, {by = by, heavy = true, smash = true, stun = 0.6})
	elif in_pit:
		w.emit(&"fall", o.pos)
		if o.kind == &"bomb": o.dead = true
		else: o.pos = o.thrower.safe if o.thrower else Vector2(11, 6.5); o.air = false
	elif o.kind == &"chicken" and w.room.tpl == &"coop" and w.nested(o.pos):
		o.air = false; o.data = &"home"; o.n = 0; o.vel = Vector2.ZERO; w.puzzle_started = true; w.emit(&"roost", o.pos)
	else:
		o.vz = -o.vz * 0.3; o.vel *= 0.4
		if absf(o.vz) < 1.2: o.air = false
		else: o.z = 0.01

static func _frost(w: World, at: Vector2, by: Hero) -> void:
	w.emit(&"frost", at, {r = 1.75})
	for t: Foe in w.foes.duplicate(): if t.pos.distance_to(at) < 1.75 + t.r: hurt_foe(w, t, 1.0, {by = by, freeze = 2.0})

## Hit everything in an arc: foes, pots, gongs, dummies.
static func sweep(w: World, h: Hero, radius: float, arc: float, dmg: float, more := {}, push := 5.0) -> int:
	var n := 0
	var heavy: bool = more.get("heavy", false)
	for e: Foe in w.foes.duplicate():
		if e.held_by or not _in_arc(h, e, radius, arc): continue
		var hit := {by = h, from = h.pos, kick = (e.pos - h.pos).normalized() * push}; hit.merge(more)
		if hurt_foe(w, e, dmg, hit): n += 1
	for q in w.heroes: if q != h and q.ice > 0.0 and not q.held_by and _in_arc(h, q, radius, arc): thaw(w, q, h); n += 1
	for o: Thing in w.room.things.duplicate():
		if o.dead or o.held_by or o.air or o.data == &"home" or not _in_arc(h, o, radius, arc): continue
		match o.kind:
			&"pot": break_pot(w, o, h); n += 1
			&"gong": ring(w, o); n += 1
			&"dummy": hit_dummy(w, o, dmg, h); n += 1
			&"chicken": launch(w, o, Vector2.from_angle(h.face) * 4.0, 5.0, h); w.emit(&"cluck", o.pos); n += 1
	if n: h.stop = 0.085 if heavy else 0.04
	return n

static func _in_arc(h: Hero, o: Ent, radius: float, arc: float) -> bool:
	var d := h.pos.distance_to(o.pos)
	return d < radius + o.r and (d < o.r + 0.35 or absf(angle_difference(h.face, (o.pos - h.pos).angle())) < arc / 2.0 + 0.15)
