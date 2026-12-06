extends CharacterBody3D
## Base FSM for wolf enemies: idle, patrol, detect, chase, attack, recover,
## stagger, knockback, dead. Subclasses tune behaviour.

enum FSM { IDLE, PATROL, DETECT, CHASE, ATTACK, RECOVER, STAGGER, KNOCKBACK, DEAD }

const StatsRes := preload("res://scripts/enemies/EnemyStats.gd")
const WolfModelScript := preload("res://scripts/enemies/WolfModel.gd")
const LAYER_WORLD := 1
const LAYER_ENEMY := 4

var stats = StatsRes.new()
var state: int = FSM.IDLE
var dead := false
var hp: float = 100.0
var model
var nav: NavigationAgent3D
var player: Node3D

var _state_time := 0.0
var _attack_cooldown := 0.0
var _repath_timer := 0.0
var _patrol_target := Vector3.ZERO
var _stagger_accum := 0.0
var _knockback_vel := Vector3.ZERO
var _detect_timer := 0.0
var _strafe_sign := 1.0
var _strike_done := false
var _death_time := 0.0


func _ready() -> void:
	collision_layer = LAYER_ENEMY
	collision_mask = LAYER_WORLD | LAYER_ENEMY | 2
	hp = stats.max_hp
	_setup_model()
	_setup_nav()
	_setup_hiss()
	_strafe_sign = 1.0 if randf() > 0.5 else -1.0
	_patrol_target = global_position
	Game.register_enemy(self)


## Quiet high-frequency stereo static emanating from the entity — its
## "wrong signal" presence, audible only up close.
func _setup_hiss() -> void:
	var hiss = AudioManager.make_hiss_player()
	hiss.pitch_scale = randf_range(0.92, 1.08)
	add_child(hiss)
	hiss.position.y = 2.8 * stats.size
	hiss.play(randf_range(0.0, 1.5))


func _setup_model() -> void:
	model = WolfModelScript.new()
	add_child(model)
	_build_body()
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.3 * stats.size
	cap.height = 5.6 * stats.size
	col.shape = cap
	col.position.y = 2.8 * stats.size
	add_child(col)


func _build_body() -> void:
	pass  # subclasses


func _setup_nav() -> void:
	nav = NavigationAgent3D.new()
	nav.radius = 0.6
	nav.height = 2.0
	nav.path_desired_distance = 0.8
	nav.target_desired_distance = 1.0
	add_child(nav)


func _physics_process(delta: float) -> void:
	if player == null or dead:
		if dead:
			_death_update(delta)
		return
	_state_time += delta
	_attack_cooldown -= delta
	_repath_timer -= delta
	model.head_target = player.global_position + Vector3.UP * 1.2

	match state:
		FSM.IDLE:
			if _can_see_player():
				_set_state(FSM.DETECT)
			else:
				_set_state(FSM.PATROL)
		FSM.PATROL:
			_patrol(delta)
			if _can_see_player():
				_set_state(FSM.DETECT)
		FSM.DETECT:
			# Alert pause + growl, then chase.
			model.set_attack_pose(_state_time * 0.8)
			if _state_time > 0.4:
				model.set_attack_pose(0.0)
				_set_state(FSM.CHASE)
		FSM.CHASE:
			_chase(delta)
		FSM.ATTACK:
			_attack_update(delta)
		FSM.RECOVER:
			velocity.x = move_toward(velocity.x, 0, delta * 10)
			velocity.z = move_toward(velocity.z, 0, delta * 10)
			model.set_attack_pose(maxf(model.attack_pose - delta * 3.0, 0.0))
			if _state_time > stats.recover_time:
				model.set_attack_pose(0.0)
				_set_state(FSM.CHASE)
		FSM.STAGGER:
			velocity.x = move_toward(velocity.x, 0, delta * 8)
			velocity.z = move_toward(velocity.z, 0, delta * 8)
			model.stagger_lean = 0.5
			if _state_time > stats.stagger_time:
				model.stagger_lean = 0.0
				_set_state(FSM.CHASE)
		FSM.KNOCKBACK:
			velocity = _knockback_vel
			_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, delta * 14.0)
			if _state_time > 0.35 or _knockback_vel.length() < 1.0:
				_set_state(FSM.STAGGER if _stagger_accum >= 2 else FSM.CHASE)
				_stagger_accum = 0

	if not is_on_floor():
		velocity.y -= 26.0 * delta
	move_and_slide()
	# Face movement or player.
	_face_direction(delta)
	model.animate(delta, Vector3(velocity.x, 0, velocity.z).length(), stats.speed, state == FSM.ATTACK)


func _set_state(s: int) -> void:
	state = s
	_state_time = 0.0


func _patrol(delta: float) -> void:
	if global_position.distance_to(_patrol_target) < 1.5:
		_patrol_target = global_position + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8))
	_move_towards(_patrol_target, stats.speed * 0.4, delta)


func _chase(delta: float) -> void:
	if not _can_see_player() and _state_time > 5.0:
		_set_state(FSM.PATROL)
		return
	_behaviour_chase(delta)


func _behaviour_chase(delta: float) -> void:
	_move_towards(player.global_position, stats.speed, delta)
	if _in_attack_range() and _attack_cooldown <= 0.0:
		_begin_attack()


## Overridable: called during ATTACK state each frame.
func _attack_update(delta: float) -> void:
	# Generic: windup -> strike -> recover.
	var t: float = _state_time / stats.windup
	model.set_attack_pose(t)
	velocity.x = move_toward(velocity.x, 0, delta * 8)
	velocity.z = move_toward(velocity.z, 0, delta * 8)
	if _state_time >= stats.windup and _state_time < stats.windup + 0.1 and not _strike_done:
		_strike_done = true
		_strike()
	if _state_time > stats.windup + 0.15:
		_set_state(FSM.RECOVER)


func _strike() -> void:
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0
	if to_p.length() < stats.attack_range * 1.3:
		player.take_damage(stats.damage, global_position)
	AudioManager.play_at("whoosh", global_position, 0.8)


func _begin_attack() -> void:
	_strike_done = false
	_set_state(FSM.ATTACK)
	_attack_cooldown = stats.attack_cooldown
	AudioManager.play_at("growl", global_position, randf_range(0.9, 1.2), -2.0)


func _in_attack_range() -> bool:
	var to_p: Vector3 = player.global_position - global_position
	to_p.y *= 0.5
	return to_p.length() < stats.attack_range


func _can_see_player() -> bool:
	var to_p: Vector3 = player.global_position - global_position
	var dist := to_p.length()
	if dist > stats.detect_radius:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 2.5 * stats.size,
		player.global_position + Vector3.UP * 1.0,
		LAYER_WORLD, [get_rid()])
	return space.intersect_ray(q).is_empty()


func _move_towards(target: Vector3, speed: float, delta: float) -> void:
	var goal := target
	# Pathfind when a navmesh exists, otherwise steer directly.
	if _repath_timer <= 0.0:
		_repath_timer = 0.25
		nav.target_position = target
	var next := nav.get_next_path_position()
	if next.distance_to(nav.target_position) > 0.1 or nav.is_navigation_finished():
		goal = target
	else:
		goal = next
	var dir := goal - global_position
	dir.y = 0
	if dir.length() > 0.1:
		dir = dir.normalized()
		velocity.x = move_toward(velocity.x, dir.x * speed, stats.accel * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, stats.accel * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, stats.accel * delta)
		velocity.z = move_toward(velocity.z, 0, stats.accel * delta)


func _face_direction(delta: float) -> void:
	var look: Vector3
	if state == FSM.ATTACK or state == FSM.RECOVER or state == FSM.DETECT:
		look = player.global_position - global_position
	else:
		look = Vector3(velocity.x, 0, velocity.z)
		if look.length() < 0.5:
			look = player.global_position - global_position
	look.y = 0
	if look.length() > 0.1:
		var target_yaw := atan2(look.x, look.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 8.0 * delta)


func take_hit(damage: float, dir: Vector3, move_id: String) -> void:
	if dead:
		return
	hp -= damage
	model.flash()
	AudioManager.play_at("hit", global_position, randf_range(0.9, 1.2), -6.0)
	Game.notify_combat()
	_stagger_accum += 1.0
	if hp <= 0.0:
		_die(dir)
		return
	# Brutes resist stagger from light hits (subclasses may override _stagger_resist).
	if _stagger_resist(damage):
		# Just a flinch: brief speed loss.
		velocity -= dir * 3.0
		return
	if damage >= 60.0:
		_knockback_vel = dir * 14.0 + Vector3.UP * 4.0
		_set_state(FSM.KNOCKBACK)
	else:
		_knockback_vel = dir * 6.0
		_set_state(FSM.KNOCKBACK)


func _stagger_resist(damage: float) -> bool:
	return false


func _die(dir: Vector3) -> void:
	dead = true
	_set_state(FSM.DEAD)
	model.set_dead()
	_knockback_vel = dir * 8.0 + Vector3.UP * 5.0
	velocity = _knockback_vel
	collision_layer = 0
	collision_mask = LAYER_WORLD
	AudioManager.play_at("howl", global_position, randf_range(0.85, 1.1), -4.0)
	VFX.burst("blood", global_position + Vector3.UP * 1.2, dir, 18)
	VFX.burst("dust", global_position, Vector3.UP, 12)
	Game.on_enemy_killed(self)
	_death_time = 0.0


func _death_update(delta: float) -> void:
	_death_time += delta
	velocity.y -= 26.0 * delta
	velocity.x = _knockback_vel.x
	velocity.z = _knockback_vel.z
	move_and_slide()
	# Collapse over, then sink and free.
	var t := clampf(_death_time / 0.6, 0.0, 1.0)
	model.rotation.x = t * PI * 0.45
	model.position.y = -t * 0.4
	if _death_time > 2.5:
		model.position.y -= delta * 0.8
	if _death_time > 4.5:
		queue_free()
