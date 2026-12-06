extends Node3D
## LevelBuilder: the colossal concrete field — an open, fog-drowned plateau
## with a leaden sky, no ceiling, kilometer-scale ground and mega-pillars.

var mats: ConcreteMaterials
var player_spawn := Vector3(0, 2, 150)
var enemy_spawns: Array = []

var _static_bodies := 0


func _ready() -> void:
	mats = ConcreteMaterials.new()
	_build_ground()
	_build_distant_perimeter()
	_build_central_shaft()
	_build_pillar_forest()
	_build_wallrun_corridor()
	_build_stair_complex()
	_build_arch_promenade()
	_build_arena_west()
	_build_overhead_beams()
	_build_scatter_platforms()
	_build_lights()
	_build_atmosphere_dust()
	_setup_navigation()
	_register_spawns()


# ------------------------------------------------------------------ helpers

func box(pos: Vector3, size: Vector3, mat: Material, collide := true, parent: Node = null) -> Node3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	body.add_child(mesh)
	if collide:
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		col.shape = bs
		body.add_child(col)
	_static_bodies += 1
	(parent if parent != null else self).add_child(body)
	body.position = pos
	return body


func _multi_columns(origin: Vector3, count: Vector2i, spacing: Vector3, size: Vector3, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	(mm.mesh as BoxMesh).size = size
	mm.instance_count = count.x * count.y
	var i := 0
	for cx in count.x:
		for cz in count.y:
			var t := Transform3D(Basis(), origin + Vector3(cx * spacing.x, 0, cz * spacing.z))
			mm.set_instance_transform(i, t)
			i += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	for cx in count.x:
		for cz in count.y:
			var body := StaticBody3D.new()
			body.collision_layer = 1
			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = size
			col.shape = bs
			col.position = origin + Vector3(cx * spacing.x, size.y * 0.5, cz * spacing.z)
			body.add_child(col)
			add_child(body)


# ------------------------------------------------------------------ sections

func _build_ground() -> void:
	# Kilometer-scale concrete field.
	box(Vector3(0, -3, 0), Vector3(780, 6, 780), mats.floor_mat)
	# Raised slabs for variation.
	box(Vector3(-90, 0.75, -60), Vector3(70, 3, 60), mats.floor_mat)
	box(Vector3(100, 1.0, 90), Vector3(80, 4, 50), mats.floor_mat)
	box(Vector3(90, 0.75, -100), Vector3(50, 5, 50), mats.floor_mat)


func _build_distant_perimeter() -> void:
	# Distant mega-walls: fog silhouettes closing the world, with huge gaps.
	var h := 150.0
	var d := 380.0
	box(Vector3(-140, h / 2, -d), Vector3(480, h, 30), mats.wall_mat)
	box(Vector3(160, h / 2, -d), Vector3(400, h, 30), mats.wall_mat)
	box(Vector3(0, h / 2, d), Vector3(780, h, 30), mats.wall_mat)
	box(Vector3(-d, h / 2, -120), Vector3(30, h, 520), mats.wall_mat)
	box(Vector3(-d, h / 2, 160), Vector3(30, h, 440), mats.wall_mat)
	box(Vector3(d, h / 2, 0), Vector3(30, h, 780), mats.wall_mat)


func _build_central_shaft() -> void:
	# The spine: one colossal pillar with ring ledges — the vertical route.
	box(Vector3(0, 70, 0), Vector3(26, 140, 26), mats.column_mat)
	for lvl in range(1, 7):
		var y := float(lvl) * 14.0
		for side in 4:
			var ang := side * PI / 2.0
			var pos := Vector3(sin(ang), y, cos(ang)) * 24.0
			var ledge := box(pos + Vector3(0, 1, 0), Vector3(16, 2, 9), mats.dark_concrete)
			ledge.rotation.y = ang
	# A few grapple beams bridging across the pillar.
	box(Vector3(0, 20, 0), Vector3(70, 1.5, 3), mats.beam_mat)
	box(Vector3(0, 34, 0), Vector3(3, 1.5, 70), mats.beam_mat)


func _build_pillar_forest() -> void:
	# A forest of enormous concrete pillars marching into the fog.
	_multi_columns(Vector3(-230, 0, -230), Vector2i(7, 7), Vector3(64, 0, 64), Vector3(13, 90, 13), mats.column_mat)
	# Collar ledges on a handful of pillars near the center.
	for p in [Vector3(-38, 22, -38), Vector3(-102, 30, -38), Vector3(-38, 30, -102)]:
		box(p, Vector3(20, 2, 8), mats.dark_concrete)
		box(Vector3(p.z, p.y, p.x), Vector3(8, 2, 20), mats.dark_concrete)
	# Upper catwalk bridging the forest.
	box(Vector3(-160, 34, -120), Vector3(180, 2, 9), mats.dark_concrete)


func _build_wallrun_corridor() -> void:
	# Elevated north-east corridor: floor gap forces wallrun/walljump chains.
	var y := 12.0
	box(Vector3(150, y, -80), Vector3(80, 2, 11), mats.floor_mat)
	box(Vector3(150, y + 8, -112), Vector3(80, 16, 3), mats.wall_mat)
	box(Vector3(150, y + 8, -48), Vector3(80, 16, 3), mats.wall_mat)
	box(Vector3(150, y, -145), Vector3(80, 2, 11), mats.floor_mat)
	box(Vector3(195, 26, -96), Vector3(9, 26, 9), mats.column_mat)


func _build_stair_complex() -> void:
	# South-east monumental stairs ascending to a high platform.
	var steps := 18
	for i in steps:
		var h := (i + 1) * 1.0
		box(Vector3(150 + i * 3.2, h / 2.0, 120), Vector3(3.2, h, 28), mats.floor_mat)
	box(Vector3(210, 9.5, 120), Vector3(26, 2, 32), mats.floor_mat)
	box(Vector3(168, 11, 136), Vector3(70, 13, 2), mats.wall_mat)
	box(Vector3(190, 24, 120), Vector3(9, 28, 9), mats.column_mat)
	box(Vector3(190, 37, 120), Vector3(34, 1.5, 3), mats.beam_mat)


func _build_arch_promenade() -> void:
	# South: repeated monumental arches along a raised walkway.
	box(Vector3(0, 4, 210), Vector3(300, 2, 15), mats.floor_mat)
	for i in 9:
		var x := -120.0 + i * 30.0
		box(Vector3(x, 11, 219), Vector3(4, 18, 4), mats.column_mat)
		box(Vector3(x, 11, 201), Vector3(4, 18, 4), mats.column_mat)
		box(Vector3(x, 21, 210), Vector3(4, 3, 22), mats.wall_mat)
		if i % 2 == 0:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x, 7, 210)
			lamp.light_color = Color(1.0, 0.12, 0.05)
			lamp.light_energy = 2.0
			lamp.omni_range = 14.0
			add_child(lamp)


func _build_arena_west() -> void:
	# West sunken arena: big open fight pit with tiers.
	box(Vector3(-120, -1.5, 120), Vector3(80, 5, 80), mats.floor_mat)
	for t in 3:
		var y := 1.5 + t * 2.5
		var s := 80.0 + (3 - t) * 16.0
		box(Vector3(-120, y - 0.25, 120), Vector3(s, 2.5, s), mats.dark_concrete)
	box(Vector3(-120, 14, 120), Vector3(100, 1.2, 3), mats.beam_mat)
	box(Vector3(-120, 17, 120), Vector3(3, 1.2, 100), mats.beam_mat)


func _build_overhead_beams() -> void:
	# Scattered mid-height beams: grapple highway across the open field.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 12:
		var x := rng.randf_range(-260, 260)
		var z := rng.randf_range(-260, 260)
		if Vector2(x, z).length() < 45.0:
			continue
		var y := rng.randf_range(12, 26)
		var along_x := rng.randf() > 0.5
		var size := Vector3(55, 1.4, 2.5) if along_x else Vector3(2.5, 1.4, 55)
		box(Vector3(x, y, z), size, mats.beam_mat)


func _build_scatter_platforms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 18:
		var x := rng.randf_range(-300, 300)
		var z := rng.randf_range(-300, 300)
		if Vector2(x, z).length() < 45.0:
			continue
		var y := rng.randf_range(4, 24)
		var s := Vector3(rng.randf_range(7, 15), 1.5, rng.randf_range(7, 15))
		box(Vector3(x, y, z), s, mats.dark_concrete)
	# A few leaning mega slabs on the horizon.
	for i in 4:
		var x := rng.randf_range(-300, 300)
		var z := rng.randf_range(-300, 300)
		var slab := box(Vector3(x, 20, z), Vector3(12, 40, 4), mats.wall_mat)
		slab.rotation.z = rng.randf_range(-0.3, 0.3)
		slab.rotation.x = rng.randf_range(-0.15, 0.15)


func _build_lights() -> void:
	# Daylight scene: sparse red hazard lamps only.
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 14:
		var ang := i * TAU / 14.0 + 0.3
		var pos := Vector3(sin(ang) * rng.randf_range(60, 220), rng.randf_range(6, 16), cos(ang) * rng.randf_range(60, 220))
		var lamp := OmniLight3D.new()
		lamp.position = pos
		lamp.light_color = Color(1.0, 0.12, 0.05)
		lamp.light_energy = 2.5
		lamp.omni_range = 20.0
		add_child(lamp)
		var bulb := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3.ONE * 0.6
		bulb.mesh = sm
		bulb.material_override = mats.red_lamp_mat
		bulb.position = pos
		add_child(bulb)


func _build_atmosphere_dust() -> void:
	var p := GPUParticles3D.new()
	p.amount = 400
	p.lifetime = 14.0
	p.preprocess = 10.0
	p.visibility_aabb = AABB(Vector3(-400, -10, -400), Vector3(800, 120, 800))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(350, 50, 350)
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.6
	pm.scale_min = 0.4
	pm.scale_max = 1.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.9, 0.9, 0.9, 0.07)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	p.draw_pass_1 = q
	add_child(p)


func _setup_navigation() -> void:
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.agent_radius = 0.7
	nm.agent_height = 2.2
	nm.agent_max_climb = 0.6
	nm.agent_max_slope = 45.0
	nm.cell_size = 0.5
	nm.cell_height = 0.5
	region.navigation_mesh = nm
	add_child(region)
	region.bake_navigation_mesh(true)  # async on thread


func _register_spawns() -> void:
	enemy_spawns = [
		Vector3(40, 2, 40), Vector3(-40, 2, 40), Vector3(40, 2, -40),
		Vector3(-40, 2, -40), Vector3(120, 2, 0), Vector3(-120, 2, 0),
		Vector3(0, 2, 120), Vector3(0, 2, -120), Vector3(80, 2, -110),
		Vector3(-80, 2, 110), Vector3(-120, 3.5, 120), Vector3(150, 2, 80),
		Vector3(-160, 36, -120), Vector3(150, 14, -80),
	]
