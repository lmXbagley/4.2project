extends Node
## StyleRank: style meter, rank letters, combo tracking.

signal style_changed(rank: String, meter: float, combo: int)
signal rank_up(rank: String)

const RANKS := ["D", "C", "B", "A", "S", "SS", "ULTRA"]
const THRESHOLDS := [0.0, 120.0, 280.0, 480.0, 720.0, 980.0, 1300.0]
const DECAY_DELAY := 1.1
const DECAY_RATE := 85.0

var meter := 0.0
var combo := 0
var _decay_timer := 0.0
var _recent_moves: Array = []
var _rank_idx := 0
var _air_time := 0.0


func _process(delta: float) -> void:
	var player: Node = Game.player
	if player != null:
		if player.is_airborne():
			_air_time += delta
			meter += 8.0 * delta  # reward staying airborne
		else:
			if _air_time > 1.0:
				add_meter(_air_time * 18.0)
			_air_time = 0.0
	_decay_timer += delta
	if _decay_timer > DECAY_DELAY and meter > 0.0:
		meter = maxf(meter - DECAY_RATE * delta * (1.0 + float(_rank_idx) * 0.25), 0.0)
		_update_rank()
	style_changed.emit(rank_name(), meter, combo)


func add_hit(attack: AttackData, killed: bool) -> void:
	_decay_timer = 0.0
	var pts := attack.style_points
	# Variety: repeating the same move pays less.
	var repeats := _recent_moves.count(attack.move_id)
	pts *= maxf(1.0 - repeats * 0.35, 0.15)
	_recent_moves.append(attack.move_id)
	if _recent_moves.size() > 6:
		_recent_moves.pop_front()
	if killed:
		combo += 1
		pts += 30.0
	add_meter(pts)


func add_meter(pts: float) -> void:
	meter += pts
	_decay_timer = 0.0
	_update_rank()


func on_player_hurt() -> void:
	combo = 0
	meter *= 0.6
	_update_rank()


func on_grapple() -> void:
	add_meter(25.0)


func on_dash() -> void:
	add_meter(10.0)


func rank_name() -> String:
	return RANKS[_rank_idx]


func _update_rank() -> void:
	var idx := 0
	for i in THRESHOLDS.size():
		if meter >= THRESHOLDS[i]:
			idx = i
	if idx > _rank_idx:
		AudioManager.play("rank_up", 1.0, -4.0)
		rank_up.emit(RANKS[idx])
	_rank_idx = idx


func reset() -> void:
	meter = 0.0
	combo = 0
	_rank_idx = 0
	_recent_moves.clear()
