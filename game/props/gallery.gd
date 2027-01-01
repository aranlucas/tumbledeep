extends Node3D
const Prop = preload("res://props/prop_model.gd")
const GROUPS = {
	"grotto":
	[
		"coralfan",
		"coraltube",
		"palm",
		"shipwreck",
		"coralfan:large",
		"coraltube:large",
		"palm:large",
		"shipwreck:large",
		"shell",
		"starfish",
		"driftwood",
		"bubble"
	],
	"manor":
	[
		"deadtree",
		"gravestone",
		"ironfence",
		"bookcase",
		"deadtree:large",
		"gravestone:large",
		"ironfence:large",
		"bookcase:large",
		"candles",
		"rugcorner",
		"bookpile",
		"shard"
	],
	"crossroads":
	[
		"mirror_a",
		"mirror_b",
		"noticeboard",
		"signpost",
		"note",
		"relic_anchor",
		"relic_lantern",
		"relic_cookie",
		"relic_mirror",
		"relic_whistle",
		"relic_snowglobe",
		"tavern3"
	],
	"larder":
	[
		"snowpine",
		"icespike",
		"snowdrift",
		"ham",
		"fishbarrel",
		"snowpine:large",
		"icespike:large",
		"snowdrift:large",
		"ham:large",
		"fishbarrel:large"
	],
	"clockwork":
	[
		"gearstack",
		"pipes",
		"boiler",
		"cog",
		"clock",
		"gearstack:large",
		"pipes:large",
		"boiler:large",
		"cog:large",
		"clock:large"
	],
	"finds":
	[
		"relic_popcorn",
		"relic_spring",
		"relic_ember",
		"relic_drum",
		"relic_quilt",
		"relic_ladle",
		"snowball",
		"gear"
	],
	"dungeon":
	[
		"pot",
		"pot:haunted",
		"bomb",
		"bomb:lit",
		"plant:ready",
		"plant:empty",
		"chest:closed",
		"chest:open",
		"chest:gold",
		"altar",
		"altar:calling",
		"brazier",
		"plate:off",
		"plate:on",
		"gong:off",
		"gong:on",
		"pedestal:full",
		"pedestal:empty",
		"dummy:hit",
		"chicken",
		"chicken:move",
		"chicken:held",
		"stairs",
		"fountain"
	],
	"treasures":
	[
		"relic_feather",
		"relic_bowling",
		"relic_arms",
		"relic_fang",
		"relic_crown",
		"relic_soup",
		"relic_echo",
		"relic_storm",
		"relic_thorns",
		"relic_magnet",
		"relic_bff",
		"relic_lungs",
		"gem",
		"heart",
		"key",
		"arrow",
		"bolt",
		"bone",
		"spore",
		"wave",
		"mushroom",
		"fern",
		"stalagmite",
		"bones",
		"crystal"
	],
	"village": ["smithy", "clinic", "dojo", "tailor", "garden", "tavern"],
	"doors": ["gate", "gate_boss", "gate_side", "gate_boss_side", "doorframe", "doorframe_side"],
	"nature":
	[
		"tree",
		"pine",
		"blossom",
		"glowcap",
		"barrel",
		"crate",
		"banner",
		"lantern",
		"plant:ready",
		"bush",
		"fountain",
		"fence",
		"lamp",
		"flower",
		"mushroom",
		"fern",
		"stalagmite",
		"bones",
		"crystal",
		"chicken"
	]
}
var actors: Array = []
var clock := 0.
var cam := Camera3D.new()
var page := 0
var capture := false


func _ready():
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = .1
	cam.far = 80.
	cam.rotation.x = deg_to_rad(-55)
	cam.position = cam.basis.z * 30
	add_child(cam)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -28, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.
	sun.shadow_blur = 0.
	add_child(sun)
	var ink := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.flip_faces = true
	var outline := ShaderMaterial.new()
	outline.shader = preload("res://pixel/outline.gdshader")
	outline.render_priority = -100
	quad.material = outline
	ink.mesh = quad
	ink.custom_aabb = AABB(Vector3(-100, -100, -100), Vector3(300, 300, 300))
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ink)
	var post := CanvasLayer.new()
	add_child(post)
	var screen := ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pm := ShaderMaterial.new()
	pm.shader = preload("res://pixel/quantise.gdshader")
	pm.set_shader_parameter("table", Palette.table())
	screen.material = pm
	post.add_child(screen)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(80, 80)
	floor_mesh.material_override = Toon.material(Color("547e64"))
	floor_mesh.set_instance_shader_parameter("oid", 1.)
	floor_mesh.position.y = -.023
	add_child(floor_mesh)
	capture = "--capture" in OS.get_cmdline_user_args()
	if capture:
		shots()
	else:
		show_group(GROUPS.keys()[0])


func show_group(group):
	for pair in actors:
		pair[0].free()
	actors.clear()
	var entries = GROUPS[group]
	var cols = {
		"dungeon": 6,
		"village": 6,
		"grotto": 4,
		"manor": 4,
		"crossroads": 4,
		"treasures": 5,
		"nature": 5,
		"doors": 3,
		"clockwork": 5,
		"larder": 5,
		"finds": 4
	}[group]
	cam.size = 15.
	if group == "village":
		entries = []
		for level in 4:
			for id in GROUPS.village:
				entries.append(id + str(level))
	var rows = entries.size() / cols
	for i in entries.size():
		var kind = entries[i].get_slice(":", 0)
		var state = entries[i].get_slice(":", 1)
		var prop = Prop.create(kind, Color.GOLD if state == "gold" else Color.WHITE)
		add_child(prop)
		if kind.begins_with("gate"):
			prop.add_child(
				Prop.create("doorframe_side" if kind.ends_with("_side") else "doorframe")
			)
		var x = (i % cols + .5) / cols
		var y = (floorf(i / float(cols)) + .5) / rows
		if state == "large":
			prop.scale = Vector3.ONE * 2
		var baseline = 14 if group == "village" and i >= 6 else 10
		if group in ["clockwork", "larder", "manor", "grotto"]:
			baseline = round(prop.height * prop.scale.y * 6.88)
		if capture:
			print(kind, " height ", prop.height)
		prop.position = Vector3(
			round((x - .5) * 640) / 24.,
			0,
			(round((y - .5) * 360) + baseline) / (24 * sin(deg_to_rad(55)))
		)
		actors.append([prop, state])


func _process(dt):
	if capture:
		return
	clock += dt
	if int(clock / 5) % GROUPS.size() != page:
		page = int(clock / 5) % GROUPS.size()
		show_group(GROUPS.keys()[page])
	for pair in actors:
		pair[0].pose(pair[1], fmod(clock * .5, 1.), dt)


func shots():
	var dir = ProjectSettings.globalize_path("res://../.playtest/godot-props/")
	DirAccess.make_dir_recursive_absolute(dir)
	for group in GROUPS:
		show_group(group)
		for pair in actors:
			pair[0].pose(
				pair[1], .93 if pair[1] == "open" else .14 if pair[1] == "empty" else .67, .149
			)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
		img.save_png(dir + group + ".png")
	get_tree().quit()
