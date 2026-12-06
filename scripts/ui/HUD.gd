extends CanvasLayer
## HUD: style rank, combo, enemy counter, dash pips, grapple indicator, timer.

var rank_label: Label
var combo_label: Label
var enemy_label: Label
var timer_label: Label
var dash_pips: Array = []
var grapple_label: Label
var flash_rect: TextureRect
var charge_rect: TextureRect
var release_rect: TextureRect
var _last_charge := 0.0
var _vignette_tex: ImageTexture
var message_label: Label
var hp_bar: ColorRect
var speed_label: Label


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Style rank (big, right side).
	rank_label = _label(root, 110, Color(1.0, 0.85, 0.2))
	rank_label.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	rank_label.position = Vector2(-360, -60)
	# Combo.
	combo_label = _label(root, 38, Color(1, 1, 1, 0.95))
	combo_label.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	combo_label.position = Vector2(-330, 60)
	# Timer top center.
	timer_label = _label(root, 32, Color(1, 1, 1, 0.85))
	timer_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	timer_label.position = Vector2(-70, 14)
	# Enemies top right.
	enemy_label = _label(root, 30, Color(1.0, 0.62, 0.2))
	enemy_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	enemy_label.position = Vector2(-280, 14)
	# Dash pips: hard squares bottom left.
	for i in 3:
		var pip := ColorRect.new()
		pip.color = Color(0.55, 0.8, 1.0)
		pip.size = Vector2(20, 20)
		pip.position = Vector2(40 + i * 30, -64)
		pip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		root.add_child(pip)
		dash_pips.append(pip)
	var dash_tag := _label(root, 15, Color(1, 1, 1, 0.65))
	dash_tag.text = "DASH [SHIFT]"
	dash_tag.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	dash_tag.position = Vector2(40, -86)
	# Grapple indicator.
	grapple_label = _label(root, 17, Color(1.0, 0.78, 0.35))
	grapple_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grapple_label.position = Vector2(40, -116)
	# HP bar: chunky dark chip with a hard border.
	var hp_chip := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1, 1, 1, 0.35)
	hp_chip.add_theme_stylebox_override("panel", sb)
	hp_chip.position = Vector2(36, 34)
	hp_chip.size = Vector2(348, 26)
	hp_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_chip)
	var hp_back := ColorRect.new()
	hp_back.color = Color(0.35, 0.02, 0.02, 0.7)
	hp_back.size = Vector2(340, 20)
	hp_back.position = Vector2(40, 37)
	root.add_child(hp_back)
	hp_bar = ColorRect.new()
	hp_bar.color = Color(0.92, 0.3, 0.18)
	hp_bar.size = Vector2(340, 20)
	hp_bar.position = Vector2(40, 37)
	root.add_child(hp_bar)
	# Speed readout: big, pulses toward orange at speed.
	speed_label = _label(root, 30, Color(0.75, 0.92, 1.0, 0.9))
	speed_label.position = Vector2(40, 66)
	# Crosshair: hard square dot + ticks, no circles.
	var cc := Color(1, 1, 1, 0.85)
	var dot := ColorRect.new()
	dot.color = cc
	dot.size = Vector2(4, 4)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = Vector2(-2, -2)
	root.add_child(dot)
	for t in [[Vector2(-12, -1), Vector2(8, 2)], [Vector2(4, -1), Vector2(8, 2)],
			[Vector2(-1, -12), Vector2(2, 8)], [Vector2(-1, 4), Vector2(2, 8)]]:
		var tick := ColorRect.new()
		tick.color = cc
		tick.position = t[0]
		tick.size = t[1]
		tick.set_anchors_preset(Control.PRESET_CENTER)
		root.add_child(tick)
	# Vignette texture: transparent center, strong edges.
	_vignette_tex = _make_vignette()
	# Jump charge overlay: darkens with charge, lightens on release.
	charge_rect = _make_vignette_rect(Color(0, 0, 0))
	root.add_child(charge_rect)
	release_rect = _make_vignette_rect(Color(1, 1, 1))
	root.add_child(release_rect)
	# Damage / event flash.
	flash_rect = _make_vignette_rect(Color(0.8, 0.05, 0.03))
	root.add_child(flash_rect)
	# Center message ("AREA CLEARED", death).
	message_label = _label(root, 56, Color(1, 1, 1))
	message_label.set_anchors_preset(Control.PRESET_CENTER)
	message_label.position = Vector2(-260, -120)
	message_label.visible = false

	Game.screen_flash.connect(_flash)
	Game.enemies_changed.connect(func(n: int): enemy_label.text = "HOSTILES: %d" % n)
	Game.area_cleared.connect(func(): show_message("AREA CLEARED", 2.5))
	Game.wave_started.connect(func(n: int): show_message("WAVE %d" % n, 2.0))
	# HUD must never eat mouse input — crosshair pips would block camera look.
	_make_input_transparent(root)


func _make_vignette() -> ImageTexture:
	var sz := 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := (sz - 1) / 2.0
	for y in sz:
		for x in sz:
			var d := Vector2(x - c, y - c).length() / c  # 0 center .. ~1.41 corner
			var a := clampf((d - 0.55) / 0.6, 0.0, 1.0)
			a = pow(a, 1.3)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _make_vignette_rect(tint: Color) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _vignette_tex
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.modulate = Color(tint.r, tint.g, tint.b, 0)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _label(parent: Control, size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _process(_delta: float) -> void:
	var player: Node = Game.player
	if player == null:
		return
	if player.has_node("StyleRank"):
		var sr = player.get_node("StyleRank")
		rank_label.text = sr.rank_name()
		var colors := [Color(0.6, 0.6, 0.6), Color(0.7, 0.8, 0.7), Color(0.4, 0.9, 0.5),
			Color(0.4, 0.9, 0.9), Color(0.4, 0.6, 1.0), Color(0.9, 0.4, 1.0), Color(1.0, 0.25, 0.2)]
		rank_label.add_theme_color_override("font_color", colors[sr._rank_idx])
		combo_label.text = "COMBO x%d" % sr.combo if sr.combo > 1 else ""
	# Jump charge: proportional darkening; brief lighten on release.
	var charge: float = player.jump_charge_ratio()
	charge_rect.modulate.a = 0.9 * charge
	if _last_charge > 0.3 and charge == 0.0 and not player.dead:
		release_rect.modulate.a = 0.8
		var tw := release_rect.create_tween()
		tw.tween_property(release_rect, "modulate:a", 0.0, 0.22)
	_last_charge = charge
	timer_label.text = "%02d:%02d" % [int(Game.level_time) / 60, int(Game.level_time) % 60]
	var charges: int = player.dash_charge_count()
	for i in dash_pips.size():
		dash_pips[i].color.a = 1.0 if i < charges else 0.2
	grapple_label.text = "HOOK [E]: READY" if player.is_grappling() == false else "HOOK: ATTACHED"
	hp_bar.size.x = 340.0 * player.hp_ratio()
	var spd: float = player.current_speed()
	speed_label.text = "SPD %d" % int(spd)
	# Speed readout heats up toward orange past 60.
	var heat := clampf((spd - 60.0) / 50.0, 0.0, 1.0)
	speed_label.add_theme_color_override("font_color",
		Color(0.75, 0.92, 1.0).lerp(Color(1.0, 0.6, 0.15), heat))


func _flash(strength: float) -> void:
	flash_rect.modulate.a = clampf(strength, 0.0, 1.0)
	var tw := flash_rect.create_tween()
	tw.tween_property(flash_rect, "modulate:a", 0.0, 0.3)


func show_message(text: String, dur: float) -> void:
	message_label.text = text
	message_label.visible = true
	message_label.scale = Vector2(0.8, 0.8)
	var tw := message_label.create_tween()
	tw.tween_property(message_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(dur)
	tw.tween_callback(func(): message_label.visible = false)


func _make_input_transparent(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_make_input_transparent(c)
