extends RefCounted

const COLLECTION := preload("res://props/enamel.glb")
const GLOW := {
	"cap": .25,
	"eyes": 1.1,
	"spark": 1.,
	"timer": .85,
	"flame": .6,
	"portal": .5,
	"jet": .35,
	"light": .88
}
static var models := {}


static func load_collection() -> void:
	var scene := COLLECTION.instantiate()
	var materials := {}
	for node: MeshInstance3D in scene.get_children():
		var kind := node.name.get_slice("__", 0)
		var id := node.name.get_slice("__", 1)
		var mesh := node.mesh
		var glow: float = GLOW.get(id, .23 if kind.begins_with("relic_") else 0.)
		if not materials.has(glow):
			var mat := Toon.material(Color.WHITE, glow)
			mat.set_shader_parameter("paint", mesh.surface_get_material(0).albedo_texture)
			materials[glow] = mat
		mesh.surface_set_material(0, materials[glow])
		if not models.has(kind):
			models[kind] = {"parts": {}, "height": 0.}
		models[kind].parts[id] = mesh
		models[kind].height = maxf(models[kind].height, mesh.get_aabb().end.y)
	scene.free()


static func build(kind: String, tint: Color) -> Dictionary:
	if models.is_empty():
		load_collection()
	if kind == "mirror":
		kind = "mirror_a"
	if kind == "chest" and tint != Color.WHITE:
		kind = "chest_gold"
	return models[kind]
