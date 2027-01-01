class_name RoomView extends Node3D
## Builds the look of a room from its tile grid, and rebuilds when the grid changes.
const THEMES := [
	{floor = [Color("a3ad86"), Color("97a27d"), Color("adb58f")], wall = Color("76856a"), cap = Color("79b352"), pit = Color("1b3440"), glow = 0.12, decor = ["fern", "mushroom", "bones", "bush"], wilds = [["pine", 0.95], ["pine", 0.8], ["tree", 0.8], ["bush", 1.0]], light = Color("fff0cf"), lamp = Color("ffb45e"), bg = Color("16211f")},
	{floor = [Color("a78fc0"), Color("9b83b4"), Color("b19aca")], wall = Color("7a5f9a"), cap = Color("a8588f"), pit = Color("2a1440"), glow = 0.1, decor = ["mushroom", "glowcap", "glowcap", "crystal"], wilds = [["mushroom", 2.6], ["glowcap", 2.2], ["glowcap", 1.4], ["mushroom", 1.6]], light = Color("ffe4f4"), lamp = Color("ff9de0"), bg = Color("1d1229")},
	{floor = [], wall = Color("4d65b4"), cap = Color("c7dcd0"), pit = Color("323353"), glow = 0.1, decor = ["icespike", "snowdrift", "snowdrift", "fishbarrel", "ham"], wilds = [["snowpine", 1.0], ["snowpine", 0.85], ["icespike", 2.4], ["ham", 1.1], ["snowpine", 1.1]], light = Color("f2f6ff"), lamp = Color("9fdcff"), bg = Color("1b2036")},
	{floor = [Color("b08a78"), Color("a37e6e"), Color("bb9582")], wall = Color("7a5250"), cap = Color("a3523a"), pit = Color("ff6a1f"), glow = 1.1, decor = ["stalagmite", "bones", "crystal"], wilds = [["stalagmite", 2.4], ["stalagmite", 1.7], ["bones", 1.5], ["crystal", 1.5]], light = Color("ffe0c2"), lamp = Color("ff7a3a"), bg = Color("22100f")},
	{floor = [], wall = Color("9e4539"), cap = Color("966c6c"), pit = Color("45293f"), glow = 0.1, decor = ["gearstack", "cog", "cog", "gearstack"], wilds = [["pipes", 1.1], ["boiler", 1.1], ["clock", 0.9], ["pipes", 1.0], ["gearstack", 1.5]], light = Color("fff0d8"), lamp = Color("ffb04a"), bg = Color("1c1a1c")},
	{floor = [], wall = Color("0b8a8f"), cap = Color("0eaf9b"), pit = Color("4d9be6"), glow = 0.1, decor = ["shell", "starfish", "driftwood", "coraltube", "coralfan"], wilds = [["palm", 1.0], ["coralfan", 1.1], ["coraltube", 1.2], ["palm", 0.85], ["shipwreck", 1.0], ["coralfan", 0.9]], light = Color("fff6e6"), lamp = Color("8ff8e2"), bg = Color("10283a")},
	{floor = [], wall = Color("831c5d"), cap = Color("45293f"), pit = Color("323353"), glow = 0.1, decor = ["candles", "bookpile", "candles", "rugcorner", "gravestone"], wilds = [["deadtree", 0.9], ["bookcase", 0.85], ["gravestone", 1.1], ["ironfence", 0.9], ["deadtree", 0.75]], light = Color("e9e2ff"), lamp = Color("ffb04a"), bg = Color("1a1426")},
	{floor = [Color("7cb35e"), Color("73aa58"), Color("85bb64")], wall = Color("4f8a45"), cap = Color("68a851"), pit = Color("3fa8d8"), glow = 0.25, decor = [], light = Color("fff6dd"), lamp = Color("ffd88a"), bg = Color("2c5a3c")},
]
var room: Room
var w: World
var theme := {}
var _hash := 0
var _tiles: Node3D
var _spikes: MultiMeshInstance3D
var _bridge: Node3D
var _gates := {}
var _houses := {}
var _mats: Array[ShaderMaterial] = []
var _doorway := {}

static func box_multi(list: Array, size: Vector3, glow := 0.0) -> MultiMeshInstance3D:
	var m := MultiMeshInstance3D.new(); var mm := MultiMesh.new(); var b := BoxMesh.new()
	b.size = size; b.material = Toon.material(Color.WHITE, glow)
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = b; mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(list[i].get("s", Vector3.ONE)), list[i].at)); mm.set_instance_color(i, (list[i].c as Color).srgb_to_linear())
	m.multimesh = mm
	return m

func build(world: World) -> void:
	w = world; room = w.room
	theme = THEMES[Painter.TOWN if room.type == &"town" else w.floor_n]
	for d in room.doors: for t: Vector2i in World.DOOR_TILES[d.dir]: _doorway[t] = true
	_paint(); _grid()
	var rng := RandomNumberGenerator.new(); rng.seed = room.id * 77 + w.floor_n * 13 + 5
	if room.type == &"town": _town(rng)
	else:
		for i in 11:
			# Dressing sits on the wall tops where it can never be mistaken for something to dodge.
			var north := rng.randf() < 0.7
			var at := Vector2(rng.randi_range(1, 20) + 0.5, 0.5) if north else Vector2(0.5 if rng.randf() < 0.5 else 21.5, rng.randi_range(1, 10) + 0.5)
			if World.DOOR_AT.values().any(func(d: Vector2) -> bool: return d.distance_to(at) < 2.4): continue
			var d := PropModel.create(theme.decor[rng.randi() % theme.decor.size()])
			d.position = Vector3(at.x, Painter.FACE * GameView.PX_UP, at.y * GameView.K); d.rotation.y = rng.randf_range(-0.6, 0.6); add_child(d)
	for d in room.doors: _gate(d)
	if room.type != &"town": _wilds(rng)

## Wall heights in screen pixels; the near wall stays low so it never hides anybody.
func _px(i: int, j: int) -> int:
	if room.type == &"town": return 0
	return 4 if j >= World.H - 1 and i > 0 and i < World.W - 1 else Painter.FACE

func _solid(i: int, j: int) -> int:
	if i < 0 or j < 0 or i >= World.W or j >= World.H: return _px(i, j)
	var t := room.grid[j * World.W + i]
	if t == World.CRACK: return Painter.FACE
	return _px(i, j) if t == World.WALL and not _doorway.has(Vector2i(i, j)) else 0

static func paint_material(img: Image) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = preload("res://pixel/ground.gdshader")
	m.set_shader_parameter("paint", ImageTexture.create_from_image(img))
	return m

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, d: Vector3, n: Vector3, u: Rect2) -> void:
	st.set_normal(n)
	for v: Array in [[a, u.position], [b, u.position + Vector2(u.size.x, 0)], [b + d - a, u.end], [a, u.position], [b + d - a, u.end], [d, u.position + Vector2(0, u.size.y)]]: st.set_uv(v[1]); st.add_vertex(v[0])

func _paint() -> void:
	var p := Painter.begin(room, Painter.TOWN if room.type == &"town" else w.floor_n, w.floor_n); p.finish()
	_mats = [paint_material(p.ground)]
	if not p.town: _mats.append(paint_material(p.top)); _mats.append(paint_material(p.face))
	if p.look.has("liquid"):
		for k in 3: (_mats[0] as ShaderMaterial).set_shader_parameter(["liquid_a", "liquid_b", "liquid_c"][k], Color(p.look.pit[k]))

func _grid() -> void:
	_hash = hash(room.grid)
	if _tiles: _tiles.queue_free()
	_tiles = Node3D.new(); add_child(_tiles)
	const MX := Painter.MX; const MY := Painter.MY; const K := GameView.K
	var size := Vector2(Painter.COLS, Painter.ROWS)
	var st: Array[SurfaceTool] = []
	for k in 4: st.append(SurfaceTool.new()); st[k].begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st[0], Vector3(-MX, 0, -MY * K), Vector3(World.W + MX, 0, -MY * K), Vector3(-MX, 0, (World.H + MY) * K), Vector3.UP, Rect2(0, 0, 1, 1))
	var planks: Array[Vector2] = []; var spikes: Array[Vector3] = []
	for j in range(-MY, World.H + MY):
		for i in range(-MX, World.W + MX):
			var h := _solid(i, j)
			if h:
				var y := h * GameView.PX_UP
				_quad(st[1 if j < World.H - 1 else 3], Vector3(i, y, j * K), Vector3(i + 1, y, j * K), Vector3(i, y, (j + 1) * K), Vector3.UP, Rect2(Vector2(i + MX, j + MY) / size, Vector2.ONE / size))
				var below := _solid(i, j + 1) if j < World.H + MY - 1 else h
				if below < h:
					var y2 := below * GameView.PX_UP
					_quad(st[2], Vector3(i, y, (j + 1) * K), Vector3(i + 1, y, (j + 1) * K), Vector3(i, y2, (j + 1) * K), Vector3(0, 0, 1), Rect2((i + MX) / size.x, (j + MY) / size.y, 1.0 / size.x, (h - below) / float(Painter.FACE) / size.y))
			elif i >= 0 and j >= 0 and i < World.W and j < World.H:
				var t := room.grid[j * World.W + i]
				if t == World.BRIDGE: planks.append(Vector2(i, j))
				elif t == World.SPIKE: for q in 4: spikes.append(Vector3(i + 0.27 + 0.46 * (q % 2), 0, (j + 0.27 + 0.46 * (q / 2)) * K))
	for k in 4 if _mats.size() > 1 else 1:
		var m := MeshInstance3D.new(); m.mesh = st[k].commit(); m.material_override = _mats[1 if k == 3 else k]; _tiles.add_child(m)
		if k == 0 or k == 3: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not planks.is_empty():
		var b := SurfaceTool.new(); b.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in planks: _quad(b, Vector3(q.x, 0.02, q.y * K), Vector3(q.x + 1, 0.02, q.y * K), Vector3(q.x, 0.02, (q.y + 1) * K), Vector3.UP, Rect2(0, 0, 1, 1))
		_bridge = MeshInstance3D.new(); _bridge.mesh = b.commit(); _bridge.material_override = paint_material(Painter.plank()); _tiles.add_child(_bridge)
	if not spikes.is_empty():
		_spikes = MultiMeshInstance3D.new(); var mm := MultiMesh.new(); var cone := CylinderMesh.new()
		cone.top_radius = 0.0; cone.bottom_radius = 0.13; cone.height = 0.6; cone.radial_segments = 6; cone.material = Toon.material(Color("c7dcd0"), 0.0)
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = cone; mm.instance_count = spikes.size()
		for i in spikes.size(): mm.set_instance_transform(i, Transform3D(Basis(), spikes[i]))
		_spikes.multimesh = mm; _tiles.add_child(_spikes)

func _gate(d: Dictionary) -> void:
	var at: Vector2 = World.DOOR_AT[d.dir]; var side: bool = World.DIR[d.dir].x != 0.0
	var boss: bool = d.locked or w.rooms[d.to].type == &"boss"
	var g := PropModel.create("gate" + ("_boss" if boss else "") + ("_side" if side else "")); add_child(g)
	var frame := PropModel.create("doorframe_side" if side else "doorframe"); add_child(frame)
	g.position = Vector3(at.x, 0, at.y * GameView.K); frame.position = g.position
	if d.dir == &"s": g.scale.y = 0.7; frame.scale.y = 0.55  # The near doorway stays low, like the near wall.
	_gates[d.dir] = g

func _put(kind: String, x: float, y: float, z: float, size := 1.0, turn := 0.0) -> void:
	var d := PropModel.create(kind); d.position = Vector3(x, y, z * GameView.K); d.scale = Vector3.ONE * size; d.rotation.y = turn; add_child(d)

## What grows beyond the walls: big things at the sides, low things along the bottom, nothing that could hide a hero.
func _wilds(rng: RandomNumberGenerator) -> void:
	var top := Painter.FACE * GameView.PX_UP
	for side in 2:
		var z := rng.randf_range(0.6, 1.6)
		while z < 13.4:
			var near_door := absf(z - 6.5) < 2.6 and _gates.has(&"e" if side else &"w")
			var pick: Array = theme.wilds[rng.randi() % theme.wilds.size()]
			var x := rng.randf_range(1.35, 2.1) if not near_door else 2.6
			_put(pick[0], 22.0 + x if side else -x, top, z, pick[1] * rng.randf_range(0.85, 1.1), rng.randf_range(-0.5, 0.5))
			z += rng.randf_range(1.5, 2.6)
	for k in 7:
		var x := rng.randf_range(1.5, 20.5)
		if absf(x - 11.0) > 5.8: _put(theme.decor[rng.randi() % theme.decor.size()], x, 4 * GameView.PX_UP, rng.randf_range(13.5, 14.1), 1.0, rng.randf_range(-0.6, 0.6))
	if room.type == &"boss": for x: float in [4.0, 7.5, 14.5, 18.0]: _put("banner", x, 0.0, 1.06)
	else: for x: float in [8.0, 14.0]: _put("lantern", x, 0.45, 1.12)

func _town(rng: RandomNumberGenerator) -> void:
	for id: StringName in GameData.PLOT_AT: _house(id)
	for i in 26:
		var edge := i % 4
		var at := Vector2(rng.randf_range(0, 22), rng.randf_range(-0.4, 0.5)) if edge < 2 else Vector2(rng.randf_range(-0.6, 0.4) if edge == 2 else rng.randf_range(21.6, 22.6), rng.randf_range(0, 12))
		if absf(at.x - 11) < 2.0: continue
		var t := PropModel.create(["tree", "tree", "pine", "pine", "blossom", "bush"][rng.randi() % 6]); t.position = Vector3(at.x, 0.3, at.y * GameView.K); t.rotation.y = rng.randf() * TAU; t.scale = Vector3.ONE * rng.randf_range(0.85, 1.2); add_child(t)
	for p: Array in [["lamp", 9.0, 3.6], ["lamp", 13.0, 3.6], ["lamp", 7.0, 9.8], ["lamp", 16.4, 9.9], ["flower", 5.2, 5.3], ["flower", 16.9, 6.3], ["flower", 9.2, 9.4], ["flower", 1.6, 9.2], ["flower", 20.3, 10.4], ["flower", 17.2, 5.4]]:
		_put(p[0], p[1], 0, p[2])
	for id: StringName in GameData.PLOT_AT: if w.level(id) > 0: _put("barrel" if rng.randf() < 0.5 else "crate", GameData.PLOT_AT[id].x - 1.9, 0, GameData.PLOT_AT[id].y + 0.25, 0.9)

func _house(id: StringName) -> void:
	var lv := w.level(id)
	if _houses.has(id):
		if _houses[id].lv == lv: return
		for n: Node in _houses[id].nodes: n.queue_free()
	var at: Vector2 = GameData.PLOT_AT[id]
	var b := PropModel.create("%s%d" % [id, lv]); b.position = Vector3(at.x, 0, at.y * GameView.K); add_child(b)
	var nodes: Array[Node] = [b]
	if lv > 0:
		var npc := CharacterModel.create(GameData.BUILDINGS[id].npc); npc.position = Vector3(at.x + 1.75, 0, (at.y + 0.9) * GameView.K); add_child(npc); nodes.append(npc)
	_houses[id] = {lv = lv, nodes = nodes}

func refresh(dt: float) -> void:
	if hash(room.grid) != _hash: _grid()
	if _spikes: _spikes.position.y = lerpf(_spikes.position.y, 0.3 if w.spikes_up() else -0.12 if w.spikes_warn() else -0.4, minf(1.0, dt * 22.0))
	if _bridge: _bridge.position.y = lerpf(_bridge.position.y, 0.0 if not w.pit(World.BRIDGE) else -0.9, minf(1.0, dt * 6.0))
	for d in room.doors:
		var g: Node3D = _gates[d.dir]
		g.position.y = lerpf(g.position.y, -1.25 if room.open and not d.locked else 0.0, minf(1.0, dt * 9.0))
		g.visible = g.position.y > -1.2
	for id: StringName in _houses:
		_house(id)
		if _houses[id].nodes.size() > 1: _houses[id].nodes[1].pose("idle", 0.0, 0.0, 0, false, dt)
