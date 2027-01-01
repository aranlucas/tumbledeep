class_name Decals extends Node3D
## Immediate-mode floor marks: call put() every frame for whatever should be visible, then flush().
enum { DANGER, RING, SLASH, LANE, PLAYER, SPAWN, SHOCK, WAVE, LEE }
var _pool: Array[MeshInstance3D] = []
var _used := 0
var _mat := ShaderMaterial.new()
var _quad := QuadMesh.new()

func _init() -> void:
	_mat.shader = preload("res://view/decal.gdshader")
	_quad.size = Vector2(2, 2); _quad.orientation = PlaneMesh.FACE_Y

func put(mode: int, at: Vector2, size: Vector2, color: Color, p := 1.0, yaw := 0.0, y := 0.03, arc := 1.2) -> void:
	if _used == _pool.size():
		var m := MeshInstance3D.new()
		m.mesh = _quad; m.material_override = _mat; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m); _pool.append(m)
	var n := _pool[_used]
	n.visible = true
	n.position = Vector3(at.x, y + _used * 0.0008, at.y); n.scale = Vector3(size.x, 1, size.y); n.rotation.y = yaw
	n.set_instance_shader_parameter("mode", mode); n.set_instance_shader_parameter("tint", color)
	n.set_instance_shader_parameter("p", p); n.set_instance_shader_parameter("arc", arc)
	_used += 1

## A strip starting at `from`, pointing along `angle`.
func lane(from: Vector2, angle: float, length: float, width: float, color: Color, p: float) -> void:
	put(LANE, from + Vector2.from_angle(angle) * length / 2.0, Vector2(width / 2.0, length / 2.0), color, p, PI / 2 - angle)

func flush() -> void:
	for i in range(_used, _pool.size()): _pool[i].visible = false
	_used = 0
