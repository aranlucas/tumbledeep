class_name CharacterModel
extends Node3D

const HEIGHTS = preload("res://characters/heights.gd").VALUES
const TRAIL_COLORS := {
	"reaper": Color("80ffce"),
	"bard": Color("ffff86"),
	"countess": Color("eaaded"),
}
const LOOPS := ["idle", "move", "held", "thrown", "stun"]
const HERO_SHADER := preload("res://characters/toon_hero.gdshader")
const SILHOUETTE := preload("res://characters/silhouette.gdshader")
const PALETTE := preload("res://characters/toon.gd")

static var _next_oid := 0
static var _scenes := {}
static var _materials := {}
var height: float
var _player: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _warning := false
var _hero := false
var _clip := ""
var _phase := 0.0
var _flash := 0.0

static func create(kind: String, tint := Color.WHITE) -> CharacterModel:
	var model := CharacterModel.new()
	model.name = kind
	model.height = HEIGHTS[kind]
	if not _scenes.has(kind):
		_scenes[kind] = load("res://characters/%s.glb" % kind)
	var scene: PackedScene = _scenes[kind]
	var actor := scene.instantiate()
	model.add_child(actor)
	model._player = actor.get_node("AnimationPlayer")
	model._player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model._hero = model._player.has_animation("attack0")
	var oid := 0.06 + 0.02 * _next_oid
	_next_oid = (_next_oid + 1) % 20
	var paints := {}
	for node in actor.find_children("*", "MeshInstance3D"):
		var part := node as MeshInstance3D
		model._meshes.append(part)
		part.set_instance_shader_parameter("oid", oid)
		for i in part.mesh.get_surface_count():
			var original := part.mesh.surface_get_material(i) as StandardMaterial3D
			var key := original.resource_name
			if not paints.has(key):
				var color := original.albedo_color
				if key == "tint" and tint != Color.WHITE:
					color = tint
				if key == "trail":
					color = TRAIL_COLORS.get(kind, Color("ffda71"))
				var player := model._hero and tint != Color.WHITE
				var cache_key := kind + key + color.to_html() + (tint.to_html() if player else "")
				if not _materials.has(cache_key):
					var mat := PALETTE.material(color, 0.5 if key in ["glow", "trail"] else 0.0)
				
					if player and key != "trail":
						mat.shader = HERO_SHADER
						var ghost := ShaderMaterial.new()
						ghost.shader = SILHOUETTE
						ghost.set_shader_parameter("tint", tint)
						mat.next_pass = ghost
					if original.albedo_texture:
						mat.set_shader_parameter("paint", original.albedo_texture)
					_materials[cache_key] = mat
				paints[key] = _materials[cache_key]
			part.set_surface_override_material(i, paints[key])
			if key == "trail":
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model

func pose(state: String, t: float, speed: float, combo: int, carrying: bool, dt: float) -> void:
	var clip := "skill" if state == "rewind" else state
	if carrying and state in ["idle", "move"]:
		clip = "carry_" + state
	elif _hero and state == "attack":
		clip = "attack%d" % clampi(combo, 0, 2)
	elif _hero and state == "attack2":
		clip = "secondary"
	if clip != _clip:
		var blend := 0.035 if state in ["attack", "attack2", "skill"] else 0.105
		# Seek chooses the sample. A zero playback speed lets advance drive just the fade.
		_player.play(clip, 0.0 if _clip.is_empty() else blend, 0.0)
		_clip = clip
		_phase = 0.0
	var duration := _player.get_animation(clip).length
	var sample_time := clampf(t, 0.0, 1.0) * duration
	if state in LOOPS:
		var rate := lerpf(0.35, 1.0, clampf(speed, 0, 1)) if state == "move" else 1.0
		_phase = fposmod(_phase + dt * rate, duration)
		sample_time = _phase
	# Keep the final sample active for holds and repeated attacks.
	_player.seek(minf(sample_time, duration - 0.0001), false)
	_player.advance(dt)
	var warning := state in ["windup", "windup2"]
	if warning or _warning:
		var pulse := (0.05 + 0.1 * t) * (0.75 + 0.25 * sin(t * 22)) if warning else 0.0
		for part in _meshes:
			part.set_instance_shader_parameter("warning", pulse)
	_warning = warning

func set_flash(amount: float) -> void:
	if _flash == amount:
		return
	_flash = amount
	for part in _meshes:
		part.set_instance_shader_parameter("hit", amount)
