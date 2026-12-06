class_name ConcreteMaterials
extends RefCounted
## Factory for the level's shared materials. A handful of concrete variants
## plus metals, emissives and glass-void keep repetition down.

var shader: Shader

var floor_mat: ShaderMaterial
var wall_mat: ShaderMaterial
var column_mat: ShaderMaterial
var dark_concrete: ShaderMaterial
var metal_mat: StandardMaterial3D
var rust_mat: StandardMaterial3D
var beam_mat: StandardMaterial3D
var hazard_mat: StandardMaterial3D
var red_lamp_mat: StandardMaterial3D


func _init() -> void:
	shader = load("res://shaders/concrete.gdshader")
	floor_mat = _concrete(Color(0.5, 0.49, 0.47), 0.045, 0.55, 0.35)
	wall_mat = _concrete(Color(0.58, 0.57, 0.55), 0.08, 0.5, 0.45)
	column_mat = _concrete(Color(0.52, 0.51, 0.5), 0.16, 0.6, 0.3)
	dark_concrete = _concrete(Color(0.34, 0.34, 0.35), 0.06, 0.7, 0.5)

	metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.22, 0.22, 0.24)
	metal_mat.metallic = 0.85
	metal_mat.roughness = 0.45

	rust_mat = StandardMaterial3D.new()
	rust_mat.albedo_color = Color(0.38, 0.22, 0.12)
	rust_mat.metallic = 0.4
	rust_mat.roughness = 0.85

	beam_mat = StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.16, 0.16, 0.17)
	beam_mat.metallic = 0.9
	beam_mat.roughness = 0.35

	hazard_mat = StandardMaterial3D.new()
	hazard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hazard_mat.albedo_color = Color(0.9, 0.6, 0.1)
	hazard_mat.emission_enabled = true
	hazard_mat.emission = Color(0.9, 0.55, 0.05)
	hazard_mat.emission_energy_multiplier = 2.0

	red_lamp_mat = StandardMaterial3D.new()
	red_lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red_lamp_mat.albedo_color = Color(1.0, 0.1, 0.05)
	red_lamp_mat.emission_enabled = true
	red_lamp_mat.emission = Color(1.0, 0.08, 0.04)
	red_lamp_mat.emission_energy_multiplier = 4.0


func _concrete(color: Color, seams: float, weather: float, moist: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("base_color", color)
	m.set_shader_parameter("seam_scale", seams)
	m.set_shader_parameter("weathering", weather)
	m.set_shader_parameter("moisture", moist)
	m.set_shader_parameter("crack_amount", randf_range(0.35, 0.7))
	return m
