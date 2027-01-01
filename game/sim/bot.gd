class_name Bot extends RefCounted
## Plays with the same stick and four buttons as a person. Used for playtests, and as an optional companion.
var slot := 0
var skill := 0.6
## Set false to see how a party fares when nobody throws anything.
var teamwork := true
var out := HeroInput.new()
var _react := {}
var _mash := 0.0
var _friend_cd := 0.0
var _mark := -1
var _wait := 0.0
var _last := Vector2.ZERO
var _stuck := 0.0
var _loose := 0.0
var _way := 0.0
var _w: World
var _h: Hero

func _init(s: int, sk := 0.6, team := true) -> void:
	slot = s; skill = sk; teamwork = team

func _tap(b: StringName) -> void:
	if not _h.inp.get(b): out.set(b, true)
func _go(to: Vector2, key := -1) -> void:
	var k := key if key >= 0 else 90000 + floori(to.x) + floori(to.y) * 40
	out.move = _w.steer(_h.pos, k, to)
	if _w.floor_n != GameData.MANOR or _w.line_clear(_h.pos, to): return
	# No way there on foot: which mirror comes out on the right side?
	var f := _w.field(k, to)
	if f[floori(_h.pos.y) * World.W + floori(_h.pos.x)] < 1e5: return
	var best := 1e5
	for o in _w.room.things:
		if o.kind != &"mirror": continue
		var m := _w.mirror_mate(o)
		if not m: continue
		var walk := _w.field(91000 + o.id, o.pos)[floori(_h.pos.y) * World.W + floori(_h.pos.x)]; var then := f[floori(m.pos.y) * World.W + floori(m.pos.x)]
		if walk >= 1e5: continue
		# Two mirrors away: any way out of here will do for now.
		if then >= 1e5: then = 5e4
		if walk + then >= best: continue
		best = walk + then; out.move = _w.steer(_h.pos, 91000 + o.id, o.pos)
		# Still standing on it from last time: step off first.
		if _w.warped.has(_h.id) and o.pos.distance_to(_h.pos) < 0.75: _loose = 0.4; _way = (Vector2(11, 6.5) - o.pos).angle()
func _face(to: Vector2) -> void:
	out.move = (to - _h.pos).normalized() * 0.3
func _roll(key: int) -> bool:
	if _react.size() > 400: _react.clear()
	if not _react.has(key): _react[key] = _w.rng.randf() < skill
	return _react[key]
func _nearest(l: Array) -> Ent:
	var b: Ent = null
	for o: Ent in l: if not b or o.pos.distance_to(_h.pos) < b.pos.distance_to(_h.pos): b = o
	return b
func _away(v: Vector2) -> void:
	out.move = v.normalized()
	if _w.pit(_w.tile(_h.pos + out.move * 0.8)): out.move = out.move.orthogonal()
	if _w.pit(_w.tile(_h.pos + out.move * 0.8)): out.move = -out.move

func think(w: World, dt: float) -> HeroInput:
	_w = w; _h = w.hero(slot)
	out = HeroInput.new()
	if not _h: return out
	_mash += dt; _friend_cd -= dt; _wait -= dt
	if w.scene == &"over" or w.scene == &"victory":
		if w.scene_t > 3.2 and fmod(_mash, 0.5) < 0.1: out.attack = true
		return out
	_decide(dt)
	# Shake loose when wedged against something.
	_stuck = _stuck + dt if out.move.length() > 0.5 and _h.pos.distance_to(_last) < 0.01 and _h.state == &"normal" else maxf(0.0, _stuck - dt * 2.0)
	_last = _h.pos
	# A pot in the way is a pot to smash.
	if out.move.length() > 0.5 and not _h.carry and _h.state == &"normal":
		for o in w.room.things:
			if o.kind == &"pot" and not o.air and not o.held_by and o.pos.distance_to(_h.pos) < 0.95 and absf(angle_difference(out.move.angle(), (o.pos - _h.pos).angle())) < 0.5: _tap(&"attack"); break
	if _stuck > 0.6: _stuck = 0.0; _loose = 0.45; _way += 2.4; if not _h.carry: _tap(&"attack")
	# Walk one way for a moment, long enough to get round whatever it was.
	if _loose > 0.0: _loose -= dt; out.move = Vector2.from_angle(_way)
	return out

func _decide(_dt: float) -> void:
	var w := _w; var p := _h
	var foes := w.foes.filter(func(e: Foe) -> bool: return e.active() and not e.held_by and not e.down)
	# Nearest first, but stick with the last one: halfway between two of them is no place to dither.
	# The way to one behind glass often starts by walking away from it, so hold on to those harder.
	var far := func(e: Foe) -> float: return e.pos.distance_to(p.pos) - (0.0 if e.id != _mark else 1.5 if w.floor_n != GameData.MANOR or w.line_clear(p.pos, e.pos) else 9.0)
	foes.sort_custom(func(a: Foe, b: Foe) -> bool: return far.call(a) < far.call(b))
	_mark = foes[0].id if not foes.is_empty() else -1
	var by := {}
	for o in w.room.things:
		if o.dead or o.held_by or o.air: continue
		if not by.has(o.kind): by[o.kind] = []
		by[o.kind].append(o)
	if p.state == &"ghost":
		var pot := _nearest(by.get(&"pot", []))
		var at: Ent = pot if pot and not foes.is_empty() else foes[0] if not foes.is_empty() else null
		if at: out.move = (at.pos - p.pos).normalized(); if at.pos.distance_to(p.pos) < 1.2 and p.ghost_cd <= 0.0: _tap(&"attack")
		return
	if p.state == &"iced": if fmod(_mash, 0.2) < 0.1: _tap(&"attack")
	if p.state == &"iced": return
	if p.state == &"pinched": if fmod(_mash, 0.26) < 0.13: _tap(&"attack")
	if p.state == &"pinched": return
	if p.state == &"held":
		if not foes.is_empty(): _face(foes[0].pos); if foes[0].pos.distance_to(p.pos) < 6.0: _tap(&"attack")
		return
	if _dodge_danger(foes): return
	var titan: Foe = null
	for e: Foe in foes: if e.kind == &"titan": titan = e
	var hungry := titan and titan.state == &"windup2"
	if p.carry: _carrying(foes, by, titan, hungry); return
	var skull := _nearest(by.get(&"skull", []))
	if skull and by.has(&"altar"):
		var first: Hero = null
		for q in w.living(): if not first or q.pos.distance_to(skull.pos) < first.pos.distance_to(skull.pos): first = q
		if first == p: _go(skull.pos); if p.pos.distance_to(skull.pos) < 1.1: _tap(&"grab")
		if first == p: return
	if hungry and teamwork:
		var plant := _nearest(by.get(&"plant", []).filter(func(o: Thing) -> bool: return not o.on))
		if plant: _go(plant.pos); if plant.pos.distance_to(p.pos) < 1.2: _tap(&"grab")
		if plant: return
		var pal := _nearest(w.living().filter(func(q: Hero) -> bool: return q != p and not q.held_by))
		if pal and p.slot < (pal as Hero).slot: _go(pal.pos); if pal.pos.distance_to(p.pos) < 1.0: _tap(&"grab")
		if pal: return
	# A bat shut in the vault can wait until there is a hole in the wall.
	if w.room.tpl == &"vault" and not w.room.cleared: foes = foes.filter(func(e: Foe) -> bool: return w.field(e.id, e.pos)[floori(p.pos.y) * World.W + floori(p.pos.x)] < 1e5)
	if not foes.is_empty(): _fight(foes, by)
	else: _calm(by)

func _dodge_danger(foes: Array) -> bool:
	var w := _w; var p := _h
	for z in w.zones:
		var d := p.pos.distance_to(z.pos)
		if (z.kind == &"slam" or z.kind == &"glob") and z.t > 0.25 + (1.0 - skill) * 0.5 and d < z.r + 0.35:
			_away(p.pos - z.pos if d > 0.1 else Vector2.RIGHT)
			if z.dur - z.t < 0.3 and not p.carry: _tap(&"dodge")
			return true
		if z.kind == &"ring":
			var gap := d - World.ring_radius(z)
			if gap > 0.0 and gap < 0.8 and _roll(z.id): out.move = (z.pos - p.pos).normalized(); if not p.carry: _tap(&"dodge")
			if gap > 0.0 and gap < 0.8 and _roll(z.id): return true
		if z.kind == &"fire" and d < z.r + 0.2: _away(p.pos - z.pos); return true
	for s in w.shots:
		if s.foe and s.pos.distance_to(p.pos) < 1.6 and absf(angle_difference(s.vel.angle(), (p.pos - s.pos).angle())) < 0.35 and _roll(s.id):
			_away(s.vel.orthogonal()); if not p.carry and s.pos.distance_to(p.pos) < 1.1: _tap(&"dodge")
			return true
	for e: Foe in foes:
		var d := e.pos.distance_to(p.pos); var key := e.id * 1000 + int((w.time - e.t) * 10.0)
		if e.state == &"windup" and not e.boss and d < (5.6 if e.kind == &"boar" else 3.6 if e.kind == &"candle" else 2.6) and e.t > e.dur * 0.72 and absf(angle_difference(e.aim, (p.pos - e.pos).angle())) < 0.5 and _roll(key):
			_away(Vector2.from_angle(e.aim + (1.4 if sin(e.wander) > 0.0 else -1.4))); if not p.carry and e.t > e.dur * 0.85: _tap(&"dodge")
			return true
		if e.kind == &"morel" and e.state == &"attack2" and d < 4.0 and _roll(key): _away(Vector2.from_angle(e.aim + 1.5)); if d < 3.0: _tap(&"dodge")
		if e.kind == &"morel" and e.state == &"attack2" and d < 4.0 and _roll(key): return true
		if ((e.kind == &"yeti" or e.kind == &"tick") and e.state == &"attack2" or e.kind == &"penguin" and e.state == &"attack") and d < e.r + 2.2 and absf(angle_difference(e.aim, (p.pos - e.pos).angle())) < 0.8 and _roll(key): _away(Vector2.from_angle(e.aim + (1.5 if angle_difference(e.aim, (p.pos - e.pos).angle()) > 0.0 else -1.5))); if d < e.r + 1.3 and not p.carry: _tap(&"dodge")
		if ((e.kind == &"yeti" or e.kind == &"tick") and e.state == &"attack2" or e.kind == &"penguin" and e.state == &"attack") and d < e.r + 2.2 and absf(angle_difference(e.aim, (p.pos - e.pos).angle())) < 0.8 and _roll(key): return true
		if (e.kind == &"cogling" and e.state == &"attack" or e.kind == &"tock" and e.state == &"attack2") and d < e.r + 1.7 and _roll(key): _away(p.pos - e.pos); return true
		if e.kind == &"puffer" and e.state == &"attack" and d < 1.5 and not teamwork and _roll(key): _away(p.pos - e.pos); return true
		if e.kind == &"kettle" and (e.state == &"windup" and e.t > 0.3 or e.state == &"attack") and d < 3.6 and _roll(key):
			var o := (p.pos - e.pos).rotated(-e.aim)
			if minf(absf(o.x), absf(o.y)) < 0.75: _away((Vector2(signf(o.x + 0.01) * 0.2, signf(o.y + 0.01)) if absf(o.x) > absf(o.y) else Vector2(signf(o.x + 0.01), signf(o.y + 0.01) * 0.2)).rotated(e.aim))
			if minf(absf(o.x), absf(o.y)) < 0.75: return true
		if e.kind == &"titan" and e.state == &"attack2":
			var rel := angle_difference(e.aim, (p.pos - e.pos - Vector2(0, 0.6)).angle()) * e.n
			if rel > 0.0 and rel < 0.6 and _roll(key): out.move = Vector2.from_angle((p.pos - e.pos).angle() - e.n * PI / 2); if rel < 0.35: _tap(&"dodge")
			if rel > 0.0 and rel < 0.6 and _roll(key): return true
		if e.kind == &"bombug" and e.state == &"stun" and e.fuse < 1.0 and d < 2.3 and not p.carry: _away(p.pos - e.pos); return true
	if (w.spikes_up() or w.spikes_warn()) and w.tile(p.pos) == World.SPIKE: _go(Vector2(11, 5.8)); return true
	return false

func _carrying(foes: Array, by: Dictionary, titan: Foe, hungry: bool) -> void:
	var w := _w; var p := _h; var c := p.carry
	if c is Thing and c.kind == &"skull":
		if by.has(&"altar"):
			var a: Ent = _nearest(by[&"altar"])
			_go(a.pos)
			if a.pos.distance_to(p.pos) < 5.0 and absf(angle_difference(p.face, (a.pos - p.pos).angle())) < 0.3 and w.line_clear(p.pos, a.pos, false): _tap(&"grab")
		return
	var chest := _nearest(by.get(&"chest", []))
	if w.room.tpl == &"plates": for o: Thing in by.get(&"plate", []): if HeroLogic.island_mark(w, o): chest = o
	if c is Hero and (w.room.tpl == &"island" or w.room.tpl == &"plates") and not w.room.cleared and chest:
		if absf(angle_difference(p.face, (chest.pos - p.pos).angle())) < 0.15: _tap(&"grab")
		else: _face(chest.pos)
		return
	if c is Thing and c.kind == &"chicken":
		var nest := _nearest(by.get(&"nest", []))
		if not nest: _tap(&"grab"); return
		if nest.pos.distance_to(p.pos) > 6.2: _go(Vector2(nest.pos.x, 10.5 if p.pos.y > 6.5 else 2.5))
		elif absf(angle_difference(p.face, (nest.pos - p.pos).angle())) < 0.15: _tap(&"grab")
		else: _face(nest.pos)
		return
	if c is Thing and c.kind == &"barrel":
		var spot := _berth(by)
		if spot != Vector2.ZERO and p.pos.distance_to(spot) > 0.3: _go(spot); return
		out.move = Vector2(0.3, 0)
		if absf(p.face) < 0.1: _tap(&"grab")
		return
	var mark: Ent = null
	if w.room.tpl == &"gongs" and not w.room.cleared: mark = _nearest(by.get(&"gong", []).filter(func(o: Thing) -> bool: return not o.on))
	elif w.room.tpl == &"vault" and not w.room.cleared and foes.is_empty(): mark = chest
	if not mark: mark = titan
	if not mark: for e: Foe in foes: if e != c and (not mark or mark.pos.distance_to(p.pos) < 1.0): mark = e
	if not mark: _tap(&"grab"); return
	var d := mark.pos.distance_to(p.pos)
	if titan and not hungry and c is Hero:
		_go(Vector2(titan.pos.x + p.slot - 1.5, 6.0)); if _friend_cd < -5.0: _tap(&"grab")
		return
	if d < 5.6 and absf(angle_difference(p.face, (mark.pos - p.pos).angle())) < 0.35: _tap(&"grab")
	if d > 5.0 or not w.line_clear(p.pos, mark.pos, false): _go(mark.pos)
	else: _face(mark.pos)

func _fight(foes: Array, by: Dictionary) -> void:
	var w := _w; var p := _h
	var e: Foe = foes[0]; var d := e.pos.distance_to(p.pos) - e.r
	if teamwork:
		if foes.size() > 1 and skill > 0.4:
			for f: Foe in foes:
				if (f.state == &"stun" or f.state == &"frozen") and GameData.GRABBABLE.has(f.kind) and not f.air and f.pos.distance_to(p.pos) < 2.2 and (f.kind != &"bombug" or f.fuse > 1.2):
					_go(f.pos); if f.pos.distance_to(p.pos) < 1.2: _tap(&"grab")
					return
		if foes.size() > 2 and _wait <= 0.0:
			for o: Thing in by.get(&"plant", []):
				if not o.on and o.pos.distance_to(p.pos) < 3.5:
					_go(o.pos); if o.pos.distance_to(p.pos) < 1.2: _tap(&"grab"); _wait = 6.0
					return
		if _friend_cd <= 0.0 and foes.size() > 1 and e.pos.distance_to(p.pos) > 2.0:
			for q in w.heroes:
				if q != p and q.state == &"normal" and not q.held_by and q.lift_cd <= 0.0 and q.pos.distance_to(p.pos) < 1.3: _face(q.pos); _tap(&"grab"); _friend_cd = 9.0; return
	for q in w.heroes:
		if q.ice > 0.5 and not q.held_by and q != p and q.pos.distance_to(p.pos) < 3.0 and w.line_clear(p.pos, q.pos):
			if q.pos.distance_to(p.pos) > 1.1: _go(q.pos)
			else: _face(q.pos); _tap(&"grab" if teamwork and foes.size() > 1 else &"attack")
			return
	# Crabs with a friend in their claw come before anything else, then the real Countess, for those with sharp eyes.
	for f: Foe in foes:
		if f.state == &"hold" and f.pos.distance_to(p.pos) < 8.0: e = f; d = e.pos.distance_to(p.pos) - e.r; break
		if f.kind == &"countess" and f.state == &"mimic" and f.t > 0.7 and _roll(f.id * 1000 + int((w.time - f.t) * 10.0)): e = f; d = e.pos.distance_to(p.pos) - e.r; break
	if e.state == &"shell":
		var pot := _nearest(by.get(&"pot", []) + by.get(&"plant", []).filter(func(o: Thing) -> bool: return not o.on))
		if pot: _go(pot.pos); if pot.pos.distance_to(p.pos) < 1.2: _tap(&"grab")
		if pot: return
	# The one holding the key comes first.
	for f: Foe in foes: if f.state == &"rewind": e = f; d = e.pos.distance_to(p.pos) - e.r
	var ranged := p.kind in [&"ranger", &"mage", &"bard"]
	var reach: float = {&"ranger": 8.0, &"mage": 6.0, &"bard": 6.0, &"reaper": 1.9, &"knight": 1.25}[p.kind]
	var clear := w.line_clear(p.pos, e.pos, false)
	# A shot is wider than a look: keep it off the corners.
	if ranged and clear and d > 3.2:
		var o := (e.pos - p.pos).normalized().orthogonal() * 0.2
		clear = w.line_clear(p.pos + o, e.pos + o, false) and w.line_clear(p.pos - o, e.pos - o, false)
	if p.winded or p.stamina < 14.0:
		if d < 3.5: _away(p.pos - e.pos)
		return
	var crowd := foes.filter(func(f: Foe) -> bool: return f.pos.distance_to(p.pos) < (4.4 if p.kind == &"reaper" else 2.7)).size()
	if (crowd >= 2 or e.boss) and p.stamina > 62.0 and (p.kind != &"bard" or p.chord_cd <= 0.0) and d < (7.0 if p.kind == &"ranger" else 2.6): _face(e.pos); _tap(&"skill"); return
	if ranged and d < 2.6 and e.state != &"stun" and fmod(_mash, 0.6) > 0.2: _away((p.pos - e.pos).rotated(0.6))
	elif d > reach or not clear: _go(e.pos, e.id)
	else: _face(e.pos)
	# Get behind a shield rather than hammering on it.
	if e.kind == &"skeleton" and not ranged and e.state != &"stun" and e.state != &"attack" and d < 1.6 and absf(angle_difference(e.face, (p.pos - e.pos).angle())) < 0.9 and p.stamina > 50.0 and fmod(_mash, 1.4) < 0.1: out.move = (e.pos - p.pos).normalized(); _tap(&"dodge"); return
	if d < reach + 0.2 and clear and fmod(_mash, 0.22) < 0.12: _tap(&"attack")

func _calm(by: Dictionary) -> void:
	var w := _w; var p := _h
	var lead := _nearest(w.living().filter(func(q: Hero) -> bool: return not q.bot))
	if w.scene == &"town" and not lead: _go(Vector2(11, 2.4)); return
	if lead and (w.scene == &"town" or w.room.cleared):
		var ped2: Array = by.get(&"pedestal", []).filter(func(o: Thing) -> bool: return not o.on)
		# People pick their relic first, then the buddies take what is left.
		if not ped2.is_empty() and p.stats.get("relic_floor", -1) != w.floor_n and w.living().all(func(q: Hero) -> bool: return q.bot or q.stats.get("relic_floor", -1) == w.floor_n):
			_go(ped2[p.slot % ped2.size()].pos)
			if ped2[p.slot % ped2.size()].pos.distance_to(p.pos) < 1.4: _tap(&"grab")
		elif lead.pos.distance_to(p.pos) > 2.2: _go(lead.pos)
		return
	var chest := _nearest(by.get(&"chest", []).filter(func(o: Thing) -> bool: return not o.on))
	if chest and not w.room.cleared and w.room.tpl == &"island" and w.heroes.size() > 1: _island(chest); return
	if chest and not w.room.cleared and w.room.tpl == &"vault":
		if w.line_clear(p.pos, chest.pos) or w.field(8000, chest.pos)[floori(p.pos.y) * World.W + floori(p.pos.x)] < 1e5:
			_go(chest.pos, 8000)
			if chest.pos.distance_to(p.pos) < 1.3: _tap(&"grab")
		else:
			var plant := _nearest(by.get(&"plant", []).filter(func(o: Thing) -> bool: return not o.on))
			if plant: _go(plant.pos); if plant.pos.distance_to(p.pos) < 1.2: _tap(&"grab")
		return
	if chest: _go(chest.pos); if chest.pos.distance_to(p.pos) < 1.4: _tap(&"grab")
	if chest: return
	if w.room.tpl == &"coop" and not w.room.cleared:
		var birds: Array = by.get(&"chicken", []).filter(func(o: Thing) -> bool: return o.data != &"home")
		birds.sort_custom(func(a: Thing, b: Thing) -> bool: return a.pos.distance_to(p.pos) < b.pos.distance_to(p.pos))
		if birds.is_empty(): return
		var t: Thing = birds[p.slot % birds.size()] if w.heroes.size() > 1 else birds[0]
		_go(t.pos); if t.pos.distance_to(p.pos) < 1.2: _tap(&"grab")
		return
	if w.room.tpl == &"drydock" and not w.room.cleared:
		var spare: Array = by.get(&"barrel", []).filter(func(o: Thing) -> bool: return o.data != &"home" and o.surge <= 0.0 and not (o.on and o.pos.x < 7.0))
		if _berth(by) == Vector2.ZERO or spare.is_empty(): _go(Vector2(2.5, 6.5)); return
		var t: Ent = spare[p.slot % spare.size()]
		_go(t.pos); if t.pos.distance_to(p.pos) < 1.2: _tap(&"grab")
		return
	if w.room.type == &"puzzle" and not w.room.cleared: _latches(by); return
	var ped: Array = by.get(&"pedestal", []).filter(func(o: Thing) -> bool: return not o.on)
	if not ped.is_empty() and p.stats.get("relic_floor", -1) != w.floor_n:
		var t: Thing = ped[p.slot % ped.size()]
		_go(t.pos)
		if t.pos.distance_to(p.pos) < 1.4: _tap(&"grab")
	elif by.has(&"stairs"): _go(by[&"stairs"][w.fork_pick % by[&"stairs"].size()].pos)
	else:
		var dir := next_door(w)
		if dir: _go(World.DOOR_AT[dir] - World.DIR[dir] * 0.2)

func _latches(by: Dictionary) -> void:
	var w := _w; var p := _h
	if w.room.tpl == &"plates":
		# One gets thrown to the middle, the rest share out the corners.
		var mid: Thing = null; var corners: Array[Thing] = []
		for o: Thing in by[&"plate"]:
			if HeroLogic.island_mark(w, o): mid = o
			else: corners.append(o)
		var mates := w.living()
		if mid and mates.size() > 1:
			var there := mates.filter(func(q: Hero) -> bool: return absf(q.pos.x - 11.0) < 2.5 and absf(q.pos.y - 6.5) < 1.2)
			if there.size() > 1 and there.has(p) and p != there[0]:
				# One is plenty out here: hop back.
				out.move = Vector2(signf(p.pos.x - 11.0) if absf(p.pos.x - 11.0) > 0.1 else 1.0, 0); _tap(&"dodge"); return
			if there.has(p): _go(mid.pos); if p.pos.distance_to(mid.pos) < 0.3: out.move = Vector2.ZERO
			if there.has(p): return
			if there.is_empty() and mates.find(p) < 2: _island(mid); return
			mates = mates.filter(func(q: Hero) -> bool: return not there.has(q))
		elif mid: corners.append(mid)
		var i := mates.find(p); var t: Thing = null
		for j in corners.size():
			if (1 if j == 3 and mates.size() == 3 else j % maxi(1, mates.size())) != i: continue
			if not t or (corners[j].t if corners[j].on else 0.0) < (t.t if t.on else 0.0): t = corners[j]
		if t and t.pos.distance_to(p.pos) > 0.25: _go(t.pos)
		return
	var off: Array = by.get(&"gong", []).filter(func(o: Thing) -> bool: return not o.on)
	if off.is_empty(): return
	if w.room.tpl == &"sender":
		var t: Thing = off[p.slot % off.size()]
		if t.pos.distance_to(p.pos) < 1.35: _face(t.pos); _tap(&"attack")
		else: _go(t.pos)
		return
	if p.kind in [&"ranger", &"mage", &"bard"]:
		var t: Thing = off[p.slot % off.size()]
		if t.pos.distance_to(p.pos) > (9.0 if p.kind == &"ranger" else 5.0): _go(Vector2(11 + signf(t.pos.x - 11) * 1.5, 6.5 + (p.slot - 1) * 0.5))
		else: _face(t.pos); _tap(&"attack")
		return
	var pot := _nearest(by.get(&"pot", []))
	if pot: _go(pot.pos); if pot.pos.distance_to(p.pos) < 1.2: _tap(&"grab")

## Where to stand to set a barrel down in line with a dock nobody has seen to yet.
func _berth(by: Dictionary) -> Vector2:
	var open: Array = by.get(&"dock", []).filter(func(d: Thing) -> bool: return not d.on and not by.get(&"barrel", []).any(func(o: Thing) -> bool: return o.on and o.data != &"home" and absf(o.pos.y - d.pos.y) < 0.6))
	if open.is_empty(): return Vector2.ZERO
	return Vector2(3.4, open[_h.slot % open.size()].pos.y)

## One stands at the edge and throws, the other gets thrown.
func _island(chest: Ent) -> void:
	var w := _w; var p := _h
	if w.line_clear(p.pos, chest.pos): _go(chest.pos); if chest.pos.distance_to(p.pos) < 1.4: _tap(&"grab")
	if w.line_clear(p.pos, chest.pos): return
	var mates := w.living().filter(func(q: Hero) -> bool: return not w.line_clear(q.pos, chest.pos))
	if mates.is_empty(): return
	var side := 4.4 if mates[0].pos.x < 11.0 else 17.6
	if p == mates[0]:
		var pal := _nearest(mates.filter(func(q: Hero) -> bool: return q != p and q.pos.distance_to(p.pos) < 1.35))
		if absf(p.pos.x - side) > 0.35 or absf(p.pos.y - 6.5) > 0.35: _go(Vector2(side, 6.5))
		elif pal: _face(pal.pos); _tap(&"grab")
	else: _go(Vector2(side + (-0.8 if side < 11.0 else 0.8), 6.5 + (0.2 if p.slot % 2 else -0.2)))

static func next_door(w: World) -> StringName:
	var back := &""
	var seen := {w.room.id: true}; var q := [[w.room.id, &""]]
	while not q.is_empty():
		var c: Array = q.pop_front(); var rm := w.rooms[c[0]]
		if c[1] and rm != w.room and (not rm.visited or not rm.cleared or rm.owes_key()): return c[1]
		# Nothing left to do? Then back to the way down.
		if rm.things.any(func(o: Thing) -> bool: return o.kind == &"stairs"): back = c[1]
		for d in rm.doors:
			if seen.has(d.to) or (d.locked and w.keys <= 0): continue
			seen[d.to] = true; q.append([d.to, c[1] if c[1] else d.dir])
	return back
