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
		_call(w, {&"hermit": [&"crab", &"puffer"], &"countess": [&"boo", &"candle"], &"slimeking": [&"slime"], &"morel": [&"slime", &"bombug"], &"titan": [&"bombug"], &"yeti": [&"penguin", &"snowling"], &"tick": [&"bombug"], &"tock": [&"cogling"]}[e.kind], 1 + n)
	match e.kind:
		&"slimeking": _slime(w, e, p, n, rage, dt)
		&"morel": _morel(w, e, p, n, rage, dt)
		&"titan": _titan(w, e, p, n, rage)
		&"yeti": _yeti(w, e, p, n, rage, dt)
		&"hermit": _hermit(w, e, p, n, rage, dt)
		&"countess": _countess(w, e, p, n, rage, dt)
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

## A pirate crab under half a ship. Claw slams, a sideways charge to bait into the wall, and when he is cross he pulls everything inside:
## then only a thrown pot, a thrown friend, a bomb or the next wave will get him out.
static func _hermit(w: World, e: Foe, p: Hero, n: int, rage: bool, dt: float) -> void:
	match e.state:
		&"windup": if e.t >= e.dur: e.enter(&"attack", 1.0); e.n = 0; w.emit(&"slam", e.pos + Vector2.from_angle(e.aim) * 2.0); if rage: w.zone(&"ring", e.pos, 1.3, 1.1, 1)
		&"attack":
			if e.n < (2 if rage else 1) and e.t >= 0.2 + e.n * 0.4:
				var k := 4 + n; w.emit(&"bubbles", e.pos)
				for i in k: var d := Vector2.from_angle((p.pos - e.pos).angle() + (i - (k - 1) / 2.0) * 0.38 + e.n * 0.19); w.shoot({kind = &"bubble", pos = e.pos + d * 1.5, vel = d * 4.4, r = 0.3, dmg = 1, foe = true, life = 3.0})
				e.n += 1
			if e.t >= e.dur: e.enter(&"idle"); e.cd = 1.1
		&"windup2":
			if e.t < e.dur * 0.75: e.aim = (p.pos - e.pos).angle(); e.face = e.aim
			if e.t >= e.dur: e.enter(&"attack2", 1.9); w.emit(&"charge", e.pos)
		&"attack2":
			var hit := w.move(e, Vector2.from_angle(e.aim) * (10.0 if rage else 8.8) * dt); _crush(w, e, 0.0, 2)
			for o in w.room.things: if o.kind == &"pot" and not o.dead and not o.held_by and o.pos.distance_to(e.pos) < e.r + o.r: o.dead = true; w.emit(&"pot", o.pos)
			if hit:
				w.emit(&"slam", e.pos); e.enter(&"stun", 2.2); e.cd = 0.8
				if _minions(w) < 1 + n: _call(w, [&"crab", &"puffer"], 1 + n / 2)
			elif e.t >= e.dur: e.enter(&"idle"); e.cd = 0.9
		&"shell":
			# Spins, spraying bubbles in a slow spiral with room to walk between the arms.
			if e.t > 0.7 and e.t >= 0.7 + e.n * 0.17:
				e.n += 1; e.aim += 0.47
				for k in (2 if rage else 1): var d := Vector2.from_angle(e.aim + k * PI); w.shoot({kind = &"bubble", pos = e.pos + d * 1.4, vel = d * 3.7, r = 0.3, dmg = 1, foe = true, life = 3.2})
				if e.n % 4 == 0: w.emit(&"bubbles", e.pos)
			if e.t >= e.dur: e.enter(&"idle"); e.cd = 1.0
		_:
			if e.cd > 0.0: _stalk(w, e, p, dt); return
			e.goal.x += 1
			if int(e.goal.x) % 3 == 0:
				e.enter(&"shell", 5.0); e.n = 0; w.emit(&"shell", e.pos)
				# Something to throw is always close by.
				for i in 2:
					for k in 20:
						var at := e.pos + Vector2.from_angle(w.rng.randf() * TAU) * w.rng.randf_range(2.8, 4.5)
						if w.tile(at) == World.FLOOR and w.room.things.all(func(o: Thing) -> bool: return o.dead or o.pos.distance_to(at) > 0.9): w.add_thing(&"pot", at, &"respawned"); w.emit(&"poof", at); break
				return
			if w.chance(0.5):
				e.enter(&"windup", 0.9); e.aim = (p.pos - e.pos).angle(); e.face = e.aim
				w.zone(&"slam", e.pos + Vector2.from_angle(e.aim) * 2.1, 1.9, 0.9, 2)
			else: e.enter(&"windup2", 0.85)
			w.emit(&"windup", e.pos, {s = e.kind})

## Winkled out: flat on his back with the soft bits showing.
static func crack(w: World, e: Foe) -> void:
	if e.state != &"shell": return
	e.enter(&"stun", 3.0); e.cd = 1.0; w.emit(&"cracked", e.pos); w.hitstop = maxf(w.hitstop, 0.1)
	for s in w.shots: if s.foe: s.life = 0.0

static func _shards(w: World, at: Vector2, to: float, k: int, spread: float, speed: float) -> void:
	w.emit(&"shards", at)
	for i in k: var d := Vector2.from_angle(to + (i - (k - 1) / 2.0) * spread); w.shoot({kind = &"shard", pos = at + d * 1.2, vel = d * speed, r = 0.24, dmg = 1, foe = true, life = 3.0})

## A reflection bursts into slow splinters, unless it was smashed properly.
static func shatter(w: World, e: Foe, clean := false) -> void:
	if e.state == &"dead": return
	e.enter(&"dead", 0.3); w.emit(&"shatter", e.pos)
	if not clean: _shards(w, e.pos, e.wander, 4, PI / 2, 3.2)

static func unmask(w: World, e: Foe) -> void:
	for o: Foe in w.foes.duplicate(): if o.kind == &"reflection": shatter(w, o, true)
	if e.state == &"dead": return
	e.enter(&"stun", 2.6); e.cd = 1.0; w.emit(&"foiled", e.pos)

const SEATS := [Vector2(5.5, 5.0), Vector2(16.5, 5.0), Vector2(11.0, 4.2), Vector2(6.0, 9.0), Vector2(16.0, 9.0)]
## Fans of glass, lunges that go in one mirror and out of another, and a trick: three Countesses, and only the one with the golden hand is real.
static func _countess(w: World, e: Foe, p: Hero, n: int, rage: bool, dt: float) -> void:
	match e.state:
		&"windup": if e.t >= e.dur: e.enter(&"attack", 1.0); e.n = 0
		&"attack":
			if e.n < (3 if rage else 2) and e.t >= e.n * 0.32: _shards(w, e.pos, (p.pos - e.pos).angle() + e.n * 0.16, 3 + n, 0.34, 5.6); e.n += 1
			if e.t >= e.dur: e.enter(&"idle"); e.cd = 1.2
		&"windup2":
			# Fresh out of a mirror she stands by the line she has drawn.
			if e.t < e.dur * 0.7 and not e.glass: e.aim = (p.pos - e.pos).angle(); e.face = e.aim
			if e.t >= e.dur: e.enter(&"attack2", 0.75); w.emit(&"charge", e.pos)
		&"attack2":
			var hit := w.move(e, Vector2.from_angle(e.aim) * 12.5 * dt); _crush(w, e, 0.05, 2); e.face = e.aim
			if not hit and e.t < e.dur: return
			e.n += 1; e.glass = false
			if e.n < (3 if rage else 2): e.enter(&"windup2", 0.5)
			else: e.enter(&"stun", 1.7); e.cd = 0.9
		&"mimic":
			e.face = PI / 2
			if e.t < e.dur: return
			for o: Foe in w.foes.duplicate():
				if o.kind != &"reflection" or o.state == &"dead": continue
				_shards(w, o.pos, (p.pos - o.pos).angle(), 3, 0.4, 4.6); shatter(w, o, true)
			_shards(w, e.pos, (p.pos - e.pos).angle(), 4 + n, 0.34, 5.0); e.enter(&"idle"); e.cd = 1.4
			if _minions(w) < 1 + n: _call(w, [&"boo", &"candle"], 1 + n / 2)
		_:
			if e.cd > 0.0: _stalk(w, e, p, dt); return
			e.goal.x += 1
			if int(e.goal.x) % 3 == 0:
				var seats := w.shuffled(SEATS).filter(func(s: Vector2) -> bool: return w.heroes.all(func(h: Hero) -> bool: return not h.alive() or h.pos.distance_to(s) > 1.9))
				if seats.size() >= 3:
					w.emit(&"split", e.pos); e.pos = seats[0]; e.enter(&"mimic", 3.4)
					for i in [1, 2]: var o := w.add_foe(&"reflection", seats[i]); o.enter(&"mimic"); o.face = PI / 2
					return
			if w.chance(0.5): e.enter(&"windup", 0.85)
			else: e.enter(&"windup2", 0.8); e.n = 0
			w.emit(&"windup", e.pos, {s = e.kind})
