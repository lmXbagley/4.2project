extends Node
## Game: global state — player ref, enemies, combat intensity, flow signals.

signal player_died
signal enemies_changed(alive: int)
signal wave_started(number: int)
signal area_cleared
signal screen_flash(strength: float)
signal hit_taken

var player: Node3D = null
var alive_enemies: Array = []
var level_time: float = 0.0
var running: bool = false
var wave: int = 0

# 0 = calm, 1 = full combat. Drives music crossfade.
var combat_intensity: float = 0.0
var _last_combat_time: float = -10.0


func _process(delta: float) -> void:
	if running and player != null and not get_tree().paused:
		level_time += delta
	var now := Time.get_ticks_msec() / 1000.0
	var target := 0.0
	if now - _last_combat_time < 3.0:
		target = 1.0
	# Aggressive music kicks in when enemies are actually nearby.
	if running and player != null:
		for e in alive_enemies:
			if is_instance_valid(e) and e.global_position.distance_to(player.global_position) < 28.0:
				_last_combat_time = now
				target = 1.0
				break
	combat_intensity = move_toward(combat_intensity, target, delta * (1.5 if target > combat_intensity else 0.25))


func notify_combat() -> void:
	_last_combat_time = Time.get_ticks_msec() / 1000.0


func register_player(p: Node3D) -> void:
	player = p
	running = true
	level_time = 0.0


func register_enemy(e: Node) -> void:
	if e not in alive_enemies:
		alive_enemies.append(e)
	enemies_changed.emit(alive_enemies.size())


func on_enemy_killed(e: Node) -> void:
	alive_enemies.erase(e)
	notify_combat()
	enemies_changed.emit(alive_enemies.size())
	if alive_enemies.is_empty():
		area_cleared.emit()


func on_player_death() -> void:
	running = false
	player_died.emit()


func reset() -> void:
	alive_enemies.clear()
	level_time = 0.0
	wave = 0
	combat_intensity = 0.0
	running = false
