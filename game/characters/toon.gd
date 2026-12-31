class_name Toon
extends RefCounted

const SHADER := preload("res://characters/toon.gdshader")

static func material(color: Color, glow := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("glow", glow)
	return mat
