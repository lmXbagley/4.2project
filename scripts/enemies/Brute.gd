extends "res://scripts/enemies/WolfBase.gd"
## Brute: huge, slow, heavy telegraphed slam that overlaps space.

var _slam_dir := Vector3.ZERO


func _init() -> void:
	stats = StatsRes.new()
	stats.max_hp = 260.0
	stats.speed = 4.2
	stats.accel = 14.0
	stats.damage = 24.0
	stats.attack_range = 6.4
	stats.attack_cooldown = 2.6
	stats.windup = 0.9
	stats.recover_time = 0.9
	stats.stagger_time = 0.35
	stats.detect_radius = 32.0
	stats.size = 1.55
	stats.fur_color = Color(0.32, 0.3, 0.28)
	stats.accent_color = Color(0.45, 0.2, 0.12)
	stats.eye_color = Color(1.0, 0.15, 0.05)


func _build_body() -> void:
	model.build(stats.fur_color, stats.accent_color, stats.size, stats.eye_color, "monster")
	model.scale_factor = stats.size


func _behaviour_chase(delta: float) -> void:
	_move_towards(player.global_position, stats.speed, delta)
	if _in_attack_range() and _attack_cooldown <= 0.0:
		_begin_attack()
		AudioManager.play_at("brute_roar", global_position, randf_range(0.9, 1.1))


func _attack_update(delta: float) -> void:
	if _state_time < stats.windup:
		# Long, readable telegraph: rear up + glow.
		model.set_attack_pose(_state_time / stats.windup)
		velocity.x = 0
		velocity.z = 0
	elif _state_time < stats.windup + 0.18:
		model.set_attack_pose(1.0)
		var d: Vector3 = player.global_position - global_position
		d.y = 0
		velocity = d.normalized() * 10.0
		if _state_time - get_physics_process_delta_time() < stats.windup:
			# Strike moment: AoE slam.
			_slam()
	else:
		_set_state(FSM.RECOVER)


func _slam() -> void:
	AudioManager.play_at("slam", global_position)
	VFX.shockwave(global_position, 5.0, Color(1.0, 0.4, 0.2))
	VFX.burst("chips", global_position, Vector3.UP, 26)
	VFX.burst("dust", global_position, Vector3.UP, 26)
	var to_p: Vector3 = Game.player.global_position - global_position
	to_p.y = 0
	if to_p.length() < stats.attack_range * 1.8:
		Game.player.take_damage(stats.damage, global_position)
	if Game.player.has_node("Head"):
		Game.player.get_node("Head").add_trauma(0.5)


func _stagger_resist(damage: float) -> bool:
	return damage < 55.0
