extends Node
## VFX: pooled particle bursts, shockwaves, decals, impact flashes.

const POOL_SIZE := 24

var _pools := {}
var _decal_pool: Array = []
var _decal_idx := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pools["dust"] = _make_pool(_dust_mat(), POOL_SIZE)
	_pools["sparks"] = _make_pool(_spark_mat(), 16)
	_pools["blood"] = _make_pool(_blood_mat(), 16)
	_pools["chips"] = _make_pool(_chip_mat(), 12)
	_pools["trail"] = _make_pool(_trail_mat(), 10)
	_init_decals()


func burst(kind: String, pos: Vector3, dir: Vector3 = Vector3.UP, count := 20) -> void:
	if not _pools.has(kind):
		return
	var p: GPUParticles3D = _next_free(_pools[kind])
	if p == null:
		return
	p.global_position = pos
	p.amount = count
	(p.process_material as ParticleProcessMaterial).direction = dir
	p.emitting = false
	p.restart()
	p.emitting = true


func shockwave(pos: Vector3, size := 3.0, color := Color(1.0, 0.9, 0.7)) -> void:
	# Expanding square slab-wave (no circular shapes).
	var ring := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(size * 2.0, 0.25, size * 2.0)
	ring.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mat
	ring.scale = Vector3.ONE * 0.05
	get_tree().current_scene.add_child(ring)
	ring.global_position = pos + Vector3.UP * 0.2
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.chain().tween_callback(ring.queue_free)


func flash(pos: Vector3, size := 1.0, color := Color(1.0, 0.95, 0.8)) -> void:
	# Billboard pixel star burst (square-ish, 2D style).
	var s := Sprite3D.new()
	if _star_tex == null:
		_star_tex = ImageTexture.create_from_image(_star_img())
	s.texture = _star_tex
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.pixel_size = size * 0.12
	s.modulate = color
	get_tree().current_scene.add_child(s)
	s.global_position = pos
	var tw := s.create_tween().set_parallel(true)
	tw.tween_property(s, "pixel_size", size * 0.3, 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(s.queue_free)


var _star_tex: ImageTexture = null

func _star_img() -> Image:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := absf(x - 7.5) + absf(y - 7.5)
			if d < 4.0:
				img.set_pixel(x, y, Color(1, 1, 1, 1.0 - d / 5.0))
	return img


func decal(pos: Vector3, normal: Vector3, size := 0.5) -> void:
	var d: MeshInstance3D = _decal_pool[_decal_idx]
	_decal_idx = (_decal_idx + 1) % _decal_pool.size()
	d.visible = true
	d.global_position = pos + normal * 0.02
	var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	d.look_at_from_position(d.global_position, d.global_position + normal, up)
	d.scale = Vector3.ONE * size


func screen_hit(strength: float) -> void:
	Game.screen_flash.emit(strength)


func _next_free(pool: Array) -> GPUParticles3D:
	for p in pool:
		if not p.emitting:
			return p
	return pool[0]


func _make_pool(mat: StandardMaterial3D, n: int) -> Array:
	var pool: Array = []
	for i in n:
		var p := GPUParticles3D.new()
		p.amount = 20
		p.lifetime = 0.9
		p.one_shot = true
		p.explosiveness = 1.0
		p.local_coords = false
		p.emitting = false
		var pm := ParticleProcessMaterial.new()
		pm.spread = 70.0
		pm.initial_velocity_min = 3.0
		pm.initial_velocity_max = 9.0
		pm.gravity = Vector3(0, -22, 0)
		pm.damping_min = 2.0
		pm.damping_max = 6.0
		pm.scale_min = 0.5
		pm.scale_max = 1.6
		p.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2(0.16, 0.16)
		q.material = mat
		p.draw_pass_1 = q
		add_child(p)
		pool.append(p)
	return pool


func _base_particle_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = color
	return m


func _dust_mat() -> StandardMaterial3D:
	var m := _base_particle_mat(Color(0.62, 0.6, 0.56, 0.5))
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


func _spark_mat() -> StandardMaterial3D:
	var m := _base_particle_mat(Color(1.0, 0.8, 0.35, 0.95))
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.2)
	m.emission_energy_multiplier = 3.0
	return m


func _blood_mat() -> StandardMaterial3D:
	var m := _base_particle_mat(Color(0.65, 0.1, 0.1, 0.85))
	return m


func _chip_mat() -> StandardMaterial3D:
	var m := _base_particle_mat(Color(0.55, 0.54, 0.5, 0.95))
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	return m


func _trail_mat() -> StandardMaterial3D:
	var m := _base_particle_mat(Color(0.7, 0.85, 1.0, 0.4))
	m.emission_enabled = true
	m.emission = Color(0.5, 0.7, 1.0)
	return m


func _init_decals() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.08, 0.08, 0.09, 0.7)
	mesh.material = mat
	for i in 32:
		var d := MeshInstance3D.new()
		d.mesh = mesh
		d.visible = false
		add_child(d)
		_decal_pool.append(d)
