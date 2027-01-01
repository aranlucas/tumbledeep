class_name BossLogic

## Bosses are tall: any closer to the far wall and the player cards would hide their face. The slam still reaches people there.
static func _room_for(p: Vector2) -> Vector2:
	return Vector2(p.x, maxf(p.y, 3.4))

static func _minions(w: World) -> int:
	return w.foes.filter(func(o: Foe) -> bool: return not o.boss and o.state != &"dead").size()

static func _call(w: World, kinds: Array, n: int) -> void:
	for i in n:
		for k in 20:
			var at := Vector2(w.rng.randf_range(2, 20), w.rng.randf_range(4, 11))
			if w.tile(at) != World.FLOOR or w.heroes.any(func(h: Hero) -> bool: return h.pos.distance_to(at) < 2.5): continue
			w.zone(&"spawn", at, 0.6, 0.8, 0, {spawn = w.pick(kinds)})
			break

static func _crush(w: World, e: Foe, reach: float, dmg: int) -> void:
	for h in w.heroes: if h.targetable() and h.pos.distance_to(e.pos) < e.r + h.r + reach: Combat.hurt_hero(w, h, dmg, e.pos, 10.0)

static func _stalk(w: World, e: Foe, p: Hero, dt: float) -> void:
	e.state = &"move"; w.move(e, w.steer(e.pos, p.id, p.pos) * GameData.FOES[e.kind].speed * dt); e.face = (p.pos - e.pos).angle(); _crush(w, e, -0.15, 1)

static func step(w: World, e: Foe, p: Hero, dt: float) -> void:
	var n := w.heroes.size(); var rage := e.hp < e.max_hp * 0.5
	e.cd -= dt * (1.35 if rage else 1.0)
	if rage and not e.raged:
		e.raged = true; w.emit(&"roar", e.pos)
		_call(w, {&"slimeking": [&"slime"], &"morel": [&"slime", &"bombug"], &"titan": [&"bombug"], &"yeti": [&"penguin", &"snowling"], &"tick": [&"bombug"], &"tock": [&"cogling"]}[e.kind], 1 + n)
	match e.kind:
		&"slimeking": _slime(w, e, p, n, rage, dt)
		&"morel": _morel(w, e, p, n, rage, dt)
		&"titan": _titan(w, e, p, n, rage)
		&"yeti": _yeti(w, e, p, n, rage, dt)
		&"tick", &"tock": _twin(w, e, p, n, rage, dt)

## Leaps on people, leaves a ring to dodge through, then sits dazed.
static func _slime(w: World, e: Foe, p: Hero, n: int, rage: bool, dt: float) -> void:
	match e.state:
		&"windup":
			e.face = (p.pos - e.pos).angle()
			if e.t >= e.dur: e.enter(&"attack", 0.8); e.goal = _room_for(p.pos); e.n += 1; w.zone(&"slam", e.goal, 2.3, 0.8, 0, {foe = e.id}); w.emit(&"leap", e.pos)
		&"attack":
			var u := minf(1.0, e.t / e.dur); e.z = sin(u * PI) * 4.0
			if u < 0.55:
				e.goal = _room_for(e.goal.move_toward(p.pos, dt * 4.0))
				for z in w.zones: if z.get("foe", -1) == e.id: z.pos = e.goal
			w.move(e, (e.goal - e.pos) * minf(1.0, dt / maxf(World.TICK, e.dur - e.t)))
			if e.t >= e.dur:
				e.z = 0.0; w.emit(&"slam", e.pos); _crush(w, e, 0.7, 2); w.zone(&"ring", e.pos, 1.0, 0.95, 1)
				if rage and e.n % 3 != 0: e.enter(&"windup", 0.45)
				else: e.enter(&"stun", 1.8); e.cd = 1.1
		&"windup2":
			if e.t < e.dur: return
			e.enter(&"attack2", 0.4); w.emit(&"spit", e.pos)
			for i in 3 + n * 2: var q: Hero = w.pick(w.targets()); w.zone(&"glob", q.pos + Vector2(w.rng.randf_range(-2, 2), w.rng.randf_range(-2, 2)), 0.95, 0.9 + i * 0.07, 1, {from = e.pos})
			if _minions(w) < 1 + n: _call(w, [&"slime"], 1 + n / 2)
		&"attack2":
			if e.t >= e.dur: e.enter(&"idle"); e.cd = 1.2
		_:
			if e.cd > 0.0: _stalk(w, e, p, dt); return
			if w.chance(0.65): e.enter(&"windup", 0.85)
			else: e.enter(&"windup2", 0.7)
			w.emit(&"windup", e.pos, {s = e.kind})

## Spore rings to weave through, or a charge to bait into a wall.
static func _morel(w: World, e: Foe, p: Hero, n: int, rage: bool, dt: float) -> void:
	match e.state:
		&"windup": if e.t >= e.dur: e.enter(&"attack", 0.9); e.n = 0
		&"attack":
			if e.n < (3 if rage else 2) and e.t >= e.n * 0.28:
				var k := 12 + n; w.emit(&"spores", e.pos)
				for i in k: var d := Vector2.from_angle(TAU * i / k + e.n * PI / k + e.wander); w.shoot({kind = &"spore", pos = e.pos + d * 1.3, vel = d * 4.6, r = 0.24, dmg = 1, foe = true, life = 3.2})
				e.n += 1
			if e.t >= e.dur: e.enter(&"idle"); e.cd = 1.1
		&"windup2":
			if e.t < e.dur * 0.7: e.aim = (p.pos - e.pos).angle(); e.face = e.aim
			if e.t >= e.dur: e.enter(&"attack2", 2.0); w.emit(&"charge", e.pos)
		&"attack2":
			var hit := w.move(e, Vector2.from_angle(e.aim) * 10.5 * dt); _crush(w, e, 0.0, 2)
			for o in w.room.things: if o.kind == &"pot" and not o.dead and not o.held_by and o.pos.distance_to(e.pos) < e.r + o.r: o.dead = true; w.emit(&"pot", o.pos)
			if hit:
				w.emit(&"slam", e.pos); e.enter(&"stun", 2.6); e.cd = 0.8
				if _minions(w) < 1 + n: _call(w, [&"bombug", &"slime"], 1 + n / 2)
			elif e.t >= e.dur: e.enter(&"idle"); e.cd = 1.0
		_:
			if e.cd > 0.0: _stalk(w, e, p, dt); return
			e.wander += 0.4
			if w.chance(0.5): e.enter(&"windup", 0.75)
			else: e.enter(&"windup2", 0.85)
			w.emit(&"windup", e.pos, {s = e.kind})

## Never moves. Fists, then hunger: the open mouth is the party's cue to feed it a bomb, or a friend.
static func _titan(w: World, e: Foe, p: Hero, n: int, rage: bool) -> void:
	e.face = PI / 2
	match e.state:
		&"windup": if e.t >= e.dur: e.enter(&"attack", 0.5); w.emit(&"slam", e.pos); if rage: w.zone(&"ring", e.pos + Vector2(0, 1), 1.5, 1.5, 1)
		&"attack": if e.t >= e.dur: e.enter(&"idle"); e.cd = 1.0
		&"windup2": if e.t >= e.dur: e.enter(&"attack2", 1.9); w.emit(&"breath", e.pos)
		&"attack2":
			e.aim = PI / 2 + e.n * (-1.05 + 2.1 * e.t / e.dur)
			for h in w.heroes: if h.targetable() and absf(angle_difference(e.aim, (h.pos - e.pos - Vector2(0, 0.6)).angle())) < 0.23: Combat.hurt_hero(w, h, 2, e.pos, 8.0)
			if e.t < e.dur: return
			e.enter(&"idle"); e.cd = 1.2
			for i in 1 + n: var q: Hero = w.pick(w.heroes); w.zone(&"fire", Vector2(q.pos.x + w.rng.randf_range(-3, 3), maxf(4.0, q.pos.y + w.rng.randf_range(-2, 2))), 0.8, 4.0, 1)
		_:
			if e.cd > 0.0: e.state = &"idle"; return
			e.think = 0.0; e.goal.x += 1
			if int(e.goal.x) % 3 == 0:
				e.enter(&"windup2", 3.2); e.n = 1 if w.chance(0.5) else -1; w.emit(&"mouth", e.pos + Vector2(0, 1.5))
				if _minions(w) < 1 + n: _call(w, [&"bombug"], 1)
			else:
				e.enter(&"windup", 0.9 if rage else 1.15); w.emit(&"windup", e.pos, {s = e.kind})
				for q: Hero in w.targets().slice(0, 3): w.zone(&"slam", q.pos, 1.75, e.dur, 2)
				if n == 1 or rage: w.zone(&"slam", (p.pos + Vector2(w.rng.randf_range(-4, 4), w.rng.randf_range(-3, 3))).clamp(Vector2(2, 4), Vector2(20, 11)), 1.75, e.dur, 2)

## Snowballs that lock people in ice, or a long bouncing roll that leaves him sat down and dizzy.
static func _yeti(w: World, e: Foe, p: Hero, n: int, rage: bool, dt: float) -> void:
	match e.state:
		&"windup": if e.t >= e.dur: e.enter(&"attack", 1.0); e.n = 0; w.emit(&"slam", e.pos); w.zone(&"ring", e.pos, 1.2, 1.0, 1)
		&"attack":
			if e.n < (2 if rage else 1) and e.t >= 0.15 + e.n * 0.4:
				var k := 5 + n; w.emit(&"spit", e.pos)
				for i in k: var d := Vector2.from_angle((p.pos - e.pos).angle() + TAU * i / k + e.n * PI / k); w.shoot({kind = &"snowball", pos = e.pos + d * 1.4, vel = d * 5.4, r = 0.3, dmg = 1, foe = true, life = 3.0})
				e.n += 1
			if e.t < e.dur: return
			e.enter(&"idle"); e.cd = 1.1
			if rage: for q: Hero in w.targets(): w.zone(&"slam", q.pos, 1.3, 1.0, 1)
		&"windup2":
			if e.t < e.dur * 0.75: e.aim = (p.pos - e.pos).angle(); e.face = e.aim
			if e.t >= e.dur: e.enter(&"attack2", 3.4 if rage else 2.7); e.n = 0; w.emit(&"charge", e.pos)
		&"attack2":
			var d := Vector2.from_angle(e.aim); var s := d * (9.6 if rage else 8.4) * dt; var was := d
			if w.move(e, Vector2(s.x, 0)): d.x = -d.x
			if w.move(e, Vector2(0, s.y)) or (e.pos.y <= 3.4 and d.y < 0.0): d.y = -d.y
			if d != was: e.n += 1; w.emit(&"crash", e.pos); e.aim = lerp_angle(d.angle(), (p.pos - e.pos).angle(), 0.35)
			e.face = e.aim; _crush(w, e, 0.0, 2)
			for o in w.room.things: if o.kind == &"pot" and not o.dead and not o.held_by and o.pos.distance_to(e.pos) < e.r + o.r: o.dead = true; w.emit(&"pot", o.pos)
			if e.t >= e.dur or e.n >= 5:
				w.emit(&"slam", e.pos); e.enter(&"stun", 2.7); e.cd = 0.8
				if _minions(w) < 1 + n: _call(w, [&"penguin", &"snowling", &"slime"], 1 + n / 2)
		_:
			if e.cd > 0.0: _stalk(w, e, p, dt); return
			if w.chance(0.5): e.enter(&"windup", 0.85)
			else: e.enter(&"windup2", 0.9)
			w.emit(&"windup", e.pos, {s = e.kind})

## Two clockwork knights. Beat one and it stops, but the other walks over and winds it up again: stop both, or knock the key out of its hand.
static func _twin(w: World, e: Foe, p: Hero, n: int, rage: bool, dt: float) -> void:
	var other := w.twin(e); var tick := e.kind == &"tick"
	match e.state:
		&"rewind":
			if not other or not other.down: e.enter(&"idle"); return
			e.face = (other.pos - e.pos).angle()
			if e.t < e.dur: return
			other.down = false; other.hp = roundf(other.max_hp * 0.4); other.enter(&"idle"); other.cd = 1.2; e.enter(&"idle"); e.cd = 1.5; w.emit(&"rewound", other.pos)
			return
		&"windup":
			if e.t < e.dur: return
			e.enter(&"attack", 0.9); e.n = 0
			if not tick: w.emit(&"slam", e.pos); w.zone(&"ring", e.pos, 1.2, 1.3, 1)
		&"attack":
			if tick and e.n < (3 if rage else 2) and e.t >= e.n * 0.28:
				var k := 2 + n; w.emit(&"shoot", e.pos)
				for i in k: var d := Vector2.from_angle((p.pos - e.pos).angle() + (i - (k - 1) / 2.0) * 0.42 + e.n * 0.2); w.shoot({kind = &"gear", pos = e.pos + d, vel = d * 6.2, r = 0.28, dmg = 1, foe = true, life = 2.6})
				e.n += 1
			if not tick and rage and e.n == 0 and e.t > 0.45: e.n = 1; w.zone(&"ring", e.pos, 1.2, 1.3, 1); w.emit(&"slam", e.pos)
			if e.t >= e.dur: e.enter(&"idle"); e.cd = 1.3
			return
		&"windup2":
			if e.t < e.dur * 0.7: e.aim = (p.pos - e.pos).angle(); e.face = e.aim
			if e.t >= e.dur: e.enter(&"attack2", 1.1 if tick else 2.6); w.emit(&"charge", e.pos)
			return
		&"attack2":
			if tick:
				var hit := w.move(e, Vector2.from_angle(e.aim) * 12.0 * dt); _crush(w, e, 0.15, 2)
				if hit or e.t >= e.dur: w.emit(&"crash", e.pos); e.enter(&"stun", 1.8 if hit else 0.9); e.cd = 0.9
			else:
				w.move(e, (p.pos - e.pos).normalized() * (4.2 if rage else 3.6) * dt); _crush(w, e, 0.45, 2)
				if e.t >= e.dur: e.enter(&"stun", 1.9); e.cd = 0.9
			return
		_:
			if other and other.down and other.t > 4.0 and e.cd < 1.0:
				if e.pos.distance_to(other.pos) < e.r + other.r + 0.5: e.enter(&"rewind", 4.5 - 0.4 * n); w.emit(&"winding", e.pos)
				else: e.state = &"move"; w.move(e, w.steer(e.pos, other.id, other.pos) * 2.6 * dt); e.face = (other.pos - e.pos).angle(); _crush(w, e, -0.1, 1)
				return
			if e.cd > 0.0 or (other and other.busy() and not rage): _stalk(w, e, p, dt); return
			if w.chance(0.5): e.enter(&"windup", 0.8 if tick else 0.95)
			else: e.enter(&"windup2", 0.85)
			w.emit(&"windup", e.pos, {s = e.kind})
