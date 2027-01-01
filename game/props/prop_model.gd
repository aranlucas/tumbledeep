class_name PropModel
extends Node3D

const Builder = preload("res://props/builder.gd")
static var _next_id := 0
const SPIN := ["gem", "heart", "key"]
const SHOTS := [
	"arrow", "bolt", "bone", "wave", "spore", "snowball", "gear", "bubble", "shard", "note"
]
var height: float
var _kind: String
var _parts := {}
var _clock := 0.0
var _blink := 0.0
var _state := ""
var _pivot: Node3D
var _relic := false
var _pickup := false
var _animated := true


static func create(kind: String, tint := Color.WHITE) -> PropModel:
	var model := PropModel.new()
	var oid := .06 + .02 * _next_id
	_next_id = (_next_id + 1) % 20
	model.name = kind
	model._kind = kind
	model._relic = kind.begins_with("relic_")
	model._pickup = kind in SPIN
	var data := Builder.build(kind, tint)
	model._pivot = Node3D.new()
	model.add_child(model._pivot)
	for id in data.parts:
		var m := MeshInstance3D.new()
		m.name = id
		m.mesh = data.parts[id]
		m.set_instance_shader_parameter("oid", oid)
		model._pivot.add_child(m)
		model._parts[id] = m
		if id in ["timer", "spark", "eyes", "flame", "jet", "light"] or kind in SHOTS:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.height = (
		{
			"altar": 1.61,
			"brazier": 1.34,
			"chest": .798,
			"pot": .681,
			"pedestal": .746,
			"chicken": .904,
			"fountain": 1.721
		}
		. get(kind, data.height)
	)
	if model._relic:
		model.height = .951
	if model._pickup:
		model.height = .603
	if kind in SHOTS:
		model._pivot.position.y = .13
		model.height = .28
	model._animated = (
		model._pickup
		or model._relic
		or (
			kind
			in [
				"pot",
				"bomb",
				"plant",
				"chest",
				"altar",
				"pedestal",
				"brazier",
				"plate",
				"gong",
				"dummy",
				"chicken",
				"fountain"
			]
		)
	)
	model.pose("idle", 0, 0)
	return model


func pose(state: String, t: float, dt: float) -> void:
	if not _animated:
		return
	if (
		state == _state
		and (
			state in ["off", "closed"]
			or (state == "idle" and _kind in ["pot", "bomb", "dummy", "chest"])
		)
	):
		return
	_state = state
	_clock += dt
	var bob := sin(_clock * 3.7)
	if _pickup or _relic:
		_pivot.position.y = (.519 if _relic else .326) + .068 * bob
		_pivot.rotation = Vector3(-.773, _clock * (1.08 if _relic else 2.4), 0)
		return
	match _kind:
		"pot":
			var haunted := state == "haunted"
			_parts.eyes.visible = haunted
			_pivot.rotation.z = .16 * sin(_clock * 15) if haunted else 0.
			_pivot.position.y = .062 * absf(bob) if haunted else 0.
		"bomb":
			var lit := state == "lit"
			_parts.spark.visible = lit
			_pivot.scale = Vector3.ONE * (1. + .248 * t if lit else 1.)
			_blink += dt * (7. + t * t * 28.)
			var pulse := .5 + .5 * sin(_blink)
			_parts.body.set_instance_shader_parameter(
				"warning", pulse * (.29 + t * .73) if lit else 0.
			)
		"plant":
			var ready := state != "empty"
			_parts.fruit.visible = ready or t > .01
			var size := 1. if ready else maxf(.001, t)
			_parts.fruit.scale = Vector3.ONE * size
			_parts.fruit.position.y = .041 * bob if ready else .162 * (1. - t)
		"chest":
			_parts.lid.position = Vector3(0, .488, -.319)
			_parts.lid.rotation.x = (
				-1.86 * (1. - pow(1. - t, 3.) + .17 * sin(t * PI * 2.) * t)
				if state == "open"
				else 0.
			)
		"altar", "brazier", "pedestal":
			var flame: MeshInstance3D = _parts.flame
			flame.position.y = .654
			flame.visible = state != "empty"
			var size := .73 if _kind == "brazier" else (1.53 if state == "calling" else 1.)
			flame.scale = Vector3(size, size * (1. + .113 * sin(_clock * 9)), size)
			flame.rotation.z = .069 * sin(_clock * 6)
		"plate", "gong":
			var timer: MeshInstance3D = _parts.timer
			timer.visible = state == "on" and t > .001
			timer.position = Vector3(0, .681, .355) if _kind == "gong" else Vector3(0, .254, 0)
			timer.rotation.x = 1.124 if _kind == "gong" else 0.
			timer.scale = Vector3(maxf(.001, t), 1, maxf(.001, t))
		"dummy":
			_parts.straw.rotation.z = .374 * t * sin(_clock * 32) if state == "hit" else 0.
		"chicken":
			var panic := state == "held"
			var moving := state == "move"
			var flap := sin(_clock * (34. if panic else 18.))
			_pivot.position.y = .089 * absf(flap) if moving else .011 * bob
			_pivot.rotation.z = flap * (.204 if panic else .114 if moving else .028)
			for s in [-1, 1]:
				var wing: MeshInstance3D = _parts["wing" + str(s)]
				wing.position = Vector3((.239 if panic else .181) * s, .381, -.035)
				wing.rotation.z = s * (1.13 + flap if panic else .173 + .15 * flap)
		"fountain":
			_parts.jet.position.y = 1.107
			_parts.jet.scale.y = 1. + .23 * bob
