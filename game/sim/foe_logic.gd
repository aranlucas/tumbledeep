class_name FoeLogic
## Every enemy telegraphs, commits, and leaves an opening.
const STRIKE := {&"slime": 0.38, &"skeleton": 0.32, &"archer": 0.3, &"bat": 0.5, &"spitter": 0.3, &"boar": 1.5, &"bombug": 0.45, &"penguin": 1.7, &"snowling": 0.35, &"cogling": 1.5, &"kettle": 0.8}

static func _target(w: World, e: Foe) -> Hero:
	var best: Hero = null; var bs := 1e9
	for h in w.heroes:
		if not h.targetable(): continue
		if h.id == e.target and e.think > 0.0: return h
		# Prefer the near, but spread out: someone already being chased is less tempting.
		var s := h.pos.distance_to(e.pos) + (4.0 if h.state == &"held" else 0.0)
		for o in w.foes: if o != e and o.target == h.id: s += 1.6
		if s < bs: bs = s; best = h
	e.think = w.rng.randf_range(1.2, 2.4)
	if best: e.target = best.id
	return best

static func _bang(w: World, e: Foe) -> void:
	var by := e.thrower if e.thrower else e.last_hit
	e.fuse = 0.0; Combat.kill(w, e, by); Combat.explode(w, e.pos, by, true)

static func step(w: World, e: Foe, dt: float) -> void:
	e.flash = maxf(0.0, e.flash - dt * 6.0)
	if e.state == &"dead": e.t += dt; return
	if e.boss: e.pos = BossLogic._room_for(e.pos)
	if e.held_by or e.air:
		if e.kind == &"bombug" and e.fuse > 0.0:
			e.fuse -= dt
			if e.fuse <= 0.0: _bang(w, e); return
		if e.air:
			Combat.fly(w, e, dt)
			if e.kind == &"bombug" and e.fuse <= 0.0 and e.state != &"dead" and e.state != &"frozen": _bang(w, e)
		return
	if e.stop > 0.0: e.stop -= dt; return
	e.t += dt; e.think -= dt
	if e.state == &"spawn":
		if e.t >= e.dur: e.enter(&"idle")
		return
	if e.kick.length() > 0.15:
		# On ice a shoved foe is a curling stone: it keeps going and takes others with it.
		var slick := w.tile(e.pos) == World.ICE and not e.boss
		w.move(e, e.kick * dt); e.kick *= exp(-(1.5 if slick else 8.0) * dt)
		if slick and e.kick.length() > 4.0 and e.last_hit:
			for o: Foe in w.foes.duplicate():
				if o == e or not o.active() or o.held_by or o.air or o.pos.distance_to(e.pos) > o.r + e.r + 0.1 or o.kick.length() > 3.0: continue
				w.emit(&"curl", o.pos); Combat.hurt_foe(w, o, 4.0, {by = e.last_hit, heavy = true, stun = 0.8, kick = (o.pos - e.pos).normalized() * e.kick.length()}); e.last_hit.stats.bowled += 1; e.kick *= 0.55
		if not e.boss and e.kind != &"bat" and w.pit(w.tile(e.pos)):
			w.emit(&"fall", e.pos)
			if e.last_hit: e.last_hit.stats.bowled += 1
			Combat.kill(w, e, e.last_hit); return
	if e.burn > 0:
		e.burn_t -= dt
		if e.burn_t <= 0.0:
			e.burn_t = 0.5; e.burn -= 1; w.emit(&"burn", e.pos); Combat.damage(w, e, 1.2, e.last_hit)
			if e.state == &"dead": return
	if e.kind == &"bombug" and e.state == &"stun":
		e.fuse -= dt
		if e.fuse <= 0.0: _bang(w, e)
		return
	if e.state == &"stun" or e.state == &"frozen":
		if e.t >= e.dur: e.enter(&"idle"); e.cd = 0.5
		return
	if e.kind != &"bat" and not e.boss: w.push_out(e)
	var p := _target(w, e)
	if not p: e.enter(&"idle"); return
	if e.boss: BossLogic.step(w, e, p, dt); return
	for o in w.foes:
		if o == e or not o.active() or o.held_by or o.air: continue
		var gap := e.pos.distance_to(o.pos); var least := e.r + o.r + 0.12
		if gap < least and gap > 0.001: w.move(e, (e.pos - o.pos) / gap * (least - gap) * 8.0 * dt, e.kind != &"bat")
	e.cd -= dt
	if e.state == &"windup": _windup(w, e, p, dt)
	elif e.state == &"attack": _attack(w, e, p, dt)
	else: _roam(w, e, p, dt)

static func _windup(_w: World, e: Foe, p: Hero, dt: float) -> void:
	if (e.kind == &"archer" or e.kind == &"snowling" or e.kind == &"penguin") and e.t < e.dur * 0.65: e.aim = lerp_angle(e.aim, (p.pos - e.pos).angle(), minf(1.0, dt * 7.0)); e.face = e.aim
	if e.t >= e.dur: e.enter(&"attack", STRIKE[e.kind])

static func _touch(w: World, e: Foe, reach: float, dmg: int, kick := 7.0) -> void:
	for h in w.heroes: if h.targetable() and h.pos.distance_to(e.pos) < e.r + h.r + reach: Combat.hurt_hero(w, h, dmg, e.pos, kick)

static func _attack(w: World, e: Foe, p: Hero, dt: float) -> void:
	var d := Vector2.from_angle(e.aim)
	match e.kind:
		&"slime": w.move(e, d * 6.2 * dt, true); _touch(w, e, 0.12, 1)
		&"bat": w.move(e, d * 7.5 * dt); _touch(w, e, 0.05, 1)
		&"bombug": w.move(e, d * 5.0 * dt, true); _touch(w, e, 0.05, 1)
		&"skeleton":
			if e.t < 0.15: w.move(e, d * 5.0 * dt, true)
			if e.t < 0.2: for h in w.heroes: if h.targetable() and h.pos.distance_to(e.pos) < 1.6 and absf(angle_difference(e.aim, (h.pos - e.pos).angle())) < 1.0: Combat.hurt_hero(w, h, 1, e.pos)
		&"archer":
			if not e.did_hit: e.did_hit = true; w.shoot({kind = &"bone", pos = e.pos + d * 0.5, vel = d * 10.0, r = 0.2, dmg = 1, foe = true, life = 2.0}); w.emit(&"shoot", e.pos)
		&"penguin":
			# Toboggans along, bouncing off whatever it meets, and sits down dizzy at the end.
			var s := d * 8.6 * dt
			if w.move(e, Vector2(s.x, 0), true): d.x = -d.x; w.emit(&"bonk", e.pos)
			if w.move(e, Vector2(0, s.y), true): d.y = -d.y; w.emit(&"bonk", e.pos)
			e.aim = d.angle(); e.face = e.aim; _touch(w, e, 0.08, 1, 10.0)
			if e.t >= e.dur: e.enter(&"stun", 1.5); e.cd = 1.2; return
		&"snowling":
			if not e.did_hit: e.did_hit = true; w.shoot({kind = &"snowball", pos = e.pos + d * 0.6, vel = d * 7.6, r = 0.3, dmg = 1, foe = true, life = 2.4}); w.emit(&"shoot", e.pos)
		&"cogling":
			# A spinning top that wanders after you, then runs down.
			w.move(e, (p.pos - e.pos).normalized() * 3.7 * dt, true); _touch(w, e, 0.45, 1, 9.0)
			if e.t >= e.dur: e.enter(&"stun", 1.7); e.cd = 1.2; return
		&"kettle":
			if not e.did_hit: e.did_hit = true; w.zone(&"steam", e.pos, 3.4, e.dur, 1, {a = e.aim}); w.emit(&"steam", e.pos)
		&"spitter":
			if not e.did_hit:
				e.did_hit = true; w.emit(&"spit", e.pos)
				for i in mini(4, 2 + w.floor_n):
					var at := p.pos + (Vector2.ZERO if i == 0 else Vector2(w.rng.randf_range(-1.6, 1.6), w.rng.randf_range(-1.6, 1.6)))
					if not World.solid(w.tile(at)): w.zone(&"glob", at, 0.85, 0.95 + i * 0.12, 1, {from = e.pos})
		&"boar":
			var hit := w.move(e, d * 9.5 * dt, true)
			_touch(w, e, 0.1, 2, 12.0)
			for o in w.room.things: if o.kind == &"pot" and not o.dead and not o.held_by and o.pos.distance_to(e.pos) < e.r + o.r + 0.15: o.dead = true; w.emit(&"pot", o.pos)
			for o in w.foes: if o != e and not o.boss and o.active() and o.pos.distance_to(e.pos) < e.r + o.r: o.kick += d * 9.0 * dt * 12.0
			if hit: w.emit(&"crash", e.pos); e.enter(&"stun", 1.9); e.cd = 1.0; return
	if e.t >= e.dur: e.enter(&"idle"); e.cd = w.rng.randf_range(1.0, 1.9) / (1.0 + 0.06 * w.floor_n) + (0.8 if e.kind == &"boar" else 0.0)

static func _walk(w: World, e: Foe, d: Vector2, speed: float, dt: float) -> void:
	e.state = &"move"; w.move(e, d * speed * dt, e.kind != &"bat")
	if d: e.face = lerp_angle(e.face, d.angle(), minf(1.0, dt * 9.0))

static func _roam(w: World, e: Foe, p: Hero, dt: float) -> void:
	var spec: Dictionary = GameData.FOES[e.kind]; var speed: float = spec.speed * (1.0 + 0.06 * w.floor_n)
	var d := e.pos.distance_to(p.pos); var to := (p.pos - e.pos).angle()
	# Only so many foes may swing at once; the rest circle. More friends, more simultaneous trouble.
	var ready: bool = e.cd <= 0.0 and w.foes.reduce(func(n: int, o: Foe) -> int: return n + int(o.busy()), 0) < 1 + w.heroes.size()
	var strike := false
	match e.kind:
		&"slime":
			strike = ready and d < 2.7 and w.line_clear(e.pos, p.pos)
			if not strike and d > 0.9:
				if fmod(e.t * 1.6 + e.wander, 1.0) < 0.55: _walk(w, e, w.steer(e.pos, p.id, p.pos), speed * 1.7, dt)
				else: e.state = &"idle"
		&"penguin":
			strike = ready and d < 8.0 and w.line_clear(e.pos, p.pos)
			if not strike: _walk(w, e, w.steer(e.pos, p.id, p.pos) if d > 3.0 else Vector2.from_angle(to + PI), speed, dt)
		&"snowling":
			strike = ready and d < 9.0 and w.line_clear(e.pos, p.pos, false)
			if not strike:
				if d < 3.0: _walk(w, e, Vector2.from_angle(to + PI), speed, dt)
				elif d > 6.5 or not w.line_clear(e.pos, p.pos, false): _walk(w, e, w.steer(e.pos, p.id, p.pos), speed, dt)
				else: e.face = to; e.state = &"idle"
		&"cogling":
			strike = ready and d < 3.2 and w.line_clear(e.pos, p.pos)
			if not strike and d > 1.2: _walk(w, e, w.steer(e.pos, p.id, p.pos), speed, dt)
		&"kettle":
			strike = ready and d < 3.0
			if not strike and d > 1.6: _walk(w, e, w.steer(e.pos, p.id, p.pos), speed, dt)
		&"skeleton":
			strike = ready and d < 1.55
			if not strike:
				if d > 1.25: _walk(w, e, w.steer(e.pos, p.id, p.pos), speed, dt)
				else: e.face = lerp_angle(e.face, to, minf(1.0, dt * 3.5)); e.state = &"idle"
		&"bombug":
			strike = ready and d < 2.2 and w.line_clear(e.pos, p.pos)
			if not strike and d > 1.0: _walk(w, e, w.steer(e.pos, p.id, p.pos), speed, dt)
		&"spitter":
			e.face = to; strike = ready and d < 11.0
			if not strike: e.state = &"idle"
		&"archer":
			strike = ready and d < 10.0 and w.line_clear(e.pos, p.pos, false)
			if not strike:
				if d < 3.4: _walk(w, e, Vector2.from_angle(to + PI), speed * 1.2, dt)
				elif d > 7.0 or not w.line_clear(e.pos, p.pos, false): _walk(w, e, w.steer(e.pos, p.id, p.pos), speed, dt)
				else: _walk(w, e, Vector2.from_angle(to + PI / 2 * signf(sin(e.wander + w.time * 0.5))), speed * 0.6, dt)
		&"boar":
			strike = ready and d < 9.0 and w.line_clear(e.pos, p.pos)
			if not strike: _walk(w, e, w.steer(e.pos, p.id, p.pos) if d > 2.0 else Vector2.from_angle(to + PI), speed, dt)
		&"bat":
			strike = ready and d < 3.6
			if not strike: _walk(w, e, Vector2.from_angle(to + sin(w.time * 2.6 + e.wander) * 1.3 + (PI if d < 2.4 else 0.0)), speed, dt)
	if strike: e.enter(&"windup", spec.windup); e.aim = to; e.face = to; w.emit(&"windup", e.pos, {s = e.kind})
