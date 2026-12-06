extends "res://scripts/enemies/WolfBase.gd"
## Stalker: mobile ranged-closer. Repositions vertically, pounces from height,
## retreats after striking. Forces the player to keep moving.

enum Phase { REPOSITION, CLOSE_IN, POUNCE, RETREAT }

var _phase: int = Phase.CLOSE_IN
var _pounce_target := Vector3.ZERO
var _retreat_dir := Vector3.ZERO


func _init() -> void:
	stats = StatsRes.new()
	stats.max_hp = 70.0
	stats.speed = 8.0
	stats.accel = 34.0
	stats.damage = 14.0
	stats.attack_range = 5.0
	stats.attack_cooldown = 1.8
	stats.windup = 0.5
	stats.recover_time = 0.35
	stats.detect_radius = 42.0
	stats.size = 0.85
	stats.fur_color = Color(0.24, 0.24, 0.27)
	stats.accent_color = Color(0.55, 0.15, 0.2)
	stats.eye_color = Color(0.4, 1.0, 0.9)


func _build_body() -> void:
	model.build(stats.fur_color, stats.accent_color, stats.size, stats.eye_color, "robot")
	model.scale_factor = stats.size


func _behaviour_chase(delta: float) -> void:
	var to_p: Vector3 = player.global_position - global_position
	var dist := to_p.length()
	match _phase:
		Phase.REPOSITION:
			# Leap to a new vantage point near the player.
			if is_on_floor():
				_pounce_target = player.global_position + Vector3(randf_range(-6, 6), randf_range(2, 6), randf_range(-6, 6))
				var jump := _pounce_target - global_position
				velocity = Vector3(jump.x, 0, jump.z).normalized() * 10.0 + Vector3.UP * 13.0
			if is_on_floor() and _state_time > 1.2:
				_phase = Phase.CLOSE_IN
				_set_state(FSM.CHASE)
				_state_time = 0.0
		Phase.CLOSE_IN:
			_move_towards(player.global_position, stats.speed, delta)
			var want_attack := dist < 9.0 and _attack_cooldown <= 0.0
			if want_attack:
				_phase = Phase.POUNCE
				_begin_attack()
				_pounce_target = player.global_position
			elif dist < 6.0 and randf() < delta * 0.5:
				_phase = Phase.REPOSITION
				_state_time = 0.0
		Phase.POUNCE:
			pass  # handled by _attack_update
		Phase.RETREAT:
			velocity.x = _retreat_dir.x * stats.speed * 1.2
			velocity.z = _retreat_dir.z * stats.speed * 1.2
			if _state_time > 0.9:
				_phase = Phase.CLOSE_IN if randf() > 0.4 else Phase.REPOSITION
				_state_time = 0.0


func _attack_update(delta: float) -> void:
	# Pounce: brief crouch, then leap at the player's position.
	if _state_time < stats.windup:
		model.set_attack_pose(_state_time / stats.windup * 0.8)
		velocity.x = move_toward(velocity.x, 0, delta * 20)
		velocity.z = move_toward(velocity.z, 0, delta * 20)
	elif _state_time < stats.windup + 0.05:
		var leap := _pounce_target - global_position
		leap.y = 0
		velocity = leap.normalized() * 16.0 + Vector3.UP * 9.0
		AudioManager.play_at("growl", global_position, 1.3)
	elif not is_on_floor() and _state_time < stats.windup + 2.0:
		model.set_attack_pose(0.7)
		if not _strike_done:
			_strike_done = true
			_strike()
	else:
		model.set_attack_pose(0.0)
		_attack_cooldown = stats.attack_cooldown
		_set_state(FSM.RECOVER)
		_phase = Phase.RETREAT
		_state_time = 0.0
		var away: Vector3 = global_position - player.global_position
		away.y = 0
		_retreat_dir = away.normalized() if away.length() > 0.1 else Vector3.FORWARD


func _strike() -> void:
	var to_p: Vector3 = Game.player.global_position - global_position
	if to_p.length() < stats.attack_range * 1.6:
		Game.player.take_damage(stats.damage, global_position)
		AudioManager.play_at("whoosh", global_position, 1.1)
