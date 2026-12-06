extends "res://scripts/enemies/WolfBase.gd"
## Hunter: fast flanker. Orbits the player, never stands still, quick lunges.

var _lunge_dir := Vector3.ZERO


func _init() -> void:
	stats = StatsRes.new()
	stats.max_hp = 90.0
	stats.speed = 9.5
	stats.accel = 40.0
	stats.damage = 10.0
	stats.attack_range = 4.6
	stats.attack_cooldown = 1.3
	stats.windup = 0.32
	stats.recover_time = 0.4
	stats.detect_radius = 36.0
	stats.size = 0.92
	stats.fur_color = Color(0.5, 0.44, 0.36)
	stats.accent_color = Color(0.75, 0.35, 0.12)
	stats.eye_color = Color(1.0, 0.5, 0.1)


func _build_body() -> void:
	model.build(stats.fur_color, stats.accent_color, stats.size, stats.eye_color, "human")
	model.scale_factor = stats.size


func _behaviour_chase(delta: float) -> void:
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0
	var dist := to_p.length()
	var dir := to_p.normalized()
	# Flank: approach on an arc, switch sides occasionally.
	if dist > 8.0:
		_move_towards(player.global_position, stats.speed, delta)
	else:
		var flank := dir.cross(Vector3.UP) * _strafe_sign
		_move_towards(player.global_position + flank * 4.0, stats.speed, delta)
		if randf() < delta * 0.4:
			_strafe_sign *= -1.0
	if _in_attack_range() and _attack_cooldown <= 0.0:
		_begin_attack()
	elif dist < 12.0 and dist > 4.0 and _attack_cooldown <= 0.0 and randf() < delta * 0.8:
		# Lunge from mid range.
		_lunge_dir = dir
		_begin_attack()
		stats.windup = 0.35


func _attack_update(delta: float) -> void:
	# Windup crouch, then explosive lunge forward.
	if _state_time < stats.windup:
		model.set_attack_pose(_state_time / stats.windup * 0.6)
		velocity.x = move_toward(velocity.x, -_face_dir().x * 3.0, stats.accel * delta)
		velocity.z = move_toward(velocity.z, -_face_dir().z * 3.0, stats.accel * delta)
	elif _state_time < stats.windup + 0.22:
		# Lunge.
		model.set_attack_pose(1.0)
		velocity.x = _lunge_dir.x * 18.0
		velocity.z = _lunge_dir.z * 18.0
		_strike()
	elif _state_time < stats.windup + 0.5:
		velocity.x = move_toward(velocity.x, 0, delta * 20)
		velocity.z = move_toward(velocity.z, 0, delta * 20)
	else:
		model.set_attack_pose(0.0)
		stats.windup = 0.32
		_set_state(FSM.RECOVER)


func _face_dir() -> Vector3:
	var d: Vector3 = player.global_position - global_position
	d.y = 0
	return d.normalized() if d.length() > 0.1 else -global_transform.basis.z


func _strike() -> void:
	if not _strike_done and _state_time < stats.windup + 0.22 and _state_time > stats.windup:
		_strike_done = true
		var to_p: Vector3 = player.global_position - global_position
		to_p.y = 0
		if to_p.length() < stats.attack_range * 1.4:
			player.take_damage(stats.damage, global_position)
			AudioManager.play_at("whoosh", global_position, 1.2)
