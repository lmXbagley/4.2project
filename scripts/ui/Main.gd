extends Node
## Main: wires environment, level, player, enemies, HUD and menus together.

var menus: CanvasLayer
var hud: CanvasLayer
var level: Node3D
var player: CharacterBody3D
var game_started := false
var _wave_number := 0
var _pending_spawns := 0
var _menu_cam: Camera3D
var _menu_angle := 0.0


func _ready() -> void:
	Game.reset()
	_build_environment()
	level = load("res://scripts/level/LevelBuilder.gd").new()
	level.name = "Level"
	add_child(level)
	hud = load("res://scripts/ui/HUD.gd").new()
	hud.name = "HUD"
	hud.visible = false
	add_child(hud)
	menus = load("res://scripts/ui/Menus.gd").new()
	menus.name = "Menus"
	add_child(menus)
	menus.start_requested.connect(_start_game)
	menus.show_main_menu()
	_menu_cam = Camera3D.new()
	_menu_cam.fov = 75
	add_child(_menu_cam)
	_menu_cam.current = true
	Game.area_cleared.connect(_on_area_cleared)
	Game.player_died.connect(func(): menus.show_death())
	if "--autoplay" in OS.get_cmdline_user_args():
		_start_game.call_deferred()


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	# Leaden overcast sky: bright, foggy day, no ceiling.
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.36, 0.39, 0.44)
	sky_mat.sky_horizon_color = Color(0.66, 0.67, 0.69)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.42, 0.43, 0.45)
	sky_mat.ground_horizon_color = Color(0.64, 0.65, 0.67)
	sky_mat.sun_angle_max = 8.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.6
	# Foggy day depth.
	env.fog_enabled = true
	env.fog_light_color = Color(0.63, 0.65, 0.68)
	env.fog_density = 0.0045
	env.fog_sky_affect = 1.0
	env.fog_height = 1.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.85, 0.87, 0.9)
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_length = 220.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_intensity = 0.8
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-22, 35, 0)
	sun.light_color = Color(0.95, 0.96, 0.98)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)


func _start_game() -> void:
	if game_started:
		return
	game_started = true
	_menu_cam.current = false
	_menu_cam.queue_free()
	menus.hide_all()
	menus.in_game = true
	hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_spawn_player()
	_start_wave()


func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(load("res://scripts/player/Player.gd"))
	var col := CollisionShape3D.new()
	col.name = "Collider"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	player.add_child(col)
	var head := Node3D.new()
	head.name = "Head"
	head.set_script(load("res://scripts/player/PlayerCamera.gd"))
	player.add_child(head)
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.current = true
	cam.near = 0.05
	head.add_child(cam)
	var weapon := Node3D.new()
	weapon.name = "ClawsWeapon"
	weapon.set_script(load("res://scripts/combat/ClawsWeapon.gd"))
	head.add_child(weapon)
	var hook := Node3D.new()
	hook.name = "GrappleHook"
	hook.set_script(load("res://scripts/player/GrappleHook.gd"))
	player.add_child(hook)
	head.position = Vector3(0, 1.6, 0)
	add_child(player)
	player.global_position = level.player_spawn + Vector3.UP * 0.5
	head.rotation = Vector3(0, PI, 0)  # face the structure


func _start_wave() -> void:
	_wave_number += 1
	Game.wave = _wave_number
	Game.wave_started.emit(_wave_number)
	var count: int = mini(8 + _wave_number * 2, 28)
	var composition: Array = []
	for i in count:
		var r := float(i % 5)
		if r == 4 and _wave_number > 1:
			composition.append("Brute")
		elif r == 3:
			composition.append("Stalker")
		else:
			composition.append("Hunter")
	composition.append("Stalker")
	_pending_spawns = composition.size()
	for i in composition.size():
		_spawn_enemy_delayed(composition[i], 0.4 + i * 0.3)


func _spawn_enemy_delayed(kind: String, delay: float) -> void:
	get_tree().create_timer(delay).timeout.connect(func():
		if not game_started:
			return
		var e: CharacterBody3D
		match kind:
			"Brute":
				e = load("res://scripts/enemies/Brute.gd").new()
			"Stalker":
				e = load("res://scripts/enemies/Stalker.gd").new()
			_:
				e = load("res://scripts/enemies/Hunter.gd").new()
		e.name = kind + str(randi() % 10000)
		add_child(e)
		var spawns: Array = level.enemy_spawns
		e.global_position = spawns[randi() % spawns.size()] + Vector3(randf_range(-4, 4), 1.0, randf_range(-4, 4))
		e.player = player)


func _on_area_cleared() -> void:
	if not game_started:
		return
	player.heal_full()
	player.style.reset()
	get_tree().create_timer(4.0).timeout.connect(func():
		if game_started and not player.dead:
			_start_wave())


var _dbg_t := 0.0

var _sim_timers := {"jump": 2.0, "dash": 3.0, "attack": 1.5, "slide": 7.0, "grapple": 11.0}

func _process(delta: float) -> void:
	if not game_started and _menu_cam != null:
		# Slow cinematic orbit over the concrete field.
		_menu_angle += delta * 0.06
		var r := 220.0
		_menu_cam.global_position = Vector3(sin(_menu_angle) * r, 90.0 + sin(_menu_angle * 0.7) * 20.0, cos(_menu_angle) * r)
		_menu_cam.look_at(Vector3(0, 20, 0), Vector3.UP)
	if "--autoplay" in OS.get_cmdline_user_args() and game_started:
		_simulate_inputs(delta)
		_dbg_t += delta
		if _dbg_t >= 5.0:
			_dbg_t = 0.0
			if player:
				var hp: float = player.hp_ratio() * 100.0
				var sp: float = player.current_speed()
				var en: int = Game.alive_enemies.size()
				var st: String = player.style.rank_name()
				print("DBG t=%.0f hp=%.0f speed=%.1f vy=%.1f pos=(%.0f,%.0f,%.0f) enemies=%d style=%s dead=%s" % [Game.level_time, hp, sp, player.velocity.y, player.global_position.x, player.global_position.y, player.global_position.z, en, st, player.dead])


func _simulate_inputs(delta: float) -> void:
	if player == null or player.dead:
		return
	Input.action_press("move_forward")
	# Aim at the nearest enemy so simulated attacks connect.
	var nearest: Node3D = null
	var best := 1e9
	for e in Game.alive_enemies:
		if is_instance_valid(e):
			var d: float = e.global_position.distance_to(player.global_position)
			if d < best:
				best = d
				nearest = e
	if nearest:
		var head: Node3D = player.get_node("Head")
		var to: Vector3 = nearest.global_position + Vector3.UP * 1.2 - (player.global_position + Vector3.UP * 1.2)
		head.yaw = atan2(-to.x, -to.z)
		head.pitch = clampf(asin(clampf(to.y / maxf(to.length(), 0.1), -1.0, 1.0)), -1.2, 1.2)
	for key in _sim_timers:
		_sim_timers[key] -= delta
	if _sim_timers["jump"] <= 0.0:
		_sim_timers["jump"] = randf_range(1.5, 3.0)
		Input.action_press("jump")
		get_tree().create_timer(0.15).timeout.connect(func(): Input.action_release("jump"))
	if _sim_timers["dash"] <= 0.0:
		_sim_timers["dash"] = randf_range(2.0, 4.0)
		Input.action_press("dash")
		get_tree().create_timer(0.1).timeout.connect(func(): Input.action_release("dash"))
	if _sim_timers["attack"] <= 0.0:
		_sim_timers["attack"] = randf_range(0.8, 1.6)
		Input.action_press("attack")
		get_tree().create_timer(0.1).timeout.connect(func(): Input.action_release("attack"))
	if _sim_timers["slide"] <= 0.0:
		_sim_timers["slide"] = randf_range(6.0, 10.0)
		Input.action_press("slide")
		get_tree().create_timer(0.8).timeout.connect(func(): Input.action_release("slide"))
	if _sim_timers["grapple"] <= 0.0:
		_sim_timers["grapple"] = randf_range(9.0, 14.0)
		Input.action_press("grapple")
		get_tree().create_timer(1.2).timeout.connect(func(): Input.action_release("grapple"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and game_started and player != null and player.dead:
		get_tree().reload_current_scene()
