class_name GameView extends Node3D
## Draws the World. Reads state every frame, and turns its events into particles, numbers, sound, shake and rumble.
const HOT := Color(1.0, 0.27, 0.16)
var w: World
var pads: Pads
var sound: Sound
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var decals := Decals.new()
var bits := Bits.new()
var room_view: RoomView
var _seen_room: Room
var _seen_floor := -1
var _actors := {}
var _props := {}
var _labels: Array[Label3D] = []
var _arcs: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _lamps: Array[OmniLight3D] = []
var _dust: GPUParticles3D
var _shake := 0.0
var _clank := 0.0
var _tick := false
var _tick_t := 0.0
var _tick_dt := 0.066
var _rattle := {}
var _slide := Vector3.ZERO
var hud: HUD
var _names := {}
var time := 0.0
## The camera looks down at 55 degrees. Stretching the floor by K makes every tile exactly 24 by 24 screen pixels.
const PX := 24.0
const K := 1.2207746
## World height that covers one screen pixel going up.
const PX_UP := 1.0 / (24.0 * 0.5735764)
const TOP := 40.0

func _init(world: World, p: Pads, s: Sound) -> void:
	w = world; pads = p; sound = s

func _ready() -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 15.0; cam.near = 0.1; cam.far = 80.0
	cam.rotation_degrees.x = -55; add_child(cam)
	sun.rotation_degrees = Vector3(-58, -28, 0); sun.shadow_enabled = true; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0; sun.shadow_blur = 0.0; sun.light_energy = 1.0; add_child(sun)
	var we := WorldEnvironment.new(); env.background_mode = Environment.BG_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env; add_child(we)
	add_child(decals); add_child(bits); decals.scale.z = K
	var ink := MeshInstance3D.new(); var q2 := QuadMesh.new(); q2.size = Vector2(2, 2); q2.flip_faces = true; var om := ShaderMaterial.new(); om.shader = preload("res://pixel/outline.gdshader"); om.render_priority = -100; q2.material = om
	ink.mesh = q2; ink.custom_aabb = AABB(Vector3(-100, -100, -100), Vector3(300, 300, 300)); ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(ink)
	for i in 5: var l := OmniLight3D.new(); l.omni_range = 5.0; l.light_energy = 0.0; add_child(l); _lamps.append(l)
	_dust = GPUParticles3D.new(); _dust.amount = 70; _dust.lifetime = 6.0; _dust.preprocess = 6.0; _dust.visibility_aabb = AABB(Vector3(-14, -2, -9), Vector3(28, 8, 18)); _dust.position = Vector3(11, 1.5, 6.5)
	var m := ParticleProcessMaterial.new(); m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents = Vector3(12, 1.5, 7); m.gravity = Vector3(0, 0.08, 0)
	m.initial_velocity_min = 0.1; m.initial_velocity_max = 0.4; m.spread = 180; m.turbulence_enabled = true; m.turbulence_noise_strength = 0.4
	var fade := Gradient.new(); fade.set_color(0, Color(1, 1, 1, 0)); fade.set_color(1, Color(1, 1, 1, 0)); fade.add_point(0.5, Color(1, 1, 1, 0.8))
	var gt := GradientTexture1D.new(); gt.gradient = fade; m.color_ramp = gt; _dust.process_material = m
	var q := QuadMesh.new(); q.size = Vector2(0.042, 0.042); var qm := StandardMaterial3D.new(); qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.vertex_color_use_as_albedo = true; qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; q.material = qm; _dust.draw_pass_1 = q
	add_child(_dust)

static func at(p: Vector2, y := 0.0) -> Vector3: return Vector3(p.x, y, p.y * K)
static func col(slot: int) -> Color: return GameData.PLAYER_COLORS[slot]
static func yaw(face: float) -> float: return PI / 2 - face

## Sprites have a fixed set of facings and hold each drawing for a few frames; so do these.
func _turn(m: Node3D, to: float, speed: float) -> void:
	var a: float = lerp_angle(m.get_meta("yaw", to), to, minf(1.0, speed)); m.set_meta("yaw", a)
	m.rotation.y = snappedf(a, TAU / 16.0)

func _pose(m: CharacterModel, st: String, u: float, spd: float, combo: int, carrying: bool, frozen := false) -> void:
	var key := "%s%d%s" % [st, combo, carrying]
	if not _tick and m.get_meta("pose", "") == key: return
	m.set_meta("pose", key); m.pose(st, u, spd, combo, carrying, 0.0 if frozen else _tick_dt)

func _process(dt: float) -> void:
	time += dt; _tick_t += dt; _tick = _tick_t >= 1.0 / 15.0
	if _tick: _tick_dt = _tick_t; _tick_t = 0.0
	if w.room != _seen_room or w.floor_n != _seen_floor: _new_room()
	room_view.refresh(dt)
	for e in w.events: _event(e)
	w.events.clear()
	_sync(dt); _marks(dt); _lights()
	decals.flush()
	_shake = maxf(0.0, _shake - dt * 2.2); _slide = _slide.lerp(Vector3.ZERO, 1.0 - exp(-dt * 11.0))
	var s := _shake * _shake * 0.55
	# The ortho camera looks at HOME; keep it far enough back that nothing clips.
	# Whole pixels only, or the painted floor would shimmer.
	var c := Vector2(11.0 + randf_range(-s, s) + _slide.x, (180.0 - TOP) / PX + randf_range(-s, s) + _slide.z)
	c = (c * PX).round() / PX
	cam.position = cam.basis.x * c.x - cam.basis.y * c.y + cam.basis.z * 30.0

func _new_room() -> void:
	# Paint the rest of the floor in the background while everyone is busy in the first room.
	for r in w.rooms: Painter.begin(r, Painter.TOWN if r.type == &"town" else w.floor_n, w.floor_n)
	_seen_room = w.room; _seen_floor = w.floor_n
	if room_view: room_view.queue_free()
	for d: Dictionary in [_actors, _props]:
		for id: int in d: d[id].queue_free()
		d.clear()
	room_view = RoomView.new(); add_child(room_view); room_view.build(w)
	var t := room_view.theme
	env.background_color = t.bg; sun.light_color = t.light
	(_dust.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_color = t.lamp
	_arcs.clear(); _beams.clear()

func shake(n: float) -> void: _shake = minf(1.0, maxf(_shake, n))

func _actor(id: int, kind: String, tint := Color.WHITE) -> CharacterModel:
	var key := kind + tint.to_html()
	if _actors.has(id) and _actors[id].get_meta("key") != key: _actors[id].queue_free(); _actors.erase(id)
	if not _actors.has(id): var m := CharacterModel.create(kind, tint); m.set_meta("key", key); add_child(m); _actors[id] = m
	return _actors[id]

func _prop(id: int, kind: String, tint := Color.WHITE) -> PropModel:
	if _props.has(id) and _props[id].get_meta("key") != kind: _props[id].queue_free(); _props.erase(id)
	if not _props.has(id): var m := PropModel.create(kind, tint); m.set_meta("key", kind); add_child(m); _props[id] = m
	return _props[id]

func _sync(dt: float) -> void:
	var live := {}
	for h in w.heroes:
		live[h.id] = true
		if not h.alive():
			var g := _actor(h.id, "ghost", col(h.slot)); g.position = at(h.pos, 0.35 + sin(time * 3.0) * 0.1); _turn(g, yaw(h.face), dt * 12); _pose(g, "idle", 0, 1, 0, false); continue
		var m := _actor(h.id, h.kind, col(h.slot))
		var st := String(h.state); var u := clampf(h.t / h.dur, 0, 1) if h.dur > 0 else 0.0
		var spd := h.inp.move.length()
		if h.state == &"normal": st = "move" if spd > 0.1 else "idle"
		elif h.state == &"held" and h.held_atk > 0.0: st = "attack"; u = 1.0 - h.held_atk / 0.34
		elif h.state in [&"hurt", &"iced", &"pinched"]: st = "stun"
		elif h.state == &"fall": st = "thrown"
		m.position = at(h.pos + (Vector2(0, u * 0.35) if h.state == &"fall" else Vector2.ZERO), h.z)
		m.scale = Vector3.ONE * (1.0 - u * 0.85 if h.state == &"fall" else 1.0)
		_turn(m, yaw(h.face), dt * (40.0 if h.state == &"attack" else 22.0))
		_pose(m, st, u, spd, h.combo, h.carry != null, h.ice > 0.0); _ice(m, h.ice > 0.0, h)
		if h.state == &"pinched": m.rotation.z = 0.0; m.position.x += sin(time * 50.0) * 0.05
		if h.pep > 0.0 and randf() < 0.12: bits.burst(at(h.pos, h.z + 1.7), [Color("fbff86"), Color("f04f78"), Color("8ff8e2")], 1, 0.7, 0.14, 0.6, 1.6, 0.0)
		if h.state == &"iced": m.position.x += sin(time * 70.0) * (0.05 if h.ice < 0.9 else 0.0)
		m.rotation.x = 0.0; m.rotation.z = 0.0
		if h.gulp > 0.0:
			# Head first in the titan's mouth, boots kicking.
			m.position = at(h.pos, 3.1); m.rotation.x = PI * 0.8 + sin(time * 34.0) * 0.16; m.rotation.z = sin(time * 27.0) * 0.2
		elif h.state == &"thrown":
			# Tumble about the middle rather than the feet.
			m.rotation.x = h.t * 13.0; m.position += Vector3(0, m.height * 0.5, 0) - m.basis.y.normalized() * m.height * 0.5
		if _rattle.get(h.id, 0.0) > 0.0: _rattle[h.id] -= dt; m.rotation.z += sin(time * 60.0) * 0.22
		m.set_flash(0.35 if h.iframes > 0.1 and h.state != &"dodge" and fmod(time, 0.2) < 0.1 else 0.0)
	for e in w.foes:
		live[e.id] = true
		var m := _actor(e.id, "countess" if e.kind == &"reflection" else String(e.kind))
		var u := clampf(e.t / e.dur, 0, 1) if e.dur > 0 else 0.0
		var st := String(e.state)
		var held_y := 0.0
		if e.state == &"spawn": st = "idle"; m.scale = Vector3.ONE * ease(u, 0.3)
		else: m.scale = Vector3.ONE
		if e.state == &"frozen": st = "stun"
		elif e.state == &"rewind": st = "skill"; u = fmod(e.t * 1.4, 1.0)
		elif e.state in [&"hold", &"shell", &"shy", &"mimic"] or (e.kind == &"puffer" and e.state in [&"attack", &"held", &"thrown"]): st = "skill"; u = minf(0.6, e.t * 2.4)
		if e.state == &"shell" and e.t > 0.7: e.face += dt * 9.0
		if e.champ: m.scale *= 1.25
		var jitter := Vector2(randf_range(-0.04, 0.04), 0) if e.stop > 0.0 or (e.kind == &"bombug" and e.state == &"stun" and e.fuse < 1.0) else Vector2.ZERO
		m.position = at(e.pos + jitter, e.z + held_y); _turn(m, yaw(e.face if e.state != &"thrown" else e.face + time * 12.0), dt * 16.0)
		_pose(m, st, u, 1.0 if e.state == &"move" else 0.0, 0, false, e.state == &"frozen" or e.down)
		var blink := 0.6 if e.kind == &"bombug" and e.state in [&"stun", &"held"] and fmod(time, maxf(0.08, e.fuse * 0.14)) < maxf(0.04, e.fuse * 0.07) else 0.0
		m.set_flash(maxf(e.flash * (0.22 if e.boss else 0.55), blink))
		_ice(m, e.state == &"frozen", e); _gold(m, e.kind == &"countess" and e.state == &"mimic" and e.t > 0.6)
	for id: int in _actors.keys(): if not live.has(id): _actors[id].queue_free(); _actors.erase(id)
	live.clear()
	for o in w.room.things: live[o.id] = true; _thing(o, dt)
	for k in w.room.pickups:
		live[k.id] = true; var m := _prop(k.id, String(k.kind)); m.position = at(k.pos, k.z + 0.12 + sin(time * 4 + k.id) * 0.05); m.pose("idle", 0, dt)
		if k.kind == &"key": m.scale = Vector3.ONE * 1.4
	for s in w.shots:
		live[s.id] = true; var m := _prop(s.id, String(s.kind)); m.position = at(s.pos, 0.55); m.rotation.y = yaw(s.vel.angle()); m.pose("idle", 0, dt)
		if s.kind == &"snowball": _rim(m); bits.burst(at(s.pos - s.vel.normalized() * 0.3, 0.55), [Color("4d65b4")], 1, 0.1, 0.13, 0.22, 0.0, 0.0)
		if s.fire and randf() < 0.7: bits.burst(at(s.pos, 0.55), [Color("ffb52e"), Color("ff5a1f")], 1, 0.6, 0.16, 0.3, 0.8, -2.0)
		elif s.kind == &"bolt" and randf() < 0.4: bits.burst(at(s.pos, 0.55), [Color("9ff4ff")], 1, 0.4, 0.09, 0.3, 0.4, 0.0)
	for id: int in _props.keys(): if not live.has(id): _props[id].queue_free(); _props.erase(id)

## The one honest hand in the room: the real Countess cannot help showing off.
func _gold(m: CharacterModel, on: bool) -> void:
	var g: Node3D = m.get_node_or_null("gold")
	if not on:
		if g: g.queue_free(); m.remove_child(g)
		return
	if not g:
		# A palm, three fingers and a thumb, each with its own dark rim, held up on the side without the mirror.
		g = Node3D.new(); g.name = "gold"; m.add_child(g)
		for f: Array in [[Vector3.ZERO, 0.34], [Vector3(-0.27, 0.42, 0), 0.15], [Vector3(0, 0.52, 0), 0.16], [Vector3(0.27, 0.42, 0), 0.15], [Vector3(0.44, 0.05, 0), 0.14]]:
			for rim in 2:
				var ball := MeshInstance3D.new(); var s := SphereMesh.new(); var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = Color("2e222f") if rim else Color("f9c22b") if f[1] > 0.2 else Color("fbff86")
				if rim: mat.cull_mode = BaseMaterial3D.CULL_FRONT
				s.radius = f[1] + rim * 0.08; s.height = s.radius * 2.0; s.material = mat; ball.mesh = s; ball.position = f[0]; g.add_child(ball)
	g.position = Vector3(-1.75, 2.5 + sin(time * 5.0) * 0.1, 0.5); g.rotation.z = sin(time * 8.0) * 0.25
	if randf() < 0.6: bits.burst(g.global_position, [Color("fbff86"), Color("f9c22b")], 1, 2.6, 0.18, 0.5, 2.0, 0.0)

## A dark shell two pixels wider than the ball, seen from inside, so white snow shows up on pale ice.
func _rim(m: Node3D) -> void:
	if m.has_node("rim"): return
	var ball := MeshInstance3D.new(); var s := SphereMesh.new(); var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.cull_mode = BaseMaterial3D.CULL_FRONT; mat.albedo_color = Color("323353")
	s.radius = 0.3; s.height = 0.6; s.radial_segments = 16; s.rings = 8; s.material = mat; ball.mesh = s; ball.name = "rim"; m.add_child(ball)

func _ice(m: CharacterModel, on: bool, e: Ent) -> void:
	var ice: MeshInstance3D = m.get_node_or_null("ice")
	if not on:
		if ice: ice.queue_free(); m.remove_child(ice)
		return
	if ice: return
	ice = MeshInstance3D.new(); ice.name = "ice"; var b := BoxMesh.new(); b.size = Vector3(e.r * 2.5, m.height * 1.05, e.r * 2.5)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.55, 0.9, 1.0, 0.5); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.emission_enabled = true; mat.emission = Color(0.2, 0.5, 0.7); mat.rim_enabled = true
	b.material = mat; ice.mesh = b; ice.position.y = m.height * 0.5; ice.rotation.y = 0.4; m.add_child(ice)

func _thing(o: Thing, dt: float) -> void:
	if o.kind in [&"plot", &"nest", &"dock"]: return
	if o.kind == &"skull" or o.kind == &"stand":
		var m := _prop_actor(o); m.position = at(o.pos, o.z + (0.1 if o.kind == &"skull" else 0.0))
		if o.kind == &"skull": m.rotation.y = sin(time * 3.0) * 0.3 if not o.air else time * 14.0; _pose(m, "idle", 0, 0, 0, false)
		else: _pose(m, "idle", 0, 0, 0, false)
		return
	var kind := "mirror_" + String(o.data) if o.kind == &"mirror" else "noticeboard" if o.kind == &"board" else String(o.kind)
	var fresh := not _props.has(o.id)
	var m := _prop(o.id, kind, Color("ffcf3f") if o.data == &"key" else Color.WHITE)
	m.position = at(o.pos, o.z)
	match o.kind:
		&"pot": m.pose("haunted" if o.air and o.thrower and not o.thrower.alive() else "idle", 0, dt); if o.air: m.rotation.x += dt * 9.0
		&"bomb": m.pose("lit", 1.0 - clampf(o.t / 2.8, 0, 1), dt); if randf() < 0.5: bits.burst(at(o.pos, o.z + 0.75), [Color("ffe08a"), Color("ff8a2e")], 1, 1.0, 0.07, 0.25, 1.5)
		&"plant": m.pose("empty" if o.on else "ready", 1.0 - clampf(o.t / 5.0, 0, 1), dt)
		&"chest": o.t = minf(1.0, o.t + dt * 2.5) if o.on else 0.0; m.pose("open" if o.on else "closed", o.t, dt)
		&"altar": m.pose("calling" if w.living().size() < w.heroes.size() else "idle", 0, dt)
		&"plate", &"gong": m.pose("on" if o.on else "off", 1.0 if w.room.cleared else clampf(o.t / maxf(0.1, o.vel.x), 0, 1), dt)
		&"pedestal":
			m.pose("empty" if o.on else "full", 0, dt)
			if fresh: var r := PropModel.create("relic_" + String(o.data)); r.name = "relic"; r.position.y = m.height + 0.15; r.scale = Vector3.ONE * 1.25; m.add_child(r)
			var rel: Node = m.get_node_or_null("relic")
			if rel: rel.visible = not o.on; rel.pose("idle", 0, dt)
		&"barrel":
			# It rides low and rocks in the water.
			if w.pit(w.tile(o.pos)) and not o.held_by: m.position.y = -0.2 + sin(time * 6.0) * 0.08; m.rotation.z = sin(time * 5.0) * 0.22; if randf() < 0.3: bits.burst(at(o.pos, 0.05), [Color.WHITE, Color("8fd3ff")], 1, 1.2, 0.14, 0.4, 0.8)
			else: m.rotation.z = 0.0
		&"stairs": if fresh and o.data == &"next" and w.fork_pick >= 0 and w.room.things.filter(func(q: Thing) -> bool: return q.kind == &"stairs").size() > 1: var post := PropModel.create("signpost"); post.position = Vector3(-1.75, 0, 0.3); m.add_child(post)
		&"dummy": m.pose("hit" if o.t > 0 else "idle", o.t / 0.4, dt)
		&"chicken": m.rotation.y = lerp_angle(m.rotation.y, yaw(o.face), minf(1, dt * 8)); m.pose("held" if o.held_by or o.air else "move" if o.n else "idle", 0, dt)
		_: m.pose("idle", 0, dt)

## Skulls and outfit stands use character models but live and die with the room's things.
func _prop_actor(o: Thing) -> CharacterModel:
	var id := -o.id
	if not _names.has(id) or not is_instance_valid(_names[id]):
		var m := CharacterModel.create("skull" if o.kind == &"skull" else String(o.data), col(o.n) if o.kind == &"skull" else Color("b9b2a6"))
		if o.kind == &"skull": m.scale = Vector3.ONE * 1.25
		room_view.add_child(m); _names[id] = m; o.set_meta("node", m)
	return _names[id]

func _marks(dt: float) -> void:
	for id: int in _names.keys():
		if not is_instance_valid(_names[id]): _names.erase(id); continue
		if not w.room.things.any(func(o: Thing) -> bool: return -o.id == id): _names[id].queue_free(); _names.erase(id)
	for o in w.room.things:
		if o.kind == &"stairs":
			if w.door_t > 0.0 and w.door_dir == &"" and w.door_for == StringName("stairs%d" % o.n): decals.put(Decals.RING, o.pos, Vector2(1.5, 1.5), Color("fff0a8"), 0.95); decals.put(Decals.DANGER, o.pos, Vector2(1.5, 1.5), Color("ffe27a"), w.door_t)
		if o.kind == &"nest" and not w.room.cleared: decals.put(Decals.RING, Vector2(11, 6.5), Vector2(1.5, 1.5), Color("ffe27a"), 0.8 + 0.15 * sin(time * 4.0)); decals.put(Decals.RING, Vector2(11, 6.5), Vector2(0.7, 0.7), Color("ffe27a"), 0.8 + 0.15 * sin(time * 4.0 + 1.5))
		if o.kind == &"chicken" and w.room.tpl == &"coop" and o.data != &"home" and not o.held_by and not o.air and not w.room.cleared: decals.put(Decals.RING, o.pos, Vector2(0.6, 0.6), Color("ffe27a"), 0.9)
		if o.kind == &"skull" and not o.held_by: decals.put(Decals.RING, o.pos, Vector2(0.9, 0.9), col(o.n), 0.75 + 0.2 * sin(time * 6.0))
		if (o.kind == &"plate" or o.kind == &"gong") and o.on and not w.room.cleared:
			# A shrinking disc: how long until this one lets go.
			var left := clampf(o.t / maxf(0.1, o.vel.x), 0, 1); var c := Color("8effc8").lerp(Color("ff6a3c"), 1.0 - minf(1.0, left * 1.6))
			decals.put(Decals.DANGER, o.pos, Vector2(1.15, 1.15), c, left)
		if o.kind == &"altar" and w.living().size() < w.heroes.size(): decals.put(Decals.RING, o.pos, Vector2(1.4, 1.4), Color("7dfff0"), fmod(time, 1.0))
	_tide(); _doorways()
	if w.door_t > 0.0 and w.door_dir: var c: Vector2 = World.DOOR_AT[w.door_dir]; decals.put(Decals.DANGER, c, Vector2(1.3, 1.3), Color("ffe27a"), w.door_t)
	for h in w.heroes:
		if h.state == &"fall": continue
		decals.put(Decals.PLAYER, h.pos, Vector2(0.52, 0.52), col(h.slot))
		if h.pep > 0.0: decals.put(Decals.RING, h.pos, Vector2(0.72, 0.72), Color("fbff86"), 0.8 + 0.12 * sin(time * 12.0))
		if h.carry:
			# Show exactly where a throw will land.
			var f := Combat.forecast(w, h.carry, h.pos, HeroLogic.throw_velocity(w, h), HeroLogic.throw_lift(h))
			var tone := Color("ffa62e") if f.pit else col(h.slot)
			for i in range(1, f.path.size() - 1): decals.put(Decals.PLAYER, f.path[i], Vector2(0.1, 0.1), Color(tone, 0.8))
			decals.put(Decals.RING, f.at, Vector2(0.75, 0.75), tone, 0.85)
			if f.pit: decals.put(Decals.DANGER, f.at, Vector2(0.55, 0.55), tone, fmod(time * 1.5, 1.0))
	for z in w.zones:
		match z.kind:
			&"slam": decals.put(Decals.DANGER, z.pos, Vector2(z.r, z.r), HOT, z.t / z.dur)
			&"glob":
				decals.put(Decals.DANGER, z.pos, Vector2(z.r, z.r), Color("ff4fa0"), z.t / z.dur)
				if z.has("from"): var u: float = z.t / z.dur; bits.burst(at(z.from.lerp(z.pos, u), 0.6 + sin(u * PI) * 3.0), [Color("ff4fa0"), Color("ffd0ea")], 1, 0.2, 0.3, 0.12, 0.0, 0.0)
			&"ring": var r := World.ring_radius(z) + 0.2; decals.put(Decals.SHOCK, z.pos, Vector2(r, r), HOT)
			&"spawn": decals.put(Decals.SPAWN, z.pos, Vector2(0.85, 0.85), Color("c77dff"), z.t / z.dur)
			&"steam":
				for i in 4:
					decals.lane(z.pos, z.a + i * PI / 2, 3.4, 0.84, HOT, 1.0)
					bits.burst(at(z.pos + Vector2.from_angle(z.a + i * PI / 2) * randf_range(0.5, 3.3), 0.5), [Color.WHITE, Color("c7dcd0")], 1, 0.9, 0.34, 0.3, 1.5, 0.0)
			&"fire": decals.put(Decals.DANGER, z.pos, Vector2(z.r, z.r), Color("ff7a1f"), 1.0); if randf() < 0.5: bits.burst(at(z.pos + Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)), 0.1), [Color("ffc02e"), Color("ff5a1f")], 1, 0.4, 0.2, 0.5, 2.0, -1.0)
	for e in w.foes:
		var u := e.t / maxf(0.01, e.dur)
		if e.state == &"windup":
			match e.kind:
				&"crab": decals.lane(e.pos, e.aim, 2.7, 1.5, HOT, u)
				&"puffer": decals.put(Decals.DANGER, e.pos, Vector2(0.95, 0.95), HOT, u)
				&"boo": decals.lane(e.pos, e.aim, 3.2, 0.9, HOT, u)
				&"candle": decals.lane(e.pos, e.aim, 3.5, 1.2, HOT, u)
				&"boar": decals.lane(e.pos, e.aim, 7.0, 1.2, HOT, u)
				&"archer": decals.lane(e.pos, e.aim, 9.0, 0.35, HOT, u)
				&"snowling": decals.lane(e.pos, e.aim, 9.0, 0.5, Color("4d9be6"), u)
				&"penguin": decals.lane(e.pos, e.aim, 7.0, 0.9, HOT, u)
				&"cogling": decals.put(Decals.DANGER, e.pos, Vector2(1.5, 1.5), HOT, u)
				&"kettle": for i in 4: decals.lane(e.pos, e.aim + i * PI / 2, 3.4, 0.84, HOT, u)
				&"slime", &"bombug", &"bat": decals.lane(e.pos, e.aim, 2.6, 0.8, HOT, u)
				&"skeleton": decals.put(Decals.SLASH, e.pos, Vector2(1.7, 1.7), HOT, 0.25, yaw(e.aim), 0.03, 2.0)
		if e.kind == &"yeti" and e.state == &"windup2": decals.lane(e.pos, e.aim, 12.0, 2.7, HOT, u)
		if e.champ: decals.put(Decals.RING, e.pos, Vector2.ONE * (e.r + 0.45), Color("f9c22b"), 0.82 + 0.1 * sin(time * 7.0)); if randf() < 0.15: bits.burst(at(e.pos, 1.5), [Color("fbff86")], 1, 0.8, 0.13, 0.5, 1.2, 0.0)
		if e.kind == &"puffer" and e.state == &"attack": decals.put(Decals.RING, e.pos, Vector2.ONE * (e.r + 0.4), HOT, 0.95)
		if e.kind == &"candle" and e.state == &"attack":
			for i in 3: bits.burst(at(e.pos + Vector2.from_angle(e.aim) * randf_range(0.4, 3.3), 0.6), [Color("fff0a0"), Color("ffa62e"), Color("ff4a1f")], 2, 0.9, 0.28, 0.3, 1.0, -2.0)
		if e.kind == &"hermit" and e.state == &"windup2": decals.lane(e.pos, e.aim, 12.0, 2.9, HOT, u)
		if e.kind == &"countess" and e.state == &"windup2": decals.lane(e.pos, e.aim, 9.4, 2.4, HOT, u)
		if e.state == &"shell": decals.put(Decals.RING, e.pos, Vector2.ONE * (2.0 + 0.15 * sin(time * 8.0)), Color("fbff86"), 0.9)
		if e.kind == &"tick" and e.state == &"windup2": decals.lane(e.pos, e.aim, 11.0, 2.0, HOT, u)
		if e.kind == &"tock" and e.state == &"windup2": decals.put(Decals.DANGER, e.pos, Vector2(2.1, 2.1), HOT, u)
		if (e.kind == &"cogling" and e.state == &"attack") or (e.kind == &"tock" and e.state == &"attack2"): decals.put(Decals.RING, e.pos, Vector2.ONE * (e.r + 0.65), HOT, 0.95)
		if e.down: decals.put(Decals.RING, e.pos, Vector2(1.5, 1.5), Color("8ff8e2"), 0.8)
		if e.state == &"rewind":
			# How much longer until its twin is back on its feet.
			var o := w.twin(e)
			if o: decals.put(Decals.DANGER, o.pos, Vector2(1.7, 1.7), Color("ffe27a"), u)
			if o and randf() < 0.4: bits.burst(at(o.pos, 2.6), [Color("ffe27a")], 1, 1.5, 0.14, 0.4, 2.0)
		if e.kind == &"morel" and e.state == &"windup2": decals.lane(e.pos, e.aim, 12.0, 2.4, HOT, u)
		if e.kind == &"titan" and e.state == &"windup2":
			decals.put(Decals.RING, e.pos + Vector2(0, 1.6), Vector2(1.6, 1.6), Color("ffd84a"), 1.0 - fmod(time * 1.5, 0.9))
			if u > 0.6: decals.lane(e.pos + Vector2(0, 0.6), PI / 2 - 1.05 * e.n, 12.0, 1.5, HOT, u)
		if e.kind == &"titan" and e.state == &"attack2":
			for i in 7: var d := randf_range(1.2, 11.0); bits.burst(at(e.pos + Vector2(0, 0.6) + Vector2.from_angle(e.aim + randf_range(-0.16, 0.16)) * d, 0.7), [Color("fff0a0"), Color("ffa62e"), Color("ff4a1f")], 2, 1.6, 0.34, 0.32, 1.0, -2.0)
			decals.lane(e.pos + Vector2(0, 0.6), e.aim, 12.0, 2.6, Color(1.0, 0.5, 0.1), 1.0); shake(0.25)
		if e.state == &"stun" and not e.held_by and not e.down:
			for i in 3: var a := time * 5.0 + i * TAU / 3; bits.burst(at(e.pos + Vector2.from_angle(a) * (e.r + 0.1), (2.6 if e.boss else 1.1) + e.z), [Color("ffe65c")], 1 if randf() < 0.35 else 0, 0.05, 0.13, 0.2, 0.0, 0.0)
	for a in _arcs:
		a.t += dt
		decals.put(Decals.SLASH, a.at, Vector2(a.r, a.r), a.c, a.t / a.d, yaw(a.a), 0.7 + a.z, a.arc)
	_arcs = _arcs.filter(func(a: Dictionary) -> bool: return a.t < a.d)
	for b in _beams: b.t += dt; decals.put(Decals.RING, b.at, Vector2.ONE * b.r * ease(b.t / b.d, 0.4), Color(b.c, 1.0 - b.t / b.d), 0.95, 0, 0.06)
	_beams = _beams.filter(func(b: Dictionary) -> bool: return b.t < b.d)

## The tide: arrows and a bell first, with the dry spots lit up, then a wall of foam from side to side.
func _tide() -> void:
	const SEA := Color("30e1b9")
	var warn := w.tide_warning(); var at_x := w.crest(); var go := 0.0 if w.tide_dir > 0.0 else PI
	if warn > 0.0 or at_x >= 0.0:
		for j in range(1, World.H - 1):
			for i in range(1, World.W - 1):
				var q := Vector2(i + 0.5, j + 0.5)
				if World.ground(w.tile(q)) and w.sheltered(q): decals.put(Decals.LEE, q, Vector2(0.5, 0.5), SEA, maxf(warn, 0.6))
	if warn > 0.0: for y: float in [2.6, 6.5, 10.4]: decals.lane(Vector2(1.0 if w.tide_dir > 0.0 else 21.0, y), go, 20.0, 0.9, Color("4d9be6"), warn)
	if at_x >= 0.0:
		decals.put(Decals.WAVE, Vector2(clampf(at_x - w.tide_dir * 1.3, 1.0, 21.0), 6.5), Vector2(2.0, 5.5), Color("4d9be6"), 1.0, go, 0.05, 5.5)
		for i in 4: bits.burst(at(Vector2(at_x, randf_range(1.2, 11.8)), 0.3), [Color.WHITE, Color("8fd3ff"), SEA], 1, 1.8, 0.24, 0.4, 2.4)

## Mirrors show where they lead when somebody comes near, and docks where a barrel has to go.
func _doorways() -> void:
	for o in w.room.things:
		if o.kind == &"mirror":
			var tone := Color("f04f78") if o.data == &"a" else Color("30e1b9"); var mate := w.mirror_mate(o)
			if not mate: continue
			decals.put(Decals.RING, o.pos, Vector2(0.85, 0.85), tone, 0.86 + 0.08 * sin(time * 3.0 + o.id))
			if not w.heroes.any(func(h: Hero) -> bool: return h.alive() and h.pos.distance_to(o.pos) < 2.2): continue
			var gap := o.pos.distance_to(mate.pos); var k := fmod(time * 5.0, 0.9)
			while k < gap: decals.put(Decals.PLAYER, o.pos.lerp(mate.pos, k / gap), Vector2(0.11, 0.11), tone); k += 0.9
			decals.put(Decals.DANGER, mate.pos, Vector2(0.95, 0.95), tone, fmod(time, 1.0))
		elif o.kind == &"dock":
			decals.put(Decals.DANGER, o.pos, Vector2(0.62, 0.62), Color("8effc8") if o.on else Color("ffe27a"), 1.0 if o.on else fmod(time, 1.0))
			if not o.on: decals.lane(Vector2(2.2, o.pos.y), 0.0, o.pos.x - 2.9, 0.34, Color("ffe27a"), 0.0)

func _lights() -> void:
	var spots := []
	for o in w.room.things:
		if o.kind == &"brazier": spots.append([at(o.pos, 1.4), room_view.theme.lamp, 1.3 + 0.15 * sin(time * 13 + o.id)])
		elif o.kind == &"altar" and w.scene == &"dungeon": spots.append([at(o.pos, 1.2), Color("5cf5e6"), 1.8 if w.living().size() < w.heroes.size() else 0.7])
	for i in _lamps.size():
		_lamps[i].visible = i < spots.size()
		if i < spots.size(): _lamps[i].position = spots[i][0]; _lamps[i].light_color = spots[i][1]; _lamps[i].light_energy = spots[i][2]

## Sizes come in as the old point sizes; anything shouted gets the double-height letters.
func say(text: String, p: Vector3, c: Color, size := 64, life := 0.7) -> void:
	hud.pop(text, cam.unproject_position(p), Palette.near(c), 16 if size >= 88 else 8 if size >= 58 else 0, life + 0.1)

func _pulse(p: Vector2, r: float, c: Color, d := 0.4) -> void: _beams.append({at = p, r = r, c = c, t = 0.0, d = d})

func _event(e: Dictionary) -> void:
	var p: Vector2 = e.pos; var s: int = e.get("slot", -1); var c := col(s) if s >= 0 else Color.WHITE
	match e.type:
		&"swing":
			sound.play(&"swing" if e.s == &"knight" or e.s == &"reaper" else &"bow" if e.s == &"ranger" else &"strum" if e.s == &"bard" else &"zapshot", 0.08, [1.0, 1.122, 1.335][e.n] if e.s == &"bard" else 1.0)
			if e.s == &"knight" or e.s == &"reaper": _arcs.append({at = p, r = (1.95 if e.n == 2 else 1.75) if e.s == &"knight" else 2.5, a = e.a, arc = (3.4 if e.n == 2 else 2.3) if e.s == &"knight" else 3.7, c = c.lightened(0.45), t = 0.0, d = 0.18, z = e.z})
		&"skill":
			match e.s:
				&"knight": sound.play(&"slam"); shake(0.35); _pulse(p, 2.5, c.lightened(0.3)); bits.burst(at(p, 0.1), [Color("d8c9a8"), c], 22, 6.0, 0.18)
				&"mage": sound.play(&"frost"); _pulse(p, 3.2, Color("9ff4ff"), 0.5); bits.burst(at(p, 0.6), [Color("bff8ff"), Color("6fd4ff"), Color.WHITE], 40, 8.0, 0.16, 0.5, 2.0, 4.0)
				&"reaper": sound.play(&"hook"); _pulse(p, 4.9, Color("8effc8"), 0.35); _arcs.append({at = p, r = 4.8, a = e.a, arc = 6.3, c = Color("8effc8"), t = 0.0, d = 0.3, z = 0.0})
				&"bard": sound.play(&"chord"); shake(0.25); say("ROCK ON!", at(p, 2.2), c, 92, 0.9); _pulse(p, 5.0, Color("fbff86"), 0.5); _pulse(p, 2.6, Color("f04f78"), 0.3); bits.burst(at(p, 1.0), [Color("fbff86"), Color("f04f78"), Color("8ff8e2"), c], 40, 6.0, 0.2, 0.8, 5.0, 5.0)
				&"ranger": sound.play(&"volley"); bits.burst(at(p, 0.6), [Color("ffe58a")], 10, 4.0)
		&"hit":
			sound.play(&"thud" if e.heavy else &"hit", 0.1); say(str(e.n), at(p, 1.2 + e.r), Color("ffe04a") if e.heavy else Color.WHITE, 84 if e.heavy else 58, 0.55)
			bits.burst(at(p, 0.6), [Color.WHITE, Color("ffe9a8")], 9 if e.heavy else 4, 5.0, 0.13, 0.3); if e.heavy: shake(0.18)
		&"clank": sound.play(&"clank", 0.1); bits.burst(at(p, 0.7), [Color("fff3b0")], 5, 4.0, 0.08, 0.25); if time > _clank: _clank = time + 0.45; say("clank!", at(p, 1.4), Color("b9c6d8"), 48, 0.5)
		&"shatter": sound.play(&"shatter"); shake(0.4); say("SHATTER!", at(p, 1.6), Color("9ff4ff"), 92, 0.9); _pulse(p, 2.3, Color("9ff4ff")); bits.burst(at(p, 0.6), [Color("dffcff"), Color("7fdcff")], 34, 8.0, 0.2, 0.6)
		&"freeze": bits.burst(at(p, 0.5), [Color("bff8ff")], 6, 2.0)
		&"die": sound.play(&"poof", 0.12); bits.burst(at(p, 0.5), [Color("fff4dc"), Color("d9cfe8"), Color("a99bc4")], 14, 3.6, 0.24, 0.45, 2.2, 3.0)
		&"bossdead": sound.play(&"bossdead"); shake(1.0); for i in 4: _pulse(p, 3.0 + i * 2.0, Color("ffe27a"), 0.6 + i * 0.2)
		&"boom": sound.play(&"boom", 0.06); shake(0.6); _pulse(p, e.r, Color("ffb347"), 0.3); bits.burst(at(p, 0.4), [Color("fff2b0"), Color("ffae35"), Color("ff5b2e"), Color("5a4a55")], 46, 8.0, 0.32, 0.6, 5.0); _rumble_all(0.4, 0.5, 0.18)
		&"ouch": sound.play(&"ouch", 0.08); shake(0.35); bits.burst(at(p, 0.7), [c, Color("ff3b3b")], 14, 5.0, 0.15); pads.rumble(s, 0.5, 0.8, 0.2); say("-%s" % ("½" if e.get("n", 1) == 1 else "1"), at(p, 1.7), Color("ff5a5a"), 64)
		&"down": sound.play(&"down"); shake(0.6); say("P%d DOWN!" % (s + 1), at(p, 1.6), c, 92, 1.3); bits.burst(at(p, 0.6), [c, Color.WHITE], 30, 5.0, 0.2, 0.8)
		&"revive": sound.play(&"revive"); _pulse(p, 2.2, c, 0.6); bits.burst(at(p, 0.4), [c, Color("aefff4"), Color.WHITE], 30, 3.0, 0.16, 0.9, 6.0, 5.0)
		&"dunk": say("SOUL DUNK!", at(p, 2.0), Color("7dfff0"), 100, 1.2); shake(0.4); _pulse(p, 3.0, Color("7dfff0"), 0.6)
		&"heal": sound.play(&"heal", 0.05); say("+", at(p, 1.6), Color("ff8fb0"), 80); bits.burst(at(p, 0.6), [Color("ff7fa6")], 6, 1.5, 0.14, 0.6, 3.0, 2.0)
		&"gem": sound.gem(); bits.burst(at(p, 1.0), [Color("7df3ff")], 2, 1.5, 0.08, 0.25)
		&"key": sound.play(&"key"); say("KEY!", at(p, 1.8), Color("ffd84a"), 96, 1.2); bits.burst(at(p, 1.0), [Color("ffd84a")], 24, 4.0)
		&"pot": sound.play(&"pot", 0.12); bits.burst(at(p, 0.4), [Color("c9794a"), Color("e39a62"), Color("8a4b30")], 14, 4.5, 0.2, 0.5)
		&"lift": sound.play(&"lift", 0.06)
		&"throw": sound.play(&"throwfriend" if e.s == Ent.HERO else &"throw", 0.06); if e.s == Ent.HERO: say("YEET!", at(p, 2.0), c, 84, 0.7)
		&"land": sound.play(&"land"); shake(0.25); _pulse(p, 1.7, c, 0.3); bits.burst(at(p, 0.1), [Color("d8c9a8"), c], 14, 4.5, 0.16)
		&"hop": sound.play(&"dodge")
		&"dodge": sound.play(&"dodge", 0.08); bits.burst(at(p, 0.1), [Color(0.9, 0.86, 0.8)], 6, 2.0, 0.15, 0.3, 1.0)
		&"fall": sound.play(&"fall"); if e.get("a", 0): say("oops", at(p, 0.6), Color.WHITE, 60)
		&"fuse": sound.play(&"fuse")
		&"crack": sound.play(&"pot", 0.15); bits.burst(at(p, 0.5), [Color("b59a74"), Color("8a7355")], 8, 4.0, 0.25)
		&"ignite": sound.play(&"ignite", 0.05); bits.burst(at(p, 0.6), [Color("ffb52e"), Color("ff5a1f")], 8, 2.0)
		&"burn": bits.burst(at(p, 0.7), [Color("ffb52e"), Color("ff5a1f")], 4, 1.0, 0.18, 0.4, 2.5, 0.0)
		&"zap": sound.play(&"zap", 0.1); for i in 8: bits.burst(at((e.from as Vector2).lerp(p, i / 8.0), 0.8), [Color("fff27a"), Color.WHITE], 2, 0.8, 0.12, 0.2, 0.5, 0.0)
		&"splat": sound.play(&"splat", 0.1); bits.burst(at(p, 0.1), [Color("ff4fa0"), Color("ffb3d9")], 10, 3.5, 0.18)
		&"smash", &"slam": sound.play(&"slam", 0.05); shake(0.55); bits.burst(at(p, 0.1), [Color("e8d9b8"), Color("a08f80")], 26, 6.5, 0.24); _pulse(p, e.get("r", 2.6), HOT.lightened(0.3), 0.3)
		&"crash": sound.play(&"slam", 0.1); shake(0.35); bits.burst(at(p, 0.5), [Color("e8d9b8")], 12, 5.0)
		&"leap", &"charge": sound.play(&"leap")
		&"roar", &"mouth": sound.play(&"roar"); shake(0.4); say("FEED ME!" if e.type == &"mouth" else "!!", at(p, 3.4), Color("ffd84a"), 110, 1.6)
		&"fed": sound.play(&"gulp"); shake(0.7); say("GULP!" if e.friend else "INDIGESTION!", at(p, 3.2), Color("fff07a"), 110, 1.4)
		&"spores", &"spit", &"shoot", &"breath": sound.play({&"spores": &"spores", &"spit": &"spit", &"shoot": &"bow", &"breath": &"breath"}[e.type], 0.08)
		&"windup": if e.s in [&"boar", &"slimeking", &"morel", &"titan", &"yeti", &"tick", &"tock", &"hermit", &"countess"]: sound.play(&"growl", 0.1)
		&"latch": sound.play(&"latch"); _pulse(p, 1.4, Color("8effc8"), 0.35)
		&"unlatch": sound.play(&"unlatch")
		&"solved": sound.play(&"solved"); _pulse(p, 4.0, Color("ffe27a"), 0.7); bits.burst(at(p, 0.5), [Color("ffe27a"), Color.WHITE], 30, 4.0, 0.16, 0.9, 6.0)
		&"clear": sound.play(&"clear")
		&"unlock": sound.play(&"unlock"); bits.burst(at(p, 0.8), [Color("ffd84a")], 24, 4.0); shake(0.2)
		&"chest": sound.play(&"chest"); bits.burst(at(p, 0.8), [Color("ffe27a"), Color.WHITE], 26, 4.0, 0.14, 0.7, 6.0)
		&"relic": sound.play(&"relic"); say(GameData.RELICS[e.s].name + "!", at(p, 2.0), GameData.RELICS[e.s].color, 84, 1.6); _pulse(p, 2.0, GameData.RELICS[e.s].color, 0.5); bits.burst(at(p, 1.0), [GameData.RELICS[e.s].color, Color.WHITE], 26, 3.5)
		&"outfit", &"join": sound.play(&"join"); _pulse(p, 1.6, c, 0.4); bits.burst(at(p, 0.6), [c, Color.WHITE], 24, 3.5, 0.18, 0.6, 5.0)
		&"pour": sound.gem(); var k: Vector2 = e.to; for i in 3: bits.burst(at(p.lerp(k, i / 3.0), 1.0), [Color("7df3ff")], 1, 0.6, 0.13, 0.3)
		&"built": sound.play(&"built"); shake(0.5); say("%s IS OPEN!" % GameData.BUILDINGS[e.s].name.to_upper() if e.n == 1 else "%s LEVEL %d!" % [GameData.BUILDINGS[e.s].name.to_upper(), e.n], at(p, 3.0), Color("ffe27a"), 110, 2.2); bits.burst(at(p, 1.0), [Color("ffe27a"), Color("8ef0a0"), Color("ff8fb0"), Color("8fd4ff")], 80, 6.0, 0.2, 1.2, 9.0)
		&"iced": sound.play(&"frost"); say("BRRR!", at(p, 1.9), Color("8fd3ff"), 84, 0.9); bits.burst(at(p, 0.6), [Color("bff8ff"), Color.WHITE], 16, 3.5)
		&"thaw": sound.play(&"shatter"); _pulse(p, 1.9, Color("9ff4ff"), 0.3); bits.burst(at(p, 0.6), [Color("dffcff"), Color("7fdcff")], 24, 6.0, 0.2, 0.5)
		&"quilt": sound.play(&"revive"); say("PHEW!", at(p, 2.0), Color("8fb4ff"), 96, 1.3); _pulse(p, 2.0, Color("8fb4ff"), 0.5)
		&"boing": sound.play(&"boing", 0.08); say("BOING!", at(p, 1.6), Color("9be36a"), 84, 0.6)
		&"curl": sound.play(&"thud", 0.1); _pulse(p, 1.2, Color("9ff4ff"), 0.25)
		&"bonk": sound.play(&"bonk", 0.12); bits.burst(at(p, 0.5), [Color.WHITE], 5, 3.0, 0.12, 0.3)
		&"steam": sound.play(&"steam", 0.08)
		&"roost": sound.play(&"cluck", 0.1); sound.play(&"latch"); _pulse(p, 1.2, Color("ffe27a"), 0.4); say("HOME!", at(p, 1.3), Color("ffe27a"), 84, 0.9)
		&"stopped": sound.play(&"stopped"); shake(0.6); say("STOPPED!", at(p, 3.2), Color("8ff8e2"), 120, 1.6); _pulse(p, 3.0, Color("8ff8e2"), 0.6); bits.burst(at(p, 1.4), [Color("f9c22b"), Color("cd683d")], 30, 6.0, 0.18, 0.7, 5.0)
		&"winding": sound.play(&"winding")
		&"foiled": sound.play(&"shatter"); say("FOILED!", at(p, 3.2), Color("a8f59a"), 110, 1.2); shake(0.4)
		&"rewound": sound.play(&"roar"); say("TICK TOCK!", at(p, 3.2), Color("ff6a6a"), 110, 1.4); _pulse(p, 2.6, Color("ffe27a"), 0.5)
		&"boo": sound.play(&"boo"); say("BOO!", at(p, 1.6), c, 90, 0.7); _pulse(p, 1.9, c, 0.4)
		&"haunt": sound.play(&"boo", 0.2)
		&"strike": sound.play(&"built"); shake(0.6); say("STRIKE!", at(p, 2.2), c, 150, 1.3); _pulse(p, 3.4, c, 0.5); bits.burst(at(p, 0.8), [c, Color("ffe27a"), Color.WHITE], 50, 7.0, 0.2, 0.9, 6.0); _rumble_all(0.5, 0.6, 0.25)
		&"belch": sound.play(&"gulp"); shake(0.5); say("BUUURP!", at(p, 3.0), Color("c6f58a"), 120, 1.2); bits.burst(at(p, 1.6), [Color("c6f58a"), Color("8fd46a")], 30, 5.0, 0.26, 0.7, 1.0, 2.0)
		&"rattle": _rattle[e.id] = 0.45; say("eek!", at(p, 1.9), c, 60, 0.6)
		&"cluck": sound.play(&"cluck", 0.2)
		&"deny": sound.play(&"deny")
		&"bell": sound.play(&"bell")
		&"tide": sound.play(&"tide"); shake(0.3)
		&"swept": sound.play(&"splash", 0.1); bits.burst(at(p, 0.3), [Color.WHITE, Color("8fd3ff")], 16, 4.0, 0.2, 0.5); say("whoosh!", at(p, 1.8), Color("8fd3ff"), 60, 0.6)
		&"brace": bits.burst(at(p, 0.4), [Color.WHITE, Color("30e1b9")], 10, 3.0, 0.18, 0.4)
		&"splash": sound.play(&"splash"); bits.burst(at(p, 0.1), [Color.WHITE, Color("4d9be6")], 18, 3.5, 0.2, 0.6, 4.0); say("missed!", at(p, 1.0), Color.WHITE, 60)
		&"dock": sound.play(&"latch"); sound.play(&"splash"); say("DOCKED!", at(p, 1.6), Color("8effc8"), 92, 1.0); _pulse(p, 1.6, Color("8effc8"), 0.4)
		&"warp": sound.play(&"warp", 0.08); for q: Vector2 in [p, e.to]: _pulse(q, 1.2, Color("f04f78") if e.s == &"a" else Color("30e1b9"), 0.3); bits.burst(at(q, 0.4), [Color("c7d8ff"), Color.WHITE], 8, 2.0, 0.14, 0.4)
		&"note": sound.play(&"strum", 0.0, 1.5)
		&"untuned": sound.play(&"clank", 0.1, 0.8); say("tuning up...", at(p, 2.1), Color("eaaded"), 48, 0.6)
		&"pep": bits.burst(at(p, 1.2), [Color("fbff86"), Color("f04f78")], 10, 2.0, 0.16, 0.6, 4.0, 5.0)
		&"pinch": sound.play(&"pinch"); say("GOTCHA!", at(p, 2.2), Color("ff6a3c"), 92, 0.9)
		&"unpinch": sound.play(&"dodge"); _pulse(p, 1.2, c, 0.3)
		&"echo": _pulse(p, 1.5, Color("c7d8ff"), 0.25)
		&"thump": sound.play(&"land"); _pulse(p, 1.6, Color("8fa4c4"), 0.3); bits.burst(at(p, 0.1), [Color("d8c9a8")], 10, 3.5, 0.16)
		&"trouble": sound.play(&"latch"); say("TROUBLE %d" % e.n if e.n else "NO TROUBLE", at(p, 2.6), Color("ffb06a") if e.n else Color("a8f59a"), 92, 1.2)
		&"champ": sound.play(&"relic"); say("CHAMPION!", at(p, 2.0), Color("f9c22b"), 92, 1.2); _pulse(p, 2.0, Color("f9c22b"), 0.5)
		&"shy": say("eep!", at(p, 1.5), Color.WHITE, 48, 0.5)
		&"deflate": sound.play(&"gulp", 0.1); bits.burst(at(p, 0.7), [Color.WHITE], 8, 4.0, 0.14, 0.4)
		&"flare": sound.play(&"ignite", 0.1)
		&"frost": sound.play(&"frost"); _pulse(p, e.r, Color("9ff4ff"), 0.4)
		&"bubbles": sound.play(&"spores", 0.15)
		&"shards": sound.play(&"glass", 0.1)
		&"shell": sound.play(&"bonk"); sound.play(&"unlatch"); say("THROW SOMETHING!", at(p, 3.6), Color("fbff86"), 92, 2.0)
		&"cracked": sound.play(&"shatter"); shake(0.7); say("CRACKED!", at(p, 3.4), Color("fbff86"), 120, 1.3); _pulse(p, 3.0, Color("fbff86"), 0.5); bits.burst(at(p, 1.4), [Color("cd683d"), Color("fbb954"), Color.WHITE], 50, 7.0, 0.24, 0.8, 6.0)
		&"split": sound.play(&"warp"); sound.play(&"boo"); _pulse(p, 3.0, Color("eaaded"), 0.5); say("WHICH WITCH?", at(p, 3.6), Color("eaaded"), 110, 1.4)
		&"poof", &"spawn": bits.burst(at(p, 0.4), [Color("c77dff"), Color("efe0ff")], 10, 2.4, 0.18, 0.4)
		&"wind": say("SECOND WIND", at(p, 2.0), Color("7dfff0"), 90, 1.4)
		&"boss": sound.play(&"roar")
		&"wave": sound.play(&"growl")
		&"over": sound.play(&"over")
		&"enter": if e.dir: var d: Vector2 = World.DIR[e.dir]; _slide = Vector3(-d.x, 0, -d.y) * 2.5; sound.play(&"door")

func _rumble_all(a: float, b: float, t: float) -> void: for h in w.heroes: pads.rumble(h.slot, a, b, t)
