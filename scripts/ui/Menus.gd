extends CanvasLayer
## Menus: main menu, settings, pause, death screen. Built in code.

signal start_requested

var dim: ColorRect
var settings_box: VBoxContainer
var pause_box: VBoxContainer
var death_label: Label

var in_game := false


func _ready() -> void:
	layer = 20
	# Keep menus alive while the tree is paused, or pause buttons are dead.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	dim = ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	_build_menu_panel(root)

	_button(_menu_box, "ENTER THE STRUCTURE", func(): start_requested.emit())
	_button(_menu_box, "SETTINGS", func():
		_settings_return = _menu_box
		_swap(_menu_box, settings_box))
	_button(_menu_box, "QUIT", func(): get_tree().quit())

	settings_box = _menu_box_center(root, "SETTINGS")
	_slider(settings_box, "Mouse Sensitivity", 0.0005, 0.008, Settings.mouse_sensitivity,
		func(v: float): Settings.mouse_sensitivity = v)
	_check(settings_box, "Invert Y", Settings.invert_y, func(v: bool): Settings.invert_y = v)
	_slider(settings_box, "Field of View", 70.0, 120.0, Settings.fov,
		func(v: float):
			Settings.fov = v
			if Game.player and Game.player.has_node("Head"):
				Game.player.get_node("Head").set_base_fov(v))
	for bus in ["Music", "SFX", "Ambient", "UI"]:
		_slider(settings_box, bus + " Volume", 0.0, 1.0, Settings.volumes[bus],
			func(v: float):
				Settings.volumes[bus] = v
				Settings.apply_audio_volumes())
	_button(settings_box, "BACK", func():
		Settings.save_settings()
		_swap(settings_box, _settings_return if _settings_return else _menu_box))
	settings_box.visible = false

	pause_box = _menu_box_center(root, "PAUSED")
	_button(pause_box, "RESUME", func(): set_paused(false))
	_button(pause_box, "RESTART", func():
		set_paused(false)
		get_tree().reload_current_scene())
	_button(pause_box, "SETTINGS", func():
		_settings_return = pause_box
		_swap(pause_box, settings_box))
	_button(pause_box, "MAIN MENU", func():
		set_paused(false)
		get_tree().reload_current_scene())
	_button(pause_box, "QUIT", func(): get_tree().quit())
	pause_box.visible = false

	death_label = Label.new()
	death_label.text = "PROTOCOL FAILED\n\nPRESS R TO RESTART"
	death_label.add_theme_font_size_override("font_size", 64)
	death_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.15))
	death_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	death_label.add_theme_constant_override("outline_size", 10)
	death_label.set_anchors_preset(Control.PRESET_CENTER)
	death_label.position = Vector2(-330, -100)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.visible = false
	root.add_child(death_label)


func _menu_box_center(root: Control, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-180, -220)
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 14)
	root.add_child(box)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 44 if title.count("\n") > 0 else 36)
	t.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 20)
	box.add_child(sp)
	return box


var _menu_box: VBoxContainer
var _menu_panel: Panel
var _settings_return: Control

func _button(parent: Control, text: String, action: Callable) -> void:
	var b := Button.new()
	_style_button(b)
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.7, 0.3))
	b.flat = true
	b.mouse_entered.connect(func(): AudioManager.play_ui("ui_hover"))
	b.pressed.connect(func():
		AudioManager.play_ui("ui_click")
		action.call())
	parent.add_child(b)


func _slider(parent: Control, label: String, minv: float, maxv: float, val: float, on_change: Callable) -> void:
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 18)
	parent.add_child(l)
	var s := HSlider.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = (maxv - minv) / 100.0
	s.value = val
	s.custom_minimum_size = Vector2(360, 20)
	s.value_changed.connect(on_change)
	parent.add_child(s)


func _check(parent: Control, label: String, val: bool, on_change: Callable) -> void:
	var c := CheckBox.new()
	c.text = label
	c.button_pressed = val
	c.add_theme_font_size_override("font_size", 18)
	c.toggled.connect(on_change)
	parent.add_child(c)


func _swap(from_box: Control, to_box: Control) -> void:
	from_box.visible = false
	to_box.visible = true


func _build_menu_panel(root: Control) -> void:
	# Translucent left column over the live 3D map.
	var panel := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.035, 0.05, 0.55)
	sb.border_width_right = 2
	sb.border_color = Color(0.85, 0.5, 0.1, 0.6)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.custom_minimum_size = Vector2(420, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	_menu_panel = panel

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.position = Vector2(50, -170)
	box.custom_minimum_size = Vector2(330, 0)
	box.add_theme_constant_override("separation", 12)
	root.add_child(box)
	_menu_box = box

	var t1 := Label.new()
	t1.text = "FOUNDATION"
	t1.add_theme_font_size_override("font_size", 52)
	t1.add_theme_color_override("font_color", Color(0.92, 0.9, 0.86))
	t1.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	t1.add_theme_constant_override("outline_size", 10)
	box.add_child(t1)
	var t2 := Label.new()
	t2.text = "DESCENT PROTOCOL"
	t2.add_theme_font_size_override("font_size", 22)
	t2.add_theme_color_override("font_color", Color(0.9, 0.55, 0.15))
	t2.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	t2.add_theme_constant_override("outline_size", 6)
	box.add_child(t2)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 26)
	box.add_child(sp)


func _style_button(b: Button) -> void:
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(1, 1, 1, 0.04)
	normal.set_content_margin_all(10)
	normal.set_content_margin_all(10)
	b.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.9, 0.5, 0.1, 0.25)
	hover.set_content_margin_all(10)
	b.add_theme_stylebox_override("hover", hover)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.9, 0.5, 0.1, 0.35)
	focus.border_width_left = 4
	focus.border_color = Color(1.0, 0.65, 0.2)
	focus.set_content_margin_all(10)
	b.add_theme_stylebox_override("focus", focus)


func set_paused(p: bool) -> void:
	get_tree().paused = p
	pause_box.visible = p
	settings_box.visible = false
	dim.visible = p
	dim.color.a = 0.85
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED


func show_death() -> void:
	death_label.visible = true
	dim.visible = true
	dim.color.a = 0.8


func show_main_menu() -> void:
	dim.visible = true
	dim.color.a = 0.35
	_menu_box.visible = true
	_menu_panel.visible = true
	if _menu_box.get_child_count() > 3:
		var b: Button = _menu_box.get_child(3)
		b.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func hide_all() -> void:
	dim.visible = false
	_menu_box.visible = false
	_menu_panel.visible = false
	settings_box.visible = false
	pause_box.visible = false
	death_label.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and in_game:
		set_paused(not get_tree().paused)
