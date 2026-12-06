extends Node3D
## GrappleHook: raycast targeting, visual rope, pull/swing physics.
## Never stops the player at the point — it builds momentum.

var active := false
var point := Vector3.ZERO
var rope_length := 0.0

var _rope: MeshInstance3D
var _rope_mat: StandardMaterial3D


func _ready() -> void:
	_rope = MeshInstance3D.new()
	var im := ImmediateMesh.new()
	_rope.mesh = im
	_rope_mat = StandardMaterial3D.new()
	_rope_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rope_mat.albedo_color = Color(0.85, 0.75, 0.5)
	_rope_mat.emission_enabled = true
	_rope_mat.emission = Color(0.9, 0.7, 0.3)
	_rope_mat.emission_energy_multiplier = 1.5
	_rope.material_override = _rope_mat
	_rope.top_level = true
	add_child(_rope)
	_rope.visible = false


func try_fire(from: Vector3, dir: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 75.0, 1, [get_parent().get_rid()])
	var r := space.intersect_ray(q)
	if r.is_empty():
		# Miss feedback.
		AudioManager.play("whoosh", 1.4, -12.0)
		return false
	active = true
	point = r["position"]
	rope_length = from.distance_to(point) * 0.92
	AudioManager.play("hook_fire", randf_range(0.95, 1.1))
	AudioManager.play_at("hook_hit", point)
	VFX.flash(point, 0.6, Color(1.0, 0.85, 0.4))
	return true


func release() -> void:
	active = false
	_rope.visible = false


func _process(_delta: float) -> void:
	if not active:
		_rope.visible = false
		return
	_rope.visible = true
	var start: Vector3 = get_parent().global_position + Vector3.UP * 1.4
	var end := point
	var im: ImmediateMesh = _rope.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	im.surface_add_vertex(start)
	im.surface_add_vertex(end)
	im.surface_end()
	# Tension pulse.
	_rope_mat.emission_energy_multiplier = 1.2 + 0.8 * sin(Time.get_ticks_msec() * 0.02)
