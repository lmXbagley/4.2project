extends Node
## Settings: input map, user settings, persistence.

var mouse_sensitivity: float = 0.0025
var fov: float = 95.0
var volumes := {"Music": 0.8, "SFX": 0.9, "Ambient": 0.7, "UI": 0.8}
var invert_y: bool = false

const SAVE_PATH := "user://settings.cfg"


func _enter_tree() -> void:
	_setup_input_map()
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	mouse_sensitivity = cfg.get_value("input", "sensitivity", mouse_sensitivity)
	invert_y = cfg.get_value("input", "invert_y", invert_y)
	fov = cfg.get_value("camera", "fov", fov)
	for bus in volumes.keys():
		volumes[bus] = cfg.get_value("audio", bus, volumes[bus])


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("input", "sensitivity", mouse_sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("camera", "fov", fov)
	for bus in volumes.keys():
		cfg.set_value("audio", bus, volumes[bus])
	cfg.save(SAVE_PATH)


func apply_audio_volumes() -> void:
	for bus in volumes.keys():
		var idx := AudioServer.get_bus_index(bus)
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volumes[bus], 0.0001)))
			AudioServer.set_bus_mute(idx, volumes[bus] <= 0.001)


func _setup_input_map() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_back", KEY_S)
	_add_key("move_left", KEY_A)
	_add_key("move_right", KEY_D)
	_add_key("jump", KEY_SPACE)
	_add_key("dash", KEY_SHIFT)
	_add_key("slide", KEY_CTRL)
	_add_key("grapple", KEY_E)
	_add_key("restart", KEY_R)
	_add_mouse("attack", MOUSE_BUTTON_LEFT)
	_add_mouse("alt_attack", MOUSE_BUTTON_RIGHT)


func _add_key(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _add_mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
