extends Node3D
const GROUPS = {
	"heroes": ["knight", "ranger", "mage", "reaper"],
	"foes": ["slime", "skeleton", "archer", "bat", "spitter", "boar", "bombug"],
	"village": ["builder", "smith", "healer", "monk", "tailor", "ghost", "skull"],
	"bosses": ["slimeking", "morel", "titan"],
	"new_foes": ["penguin", "snowling", "cogling", "kettle"],
	"new_bosses": ["yeti", "tick", "tock"],
	"crossroads_heroes": ["bard", "bard", "bard", "bard"],
	"crossroads_foes": ["barkeep", "crab", "puffer", "boo", "candle"],
	"crossroads_bosses": ["hermit", "countess"]
}
const POSES = ["idle", "move", "windup", "attack", "windup2", "attack2", "skill", "stun"]
var actors = []
var cam = Camera3D.new()
var page := 0
var pages = []
var elapsed := 0.
var capture := false
var stress := false
var frames := 0
var started := 0


func _ready():
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 15.0
	cam.rotation_degrees.x = -55
	cam.position = cam.basis.z * 30
	add_child(cam)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -28, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.
	sun.shadow_blur = 0.
	add_child(sun)
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("7f708a")
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	add_child(env)
	var ink = MeshInstance3D.new()
	var quad = QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.flip_faces = true
	var om = ShaderMaterial.new()
	om.shader = preload("res://pixel/outline.gdshader")
	om.render_priority = -100
	quad.material = om
	ink.mesh = quad
	ink.custom_aabb = AABB(Vector3(-100, -100, -100), Vector3(300, 300, 300))
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ink)
	var post = CanvasLayer.new()
	add_child(post)
	var screen = ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pm = ShaderMaterial.new()
	pm.shader = preload("res://pixel/quantise.gdshader")
	pm.set_shader_parameter("table", Palette.table())
	screen.material = pm
	post.add_child(screen)
	capture = "--capture" in OS.get_cmdline_user_args()
	stress = "--stress" in OS.get_cmdline_user_args()
	for group in GROUPS:
		if "--crossroads" in OS.get_cmdline_user_args() and not group.begins_with("crossroads_"):
			continue
		if "--new" in OS.get_cmdline_user_args() and not group.begins_with("new_"):
			continue
		for offset in [0, 4, 8, 12] if group.ends_with("bosses") else [0, 1]:
			pages.append([group, false, offset])
		for offset in [0, 4] if group.ends_with("bosses") else [0]:
			pages.append([group, true, offset])
	if stress:
		var roster = GROUPS.heroes + GROUPS.foes + GROUPS.foes
		for i in roster.size():
			var actor = CharacterModel.create(roster[i], GameData.PLAYER_COLORS[i % 4])
			add_child(actor)
			actor.position = Vector3((i % 6 - 2.5) * 3.0, 0, (int(i / 6) - 1) * 4.5)
			actors.append([actor, "move", 0, i % 3])
	elif capture:
		shots()
	else:
		populate.callv(pages[0])


func populate(group, poses, offset):
	for a in actors:
		a[0].queue_free()
	actors.clear()
	var rows = GROUPS[group]
	var cols = 4 if group.ends_with("bosses") else 8
	for i in rows.size():
		for j in cols:
			var actor = CharacterModel.create(
				rows[i], GameData.PLAYER_COLORS[i] if group.ends_with("heroes") else Color.WHITE
			)
			add_child(actor)
			var idx = j + offset
			actor.rotation.y = (
				0.0
				if poses
				else (
					j * PI / 4 + offset * PI / 8
					if not group.ends_with("bosses")
					else (idx % 8) * PI / 4 + (PI / 8 if idx >= 8 else 0.)
				)
			)
			var py = (
				(i + .5) * 360 / rows.size()
				+ actor.height * 7
				- (8 if rows[i] in ["titan", "tock", "candle"] else 0)
			)
			actor.position = Vector3(((j + .5) * 640 / cols - 320) / 24, 0, (roundf(py) - 180) / 19.65965)
			var state = POSES[idx] if poses else "idle"
			var t = .89 if state.begins_with("wind") else .28
			if group == "new_foes" and poses:
				state = ["idle", "move", "windup", "attack", "attack", "attack", "held", "stun"][j]
				t = [.0, .25, .91, .12, .49, .88, .0, .0][j]
			if group.ends_with("heroes") and poses:
				state = ["move", "attack", "attack", "attack", "skill", "held", "idle", "stun"][j]
				t = [.2, .17, .36, .53, .33, .28, .3, .3][j]
			var carry = group.ends_with("heroes") and poses and idx == 6
			actors.append([actor, state, t, idx, carry])
			actor.pose(state, t, 1, clampi(idx - 1, 0, 2), carry, 1. / 15)


func _process(dt):
	if capture:
		return
	var last_tick = int(elapsed * 15)
	elapsed += dt
	if stress:
		if elapsed > 1.0:
			if not started:
				started = Time.get_ticks_usec()
			frames += 1
		if elapsed > 6.0:
			print("4 heroes + 14 foes: ", frames * 1000000.0 / (Time.get_ticks_usec() - started), " fps")
			get_tree().quit()
		if int(elapsed * 15) != last_tick:
			for a in actors:
				var progress = fmod(elapsed + a[3] * .25, 1.)
				a[0].rotation.y = snappedf(elapsed + a[3], PI / 8)
				a[0].pose("move" if progress < .5 else "attack", fmod(progress * 2., 1.), 1, a[3], false, 1. / 15)
		return
	if int(elapsed * 15) == last_tick:
		return
	if int(elapsed / 3) % pages.size() != page:
		page = int(elapsed / 3) % pages.size()
		populate.callv(pages[page])
	for a in actors:
		a[0].pose(a[1], fmod(elapsed, 1.), 1, clampi(a[3] - 1, 0, 2), a[4], 1. / 15)


func shots():
	var path = ProjectSettings.globalize_path("res://../.playtest/godot-models/")
	DirAccess.make_dir_recursive_absolute(path)
	for entry in pages:
		var group = entry[0]
		if "--heroes" in OS.get_cmdline_user_args() and group != "heroes":
			continue
		populate.callv(entry)
		await RenderingServer.frame_post_draw
		var img = get_viewport().get_texture().get_image()
		img.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
		img.save_png(path + group + ("_poses" if entry[1] else "_directions") + str(entry[2]) + ".png")
	get_tree().quit()
