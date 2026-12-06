extends CharacterBody3D
## Player: speed FPS controller.
## Shift = dash (deterministic speed along view), Ctrl = ground slide (instant
## 90 along camera) / wall slide (stick + ride walls at speed) / slam in air.
## Space = charged jump on release; walljump leaves perpendicular like off a floor.

const MovementConfigRes := preload("res://scripts/movement/PlayerMovementConfig.gd")
const StyleRankScript := preload("res://scripts/combat/StyleRank.gd")

enum S { GROUND, AIR, SLIDE, WALLSLIDE }

const LAYER_WORLD := 1
const LAYER_ENEMY := 4

var config: MovementConfigRes = MovementConfigRes.new()
var state: int = S.AIR
var wallrun_tilt := 0.0
var dead := false

# Timers.
var _coyote := 0.0
var _jump_buffer := 0.0
var _dash_charges: int = 3
var _dash_recharge := 0.0
var _dash_time := 0.0
var _dash_dir := Vector3.ZERO
var _dash_vel := Vector3.ZERO
var _slide_dust_t := 0.0
var _diving := false

# Charged jump.
var _jump_holding := false
var _jump_hold := 0.0
var _buffered_power := -1.0

# Wall slide.
var _wall_normal := Vector3.ZERO
var _wallslide_time := 0.0
var _wallslide_side := 0.0

# Grapple.
var _grapple_cooldown := 0.0
var _last_grapple_time := -10.0

# Refs.
@onready var head: Node3D = $Head
@onready var hook: Node3D = $GrappleHook
@onready var weapon: Node3D = $Head/ClawsWeapon
@onready var collider: CollisionShape3D = $Collider

var _hp := 100.0
var _max_hp := 100.0
var _regen_delay := 0.0
var _capsule_normal_height := 1.8
var _crouched := false
var last_hurt_at := -10.0
var style: Node

var _slide_snd: AudioStreamPlayer
var _wind_snd: AudioStreamPlayer
var _wind_gust_t := 0.0
var _wind_gust := 1.0


func _ready() -> void:
	Game.register_player(self)
	collision_layer = 2
	collision_mask = LAYER_WORLD | LAYER_ENEMY
	_capsule_normal_height = (collider.shape as CapsuleShape3D).height
	_dash_charges = config.dash_charges
	style = StyleRankScript.new()
	style.name = "StyleRank"
	add_child(style)
	Game.hit_taken.connect(style.on_player_hurt)
	_slide_snd = _make_loop("slide_loop")
	_wind_snd = _make_loop("wind_loop")


func _make_loop(stream_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = AudioManager._sfx_streams[stream_name]
	p.bus = "SFX"
	p.volume_db = -60.0
	add_child(p)
	p.play()
	return p


func _physics_process(delta: float) -> void:
	if dead:
		velocity.x = move_toward(velocity.x, 0.0, delta * 20.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 20.0)
		if not is_on_floor():
			velocity.y -= 26.0 * delta
		move_and_slide()
		return

	_update_timers(delta)
	var wish := _wish_dir()
	var was_airborne := not is_on_floor()

	match state:
		S.GROUND:
			_ground_move(delta, wish)
		S.AIR:
			_air_move(delta, wish)
		S.SLIDE:
			_slide_move(delta, wish)
		S.WALLSLIDE:
			_wallslide_move(delta)

	_grapple_forces(delta)
	_dash_forces()
	_apply_gravity(delta)
	move_and_slide()
	_body_slam()
	_update_state(delta, wish, was_airborne)
	_update_sounds()
	_update_audio_dim(delta)
	_update_regen(delta)
	_update_camera_height(delta)
	if global_position.y < -40.0:
		global_position = Vector3(0, 6, 150)
		velocity = Vector3.ZERO
		take_damage(20.0, global_position + Vector3.FORWARD)


func _update_timers(delta: float) -> void:
	_coyote -= delta
	_jump_buffer -= delta
	_grapple_cooldown -= delta
	if _dash_charges < config.dash_charges:
		_dash_recharge -= delta
		if _dash_recharge <= 0.0:
			_dash_charges += 1
			_dash_recharge = config.dash_cooldown
	if _jump_buffer <= 0.0:
		_buffered_power = -1.0
	# Charged jump: fires on Space release; hold time scales the height.
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = config.jump_buffer_time
		_jump_holding = true
		_jump_hold = 0.0
		_buffered_power = -1.0
	if _jump_holding:
		_jump_hold += delta
		_jump_buffer = config.jump_buffer_time
		if not Input.is_action_pressed("jump"):
			_jump_holding = false
	if Input.is_action_just_released("jump") and _jump_buffer > 0.0:
		var power := _jump_power_for_hold(_jump_hold)
		if state == S.WALLSLIDE:
			_walljump(power)  # walljump fires on release, like a normal jump
		elif is_on_floor() or _coyote > 0.0:
			_do_jump(power)
		elif state != S.WALLSLIDE:
			_buffered_power = power
	if is_on_floor():
		_coyote = config.coyote_time
	# Charge feedback: proportional shake.
	var charge := jump_charge_ratio()
	if charge > 0.0:
		head.add_trauma(delta * 2.2 * charge)
	# Ctrl: slide / wall slide / slam.
	if Input.is_action_just_pressed("slide"):
		if is_on_floor():
			_enter_slide()
		elif state != S.WALLSLIDE and not _diving:
			if not _try_wallslide():
				_start_dive()  # Ctrl in open air = slam


func _jump_power_for_hold(t: float) -> float:
	if t < config.jump_charge_start:
		return 1.0
	var k := clampf((t - config.jump_charge_start) / (config.jump_charge_max - config.jump_charge_start), 0.0, 1.0)
	return 1.0 + k * (config.jump_max_multiplier - 1.0)


func jump_charge_ratio() -> float:
	if _jump_holding and _jump_hold > config.jump_charge_start:
		return clampf((_jump_hold - config.jump_charge_start) / (config.jump_charge_max - config.jump_charge_start), 0.0, 1.0)
	return 0.0


func _do_jump(power: float) -> void:
	_jump_buffer = 0.0
	_coyote = 0.0
	_buffered_power = -1.0
	velocity.y = config.jump_velocity * power
	AudioManager.play("jump", randf_range(0.9, 1.1) * (1.15 if power > 1.0 else 1.0), -6.0)
	VFX.burst("dust", global_position, Vector3.DOWN, 6 if power <= 1.0 else 14)
	if state == S.SLIDE:
		_exit_slide()


func _wish_dir() -> Vector3:
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var fwd := -head.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := head.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	return (right * iv.x + fwd * -iv.y).normalized() if iv.length() > 0.1 else Vector3.ZERO


func _cam_fwd_planar() -> Vector3:
	var fwd := -head.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length() > 0.05 else Vector3.FORWARD


# ------------------------------------------------------------------ ground / air

func _ground_move(delta: float, wish: Vector3) -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	if wish != Vector3.ZERO:
		hv += wish * config.ground_accel * delta
		var cap := maxf(config.max_ground_speed, hv.length() - config.ground_friction * 4.0 * delta)
		if hv.length() > cap:
			hv = hv.normalized() * cap
	else:
		hv = hv.move_toward(Vector3.ZERO, config.ground_friction * 6.0 * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if _jump_buffer > 0.0 and _buffered_power > 0.0:
		_do_jump(_buffered_power)
	_try_dash()


func _air_move(delta: float, wish: Vector3) -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	if wish != Vector3.ZERO:
		var cur := hv.dot(wish)
		var add := config.air_accel * delta
		if cur + add > config.max_air_speed and cur < config.max_air_speed:
			add = maxf(config.max_air_speed - cur, 0.0)
		hv += wish * add
	velocity.x = hv.x
	velocity.z = hv.z
	_try_dash()


# ------------------------------------------------------------------ slide

func _enter_slide() -> void:
	state = S.SLIDE
	_set_crouch(true)
	# Instant directional speed-up: along the camera, on the movement plane.
	var dir := _cam_fwd_planar()
	var hv := Vector3(velocity.x, 0, velocity.z)
	var sp := maxf(config.slide_speed, hv.length())
	velocity = dir * sp
	AudioManager.play("dash", randf_range(1.1, 1.3), -8.0)
	VFX.burst("dust", global_position + Vector3.DOWN * 0.7, Vector3.UP, 14)


func _slide_move(delta: float, wish: Vector3) -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv = hv.move_toward(Vector3.ZERO, config.slide_friction * delta)
	if wish != Vector3.ZERO:
		var along := hv.normalized().dot(wish) if hv.length() > 0.1 else 1.0
		hv += wish * config.slide_steer * delta * maxf(along, 0.2)
	velocity.x = hv.x
	velocity.z = hv.z
	_slide_dust_t -= delta
	if _slide_dust_t <= 0.0 and hv.length() > 3.0:
		_slide_dust_t = 0.06
		var back := -hv.normalized()
		back.y = 0.5
		VFX.burst("dust", global_position + Vector3.DOWN * 0.7 + back * 0.4, back, 6)
	# Jump out of a slide: same release-charged jump as on the ground.
	if Input.is_action_just_released("jump") and _jump_buffer > 0.0 and is_on_floor():
		_do_jump(_jump_power_for_hold(_jump_hold))
	if Input.is_action_just_released("slide") or hv.length() < 8.0:
		_exit_slide()
		state = S.GROUND
	elif not is_on_floor():
		state = S.AIR
	if _jump_buffer > 0.0 and _buffered_power > 0.0:
		_do_jump(_buffered_power * 0.85)  # slide-hop keeps the speed
	_try_dash()
	if Input.is_action_just_pressed("attack"):
		weapon.slide_attack()


func _exit_slide() -> void:
	_set_crouch(false)


func _set_crouch(crouched: bool) -> void:
	_crouched = crouched
	var cap := collider.shape as CapsuleShape3D
	var target := _capsule_normal_height * (0.55 if crouched else 1.0)
	cap.height = target
	collider.position.y = target * 0.5 if crouched else 0.9


func _update_camera_height(delta: float) -> void:
	# Ctrl on ground halves the camera height while held.
	var target_y := 0.8 if (state == S.SLIDE or _crouched) else 1.6
	head.position.y = lerpf(head.position.y, target_y, 14.0 * delta)


# ------------------------------------------------------------------ wall slide

func _try_wallslide() -> bool:
	var n := Vector3.ZERO
	var side := 0.0
	# Probe in four horizontal directions; wall slide sticks to what it finds.
	var fwd := _cam_fwd_planar()
	var right := head.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	for d in [fwd, right, -right, -fwd]:
		var r := _wall_ray_dir(d)
		if not r.is_empty():
			var hit_n: Vector3 = r["normal"]
			if absf(hit_n.y) < 0.3:
				n = hit_n
				side = signf(right.dot(-hit_n))
				break
	if n == Vector3.ZERO:
		return false
	state = S.WALLSLIDE
	_wall_normal = n
	_wallslide_time = 0.0
	_wallslide_side = side
	_diving = false
	# Ride along the wall in the camera's direction at full slide speed.
	var along := _project_along_wall(_cam_fwd_planar(), n)
	var sp := maxf(config.slide_speed, Vector3(velocity.x, 0, velocity.z).length())
	velocity = along * sp
	_dash_charges = mini(_dash_charges + 1, config.dash_charges)
	AudioManager.play("dash", randf_range(0.9, 1.1), -6.0)
	VFX.burst("dust", global_position - n * 0.5, n, 12)
	return true


func _project_along_wall(dir: Vector3, n: Vector3) -> Vector3:
	var d := dir - n * dir.dot(n)
	d.y = 0.0
	if d.length() < 0.1:
		d = n.cross(Vector3.UP)
	d = d.normalized()
	return d


func _wallslide_move(delta: float) -> void:
	_wallslide_time += delta
	# Lost the wall? Detach.
	var r := _wall_ray_dir(-_wall_normal)
	if r.is_empty() or _wallslide_time > config.wallrun_max_time:
		_detach_wall()
		return
	var hv := Vector3(velocity.x, 0, velocity.z)
	var along := _project_along_wall(hv.normalized() if hv.length() > 0.1 else _cam_fwd_planar(), _wall_normal)
	var sp := maxf(hv.dot(along), config.slide_speed * 0.6) - config.slide_friction * delta * 4.0
	if sp < 18.0 or is_on_floor():
		_detach_wall()
		return
	# Press into the wall (gravity-like pull) and ride.
	velocity = along * sp - _wall_normal * 3.0
	velocity.y = 0.0
	# Camera leans toward the wall, like gravity pulling you into it.
	wallrun_tilt = _wallslide_side * 0.4
	_slide_dust_t -= delta
	if _slide_dust_t <= 0.0:
		_slide_dust_t = 0.07
		VFX.burst("dust", global_position - _wall_normal * 0.6, _wall_normal, 5)
	_try_dash()
	# Dash off the wall: if aiming into the wall, blend the dash out of it.
	if _dash_time > 0.0 and _dash_dir.dot(-_wall_normal) > 0.2:
		_dash_dir = (_dash_dir + _wall_normal).normalized()
		_dash_vel = _dash_dir * maxf(_dash_vel.length(), config.dash_min_speed)
	if Input.is_action_just_released("slide"):
		_detach_wall()


func _walljump(power: float) -> void:
	# Straight out from the wall + up, like jumping off a floor.
	velocity = _wall_normal * config.walljump_push + Vector3.UP * config.walljump_up * power
	_detach_wall()
	_dash_charges = mini(_dash_charges + 1, config.dash_charges)
	_jump_buffer = 0.0
	_buffered_power = -1.0
	AudioManager.play("walljump", randf_range(0.9, 1.1))


func _detach_wall() -> void:
	if state == S.WALLSLIDE:
		state = S.AIR
	wallrun_tilt = 0.0


func _wall_ray_dir(dir: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.9
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 2.2, LAYER_WORLD, [get_rid()])
	return space.intersect_ray(q)


# ------------------------------------------------------------------ dash

func _try_dash() -> void:
	if Input.is_action_just_pressed("dash") and _dash_charges > 0 and not _diving:
		_dash_charges -= 1
		if _dash_recharge <= 0.0:
			_dash_recharge = config.dash_cooldown
		_dash_time = config.dash_duration
		_dash_dir = -head.global_transform.basis.z
		if _wish_dir() != Vector3.ZERO:
			var w := _wish_dir()
			_dash_dir = (_dash_dir * 0.7 + w * 0.3).normalized()
		# Deterministic: dash never stacks speed. Speed is the FULL 3D vector
		# magnitude (vertical included); at least dash_min_speed along the dash
		# vector, never reduced, never added to.
		var sp := maxf(velocity.length(), config.dash_min_speed)
		_dash_vel = _dash_dir * sp
		velocity = _dash_vel
		if state == S.SLIDE:
			_exit_slide()
			state = S.AIR
		AudioManager.play("dash", randf_range(0.9, 1.1))
		head.add_trauma(0.12)
		style.on_dash()
		VFX.burst("trail", global_position, -_dash_dir, 16)


func _dash_forces() -> void:
	if _dash_time > 0.0:
		_dash_time -= get_physics_process_delta_time()
		velocity = _dash_vel


# ------------------------------------------------------------------ misc systems

func _grapple_forces(delta: float) -> void:
	if Input.is_action_just_pressed("grapple") and not hook.active and _grapple_cooldown <= 0.0:
		if hook.try_fire(head.global_position, -head.global_transform.basis.z):
			_last_grapple_time = Time.get_ticks_msec() / 1000.0
			Game.notify_combat()
			style.on_grapple()
	if Input.is_action_just_released("grapple") and hook.active:
		hook.release()
		_grapple_cooldown = 0.3
	if hook.active:
		var to_point: Vector3 = hook.point - global_position
		var dist: float = to_point.length()
		var dir: Vector3 = to_point / dist
		velocity += dir * config.grapple_pull * delta
		var rope_len: float = hook.rope_length
		if dist > rope_len and dist > 0.1:
			var radial := velocity.dot(dir)
			if radial < 0.0:
				velocity -= dir * radial
			velocity += dir * config.grapple_pull * delta * 1.5


func _start_dive() -> void:
	_diving = true
	weapon.start_dive()


func _apply_gravity(delta: float) -> void:
	if state == S.WALLSLIDE:
		return
	if not is_on_floor() and _dash_time <= 0.0:
		if _diving:
			velocity.y -= 60.0 * delta
		else:
			velocity.y -= 26.0 * delta


func _update_state(_delta: float, _wish: Vector3, was_airborne: bool) -> void:
	if state == S.WALLSLIDE:
		return
	if is_on_floor():
		if state == S.AIR:
			if _jump_buffer > 0.0 and _buffered_power > 0.0:
				_do_jump(_buffered_power)
			if velocity.y < -14.0:
				AudioManager.play("land_hard", 1.0, -2.0)
				VFX.burst("dust", global_position, Vector3.UP, 26)
				head.add_trauma(0.25)
			elif was_airborne:
				AudioManager.play("land", randf_range(0.9, 1.1), -6.0)
				VFX.burst("dust", global_position, Vector3.UP, 10)
			state = S.GROUND
	elif state == S.GROUND:
		state = S.AIR
	if state != S.AIR:
		_diving = false


func _face_update(_delta: float) -> void:
	pass


func _update_sounds() -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	var sp := hv.length()
	var sliding := state == S.SLIDE or state == S.WALLSLIDE
	# Wind: rises with speed, pitch climbs, slow gusts keep it alive.
	_wind_gust_t -= get_physics_process_delta_time()
	if _wind_gust_t <= 0.0:
		_wind_gust_t = randf_range(0.4, 1.3)
		_wind_gust = randf_range(0.65, 1.35)
	var w := clampf((sp - 12.0) / 65.0, 0.0, 1.0) * _wind_gust
	if _diving:
		w = maxf(w, 1.0)
	var w_db := maxf(linear_to_db(clampf(w, 0.001, 1.0) * 0.95), -60.0)
	_wind_snd.volume_db = lerpf(_wind_snd.volume_db, w_db, 6.0 * get_physics_process_delta_time())
	_wind_snd.pitch_scale = clampf(0.8 + sp / 110.0, 0.8, 1.7)
	var s_db := -60.0 if not sliding else maxf(linear_to_db(clampf(sp / 60.0, 0.0, 1.0) * 0.9), -60.0)
	_slide_snd.volume_db = lerpf(_slide_snd.volume_db, s_db, 10.0 * get_physics_process_delta_time())


## While charging a jump the world holds its breath: Music and Ambient dim
## proportionally to the charge, then spring back on release.
var _audio_dim := 1.0

func _update_audio_dim(delta: float) -> void:
	var target := 1.0 - 0.65 * jump_charge_ratio()
	_audio_dim = lerpf(_audio_dim, target, 10.0 * delta)
	for bus in ["Music", "Ambient"]:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		var base: float = Settings.volumes[bus]
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(base * _audio_dim, 0.0001)))


func _update_regen(delta: float) -> void:
	_regen_delay -= delta
	if _regen_delay <= 0.0 and _hp < _max_hp:
		_hp = minf(_hp + 22.0 * delta, _max_hp)


func take_damage(amount: float, from_pos: Vector3) -> void:
	if dead:
		return
	_hp -= amount
	_regen_delay = 4.5
	last_hurt_at = Time.get_ticks_msec() / 1000.0
	AudioManager.play("hit", randf_range(0.8, 0.95), -2.0)
	head.add_trauma(0.4)
	Game.hit_taken.emit()
	VFX.screen_hit(clampf(amount / 40.0, 0.3, 0.8))
	var kb := global_position - from_pos
	kb.y = 0.0
	if kb.length() > 0.1:
		velocity += kb.normalized() * amount * 0.35
	if _hp <= 0.0:
		die()


func die() -> void:
	dead = true
	_hp = 0.0
	_slide_snd.volume_db = -60.0
	_wind_snd.volume_db = -60.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.play("stinger")
	Game.on_player_death()


func heal_full() -> void:
	_hp = _max_hp


func hp_ratio() -> float:
	return _hp / _max_hp


func dash_charge_count() -> int:
	return _dash_charges


func dash_charges_max() -> int:
	return config.dash_charges


func is_grappling() -> bool:
	return hook.active


func current_speed() -> float:
	return velocity.length()


## Ram into wolves at speed: full-vector momentum smashes them on contact.
var _slam_cd := {}

func _body_slam() -> void:
	var sp := velocity.length()
	if sp < 28.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for i in get_slide_collision_count():
		var other: Object = get_slide_collision(i).get_collider()
		if other == null or not other.has_method("take_hit"):
			continue
		if _slam_cd.has(other) and now - _slam_cd[other] < 0.4:
			continue
		_slam_cd[other] = now
		var dir := velocity.normalized()
		other.take_hit(sp * 1.4, dir, "slam")
		head.add_trauma(0.3)
		AudioManager.play_at("heavy_hit", global_position, randf_range(0.9, 1.1))
		VFX.burst("chips", get_slide_collision(i).get_position(), dir, 12)
		Game.notify_combat()
		if _slam_cd.size() > 16:
			_slam_cd.clear()


func time_since_grapple() -> float:
	return Time.get_ticks_msec() / 1000.0 - _last_grapple_time


func is_airborne() -> bool:
	return not is_on_floor()
