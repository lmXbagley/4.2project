extends Node3D
## PlayerCamera: free look, FOV kick, roll tilt, trauma-based shake.

var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var _target_roll := 0.0
var _trauma := 0.0
var _base_fov: float = 95.0
var _fov_kick := 0.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_base_fov = Settings.fov
	camera.fov = _base_fov


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s: float = Settings.mouse_sensitivity
		yaw -= event.relative.x * s
		pitch -= event.relative.y * s * (-1.0 if Settings.invert_y else 1.0)
		# Full free look: no pitch clamp at all.


func _process(delta: float) -> void:
	# Wrap pitch beyond +/-90 without gimbal flip: use full sphere orientation.
	var q := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch)
	transform.basis = Basis(q)
	# Camera roll: strafe + wallrun lean.
	var strafe := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var wall_tilt: float = get_parent().wallrun_tilt if "wallrun_tilt" in get_parent() else 0.0
	_target_roll = -strafe * 0.022 + wall_tilt
	roll = lerpf(roll, _target_roll, 8.0 * delta)
	# Trauma shake (decays, square of trauma for punch).
	_trauma = maxf(_trauma - delta * 1.6, 0.0)
	var shake := _trauma * _trauma
	var t := Time.get_ticks_msec() / 1000.0
	var off := Vector3(
		noise_sin(t * 31.0) * shake * 0.35,
		noise_sin(t * 37.0 + 4.0) * shake * 0.35,
		0.0)
	camera.position = off
	camera.rotation = Vector3(0, 0, roll + noise_sin(t * 41.0 + 9.0) * shake * 0.05)
	# FOV kick by speed, plus a living pulse and wobble that grow with speed.
	var speed: float = get_parent().velocity.length() if "velocity" in get_parent() else 0.0
	var spd := clampf(speed / 90.0, 0.0, 1.0)
	var target_kick := clampf((speed - 13.0) / 22.0, 0.0, 1.0) * 18.0
	_fov_kick = lerpf(_fov_kick, target_kick, 6.0 * delta)
	var pulse := sin(t * (2.2 + spd * 3.0)) * spd * 2.2 + sin(t * 5.1 + 1.7) * spd * 0.8
	camera.fov = _base_fov + _fov_kick + pulse
	# Speed squirm: bob, sway and roll jitter scale with how fast you fly.
	off.y += sin(t * 9.0) * spd * 0.05
	off.x += noise_sin(t * 6.3 + 2.0) * spd * 0.03
	camera.position = off
	var wobble := noise_sin(t * 2.3) * spd * 0.018 + sin(t * 3.7) * spd * 0.008
	camera.rotation = Vector3(0, 0, roll + wobble + noise_sin(t * 41.0 + 9.0) * shake * 0.05)


func add_trauma(t: float) -> void:
	_trauma = clampf(_trauma + t, 0.0, 1.0)


func set_base_fov(f: float) -> void:
	_base_fov = f


func noise_sin(x: float) -> float:
	return sin(x) * 0.6 + sin(x * 2.17 + 1.3) * 0.4
