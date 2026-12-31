class_name Bits extends MultiMeshInstance3D
## Chunky confetti-like particles for every impact. One draw call.
const MAX := 700
## Every particle is an upright square of whole pixels, facing the camera.
const FLAT := Basis(Vector3(1, 0, 0), Vector3(0, 0.5735764, -0.8191520), Vector3(0, 0.8191520, 0.5735764))
var _p: Array[Dictionary] = []

func _init() -> void:
	var box := QuadMesh.new(); box.size = Vector2.ONE
	var mat := ShaderMaterial.new(); mat.shader = preload("res://pixel/bit.gdshader")
	box.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D; multimesh.use_colors = true; multimesh.mesh = box
	multimesh.instance_count = MAX; multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-5, -5, -5), Vector3(40, 20, 30))

func burst(at: Vector3, colors: Array, n: int, speed := 4.0, size := 0.12, life := 0.5, up := 3.0, gravity := 12.0) -> void:
	for i in n:
		if _p.size() >= MAX: return
		var a := randf() * TAU; var s := speed * randf_range(0.35, 1.0)
		_p.append({at = at + Vector3(randf_range(-0.1, 0.1), 0, randf_range(-0.1, 0.1)), v = Vector3(cos(a) * s, up * randf_range(0.3, 1.2), sin(a) * s), c = Palette.near(colors[i % colors.size()]), s = size * randf_range(0.6, 1.3), t = 0.0, l = life * randf_range(0.7, 1.2), g = gravity, r = randf() * TAU})

func _process(dt: float) -> void:
	var k := 0
	var keep: Array[Dictionary] = []
	for b in _p:
		b.t += dt
		if b.t >= b.l: continue
		b.v.y -= b.g * dt; b.at += b.v * dt
		if b.at.y < 0.05 and b.g > 0.0: b.at.y = 0.05; b.v *= Vector3(0.6, -0.35, 0.6)
		b.r += dt * 7.0
		multimesh.set_instance_transform(k, Transform3D(FLAT.scaled(Vector3.ONE * maxf(1.0, roundf(b.s * 24.0 * (1.0 - b.t / b.l) * 1.15)) / 24.0), b.at))
		multimesh.set_instance_color(k, (b.c as Color).srgb_to_linear())
		k += 1; keep.append(b)
	_p = keep
	multimesh.visible_instance_count = k
