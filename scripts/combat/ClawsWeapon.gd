extends Node3D
## ClawsWeapon: melee attacks with a 2D pixel-art claw viewmodel.
## Light chain (LMB), charged heavy (hold LMB), air slash, slide attack,
## ram (RMB), dive slam (Ctrl in air). Hands are generated sprite art.

const AttackDataRes := preload("res://scripts/combat/AttackData.gd")

var light_chain: Array = []
var heavy: AttackDataRes
var air_slam: AttackDataRes
var slide_data: AttackDataRes
var ram_data: AttackDataRes

var _combo_idx := 0
var _combo_reset := 0.0
var _cooldown := 0.0
var _charge := 0.0
var _charging := false
var _busy := 0.0
var _diving := false
var _ram_time := 0.0
var _ram_hit: Array = []

var player: CharacterBody3D
var _sphere := SphereShape3D.new()

# 2D viewmodel.
var _layer: CanvasLayer
var _left: Sprite2D
var _right: Sprite2D
var _bob_phase := 0.0
var _last_yaw := 0.0
var _sway := Vector2.ZERO
var _tex := {}


func _ready() -> void:
	player = get_parent().get_parent()  # Player <- Head <- ClawsWeapon
	_sphere.radius = 1.0
	light_chain = [_mk("slash_1", "Slash", 24.0, 3.2, 1.6, "whoosh"),
			_mk("slash_2", "Rip", 26.0, 3.2, 1.8, "whoosh"),
			_mk("slash_3", "Shred", 40.0, 3.6, 3.5, "heavy_whoosh")]
	light_chain[2].cooldown = 0.42
	heavy = _mk("heavy", "Devour", 85.0, 3.6, 9.0, "heavy_hit")
	heavy.cooldown = 0.6
	heavy.shake = 0.45
	heavy.aoe = true
	heavy.style_points = 90.0
	air_slam = _mk("air_slam", "Dive", 55.0, 4.5, 10.0, "slam")
	air_slam.aoe = true
	air_slam.style_points = 70.0
	air_slam.shake = 0.4
	slide_data = _mk("slide_hit", "Slide Fang", 35.0, 3.4, 6.0, "heavy_whoosh")
	slide_data.forward_momentum = 3.0
	slide_data.style_points = 60.0
	ram_data = _mk("ram", "Ram", 45.0, 3.6, 12.0, "heavy_hit")
	ram_data.forward_momentum = 14.0
	ram_data.style_points = 55.0
	ram_data.shake = 0.3
	_build_viewmodel()


# ------------------------------------------------------------------ claw art

func _mk(id: String, dn: String, dmg: float, rng: float, kb: float, snd: String) -> AttackDataRes:
	var a: AttackDataRes = AttackDataRes.new()
	a.move_id = id
	a.display_name = dn
	a.damage = dmg
	a.range_m = rng
	a.knockback = kb
	a.sound = snd
	return a


func _img() -> Image:
	return Image.create(128, 128, false, Image.FORMAT_RGBA8)


func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var sz := img.get_width()
	for y in range(maxi(int(cy - ry), 0), mini(int(cy + ry) + 1, sz)):
		for x in range(maxi(int(cx - rx), 0), mini(int(cx + rx) + 1, sz)):
			var dx := (x - cx) / rx
			var dy := (y - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, col)


func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for yy in range(y, mini(y + h, img.get_height())):
		for xx in range(x, mini(x + w, img.get_width())):
			img.set_pixel(xx, yy, col)


func _line(img: Image, x0: float, y0: float, x1: float, y1: float, w: int, col: Color) -> void:
	var steps := int(maxf(absf(x1 - x0), absf(y1 - y0))) + 1
	for i in steps + 1:
		var t := float(i) / steps
		var px := int(roundf(lerpf(x0, x1, t)))
		var py := int(roundf(lerpf(y0, y1, t)))
		for ox in range(-w / 2, w / 2 + 1):
			for oy in range(-w / 2, w / 2 + 1):
				var xx := px + ox
				var yy := py + oy
				if xx >= 0 and xx < img.get_width() and yy >= 0 and yy < img.get_height():
					img.set_pixel(xx, yy, col)


## Pixel hoof: powerful furred leg with a hard split hoof. No claws.
## 128px canvas, layered fur, side shading, glossy keratin, dewclaws.
func _hand_img(kind: String) -> Image:
	var img := _img()
	var fur := Color(0.36, 0.31, 0.27)
	var fur_l := Color(0.52, 0.46, 0.4)
	var fur_d := Color(0.2, 0.17, 0.15)
	var hoof := Color(0.12, 0.11, 0.1)
	var hoof_l := Color(0.34, 0.32, 0.3)
	var hoof_d := Color(0.05, 0.045, 0.045)
	var raise := 0.0
	match kind:
		"slash":
			raise = 8.0
		"heavy":
			raise = 16.0
		"ram":
			raise = 4.0
	# Leg: thick, tapered, running off the bottom of the frame.
	for y in range(40, 128):
		var t := float(y - 40) / 88.0
		var half := 16.0 + t * 16.0
		_line(img, 64, float(y), 64, float(y), int(half * 2.0), fur)
	# Layered fur strokes with alternating tone and jitter.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for row in 14:
		var y := 46.0 + row * 6.0
		var half := 17.0 + (y - 40.0) / 88.0 * 15.0
		var x := 64.0 - half
		while x < 64.0 + half:
			var len := rng.randf_range(3.0, 8.0)
			var col := fur_l if (row + int(x)) % 3 == 0 else (fur_d if rng.randf() < 0.4 else fur)
			_line(img, x, y, x + rng.randf_range(-1.5, 1.5), y + len, 2, col)
			x += rng.randf_range(2.5, 4.5)
	# Rim light on the left, core shadow on the right.
	for y in range(40, 128):
		var t := float(y - 40) / 88.0
		var half := 16.0 + t * 16.0
		_line(img, 64.0 - half + 2.0, float(y), 64.0 - half + 3.0, float(y), 1, Color(0.62, 0.56, 0.48, 0.85))
		_line(img, 64.0 + half - 4.0, float(y), 64.0 + half - 1.0, float(y), 1, Color(0.1, 0.08, 0.07, 0.8))
	# Ankle feathering: longer strands splaying over the hoof.
	for i in 12:
		var fx := 64.0 + (i - 6) * 4.5
		var dir := float(i - 6) * 2.0
		_line(img, fx, 68.0 + raise, fx + dir, 88.0 + raise, 2, fur_l if i % 2 == 0 else fur_d)
	# Ergot tuft behind the fetlock.
	_ellipse(img, 64, 64 + raise, 18, 12, fur_d)
	_line(img, 52, 60 + raise, 48, 70 + raise, 2, fur_l)
	_line(img, 76, 60 + raise, 80, 70 + raise, 2, fur_l)
	# Contact shadow where leg meets keratin.
	_ellipse(img, 64, 70 + raise, 22, 5, Color(0.07, 0.06, 0.06, 0.9))
	# The hoof: dark outline, keratin block, glossy top, split toes, dewclaws.
	_ellipse(img, 64, 48 + raise, 28, 20, hoof_d)
	_ellipse(img, 64, 48 + raise, 26, 18, hoof)
	_line(img, 38, 44 + raise, 90, 44 + raise, 3, hoof_l)  # glossy top band
	_line(img, 42, 38 + raise, 86, 38 + raise, 2, hoof_l)  # second sheen line
	_line(img, 64, 36 + raise, 64, 62 + raise, 3, hoof_d)  # toe cleft
	_line(img, 48, 56 + raise, 51, 62 + raise, 2, hoof_l)  # left wear highlight
	_line(img, 80, 56 + raise, 77, 62 + raise, 2, hoof_l)  # right wear highlight
	_line(img, 42, 64 + raise, 86, 64 + raise, 2, hoof_d)  # ground-worn bottom edge
	_ellipse(img, 38, 60 + raise, 5, 8, hoof_d)  # dewclaws
	_ellipse(img, 90, 60 + raise, 5, 8, hoof_d)
	# Heavy: heat glow along the top edge.
	if kind == "heavy":
		_line(img, 40, 36 + raise, 88, 36 + raise, 2, Color(1.0, 0.75, 0.3))
		_line(img, 46, 33 + raise, 82, 33 + raise, 1, Color(1.0, 0.9, 0.6, 0.7))
	# Ram: speed streaks.
	if kind == "ram":
		for i in 4:
			_line(img, 6 + i * 3, 44 + i * 12, 34, 50 + i * 12, 2, Color(1, 1, 1, 0.3))
	# --- gore pass: blood-caked keratin, drips, spatter, torn flesh ---
	var blood := Color(0.5, 0.03, 0.04)
	var blood_d := Color(0.28, 0.015, 0.02)
	var blood_l := Color(0.78, 0.09, 0.09)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 13
	# Blood caked on the hoof: ragged patches sinking from the crown.
	for i in 7:
		var bx := 42.0 + i * 7.0 + rng2.randf_range(-2.0, 2.0)
		var by := 40.0 + rng2.randf_range(0.0, 14.0) + raise
		_ellipse(img, bx, by, rng2.randf_range(3.0, 7.0), rng2.randf_range(2.0, 5.0),
			blood if i % 2 == 0 else blood_d)
	# Blood in the toe cleft and pooling at the worn edge.
	_line(img, 64, 38 + raise, 64, 64 + raise, 2, blood_d)
	_line(img, 42, 63 + raise, 86, 63 + raise, 2, blood)
	# Drips running off the hoof into the fur.
	for d in 5:
		var dx := 46.0 + d * 9.0 + rng2.randf_range(-1.0, 1.0)
		var top := 64.0 + raise
		var bot := top + rng2.randf_range(8.0, 20.0)
		_line(img, dx, top, dx, bot, 1, blood if d % 2 == 0 else blood_d)
		_rect(img, int(dx) - 1, int(bot), 2, 3, blood)
	# Diagonal blood streaks whipped across the fur.
	for i in 5:
		var sx := 40.0 + rng2.randf() * 48.0
		var sy := 74.0 + rng2.randf() * 30.0
		_line(img, sx, sy, sx + rng2.randf_range(-6.0, 6.0), sy + rng2.randf_range(8.0, 18.0),
			2, blood_d if i % 2 == 0 else Color(0.38, 0.02, 0.03, 0.8))
	# Spatter dots.
	for i in 12:
		var px := int(rng2.randf_range(34.0, 96.0))
		var py := int(rng2.randf_range(36.0, 110.0))
		if img.get_pixel(px, py).a > 0.0:
			img.set_pixel(px, py, blood_l)
	# Torn flesh at the top of the leg: raw meat fringe above the hoof.
	_ellipse(img, 64, 40 + raise, 24, 5, Color(0.55, 0.08, 0.09))
	for i in 9:
		var fx := 44.0 + i * 5.0
		_line(img, fx, 38 + raise, fx + rng2.randf_range(-2.0, 2.0), 32 + raise, 2,
			Color(0.62, 0.1, 0.1) if i % 2 == 0 else blood)
	_line(img, 44, 32 + raise, 84, 32 + raise, 1, Color(0.8, 0.75, 0.68))  # bone glint
	return img


func _build_viewmodel() -> void:
	for kind in ["idle", "slash", "heavy", "ram"]:
		_tex[kind] = ImageTexture.create_from_image(_hand_img(kind))
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_left = Sprite2D.new()
	_left.texture = _tex["idle"]
	_left.scale = Vector2(6.5, 6.5)
	_left.flip_h = true
	_left.rotation = -0.5
	_right = Sprite2D.new()
	_right.texture = _tex["idle"]
	_right.scale = Vector2(6.5, 6.5)
	_right.rotation = 0.5
	_layer.add_child(_left)
	_layer.add_child(_right)


func _hand_base(side: float) -> Vector2:
	var vp := _layer.get_viewport().get_visible_rect().size
	# Hooves poke out of the bottom corners.
	return Vector2(vp.x * 0.5 + side * vp.x * 0.34, vp.y + 60.0)


# ------------------------------------------------------------------ combat

func _process(delta: float) -> void:
	if player == null or player.dead:
		_layer.visible = false
		return
	_layer.visible = true
	_cooldown -= delta
	_busy -= delta
	_combo_reset -= delta
	if _combo_reset <= 0.0:
		_combo_idx = 0

	# Ram active window: never caps your speed — boosts along the view vector.
	if _ram_time > 0.0:
		_ram_time -= delta
		var dir: Vector3 = -player.head.global_transform.basis.z
		player.velocity = dir * maxf(player.velocity.length(), 22.0)
		_hit_around(ram_data, 1.0, _ram_hit)

	if _diving and player.is_on_floor():
		_diving = false
		_hit_around(air_slam, 1.0)
		player.head.add_trauma(0.8)
		VFX.shockwave(player.global_position, 6.0)
		VFX.burst("chips", player.global_position, Vector3.UP, 30)
		VFX.burst("dust", player.global_position, Vector3.UP, 30)
		AudioManager.play_at("slam", player.global_position)
		player.head.add_trauma(0.5)

	# --- input ---
	var sliding: bool = player.state == player.S.SLIDE
	if Input.is_action_just_pressed("alt_attack") and _cooldown <= 0.0:
		_start_ram()
	elif Input.is_action_just_pressed("attack") and _cooldown <= 0.0 and _busy <= 0.0:
		if sliding:
			_do_attack(slide_data)
		elif not player.is_on_floor():
			# Air attack: quick slash chain (slam lives on Ctrl in the air).
			_do_attack(light_chain[_combo_idx % light_chain.size()])
			_combo_idx += 1
			_combo_reset = 1.2
		else:
			_start_charge_or_chain()
	elif Input.is_action_pressed("attack") and _charging:
		_charge += delta

	if _charging and (Input.is_action_just_released("attack") or _charge > 1.4):
		_charging = false
		if _charge >= 0.5:
			_do_attack(heavy)
			VFX.flash(player.global_position - player.head.global_transform.basis.z * 2.0, 1.2, Color(1.0, 0.5, 0.2))
		else:
			_do_attack(light_chain[_combo_idx % light_chain.size()])
			_combo_idx += 1
			_combo_reset = 1.2
		_charge = 0.0

	_animate_viewmodel(delta)


func _start_charge_or_chain() -> void:
	_charging = true
	_charge = 0.0


func _start_ram() -> void:
	_cooldown = ram_data.cooldown
	_busy = 0.25
	_ram_time = 0.25
	_ram_hit.clear()
	AudioManager.play("dash", 0.8, -4.0)
	AudioManager.play("heavy_whoosh", 1.0, -2.0)
	player.head.add_trauma(0.15)
	_hand_attack_anim("ram", true)


func _do_attack(attack) -> void:
	_cooldown = attack.cooldown
	_busy = attack.cooldown * 0.8
	AudioManager.play(attack.sound, randf_range(0.9, 1.15), -3.0)
	# Forward momentum keeps the player aggressive.
	var dir: Vector3 = -player.head.global_transform.basis.z
	player.velocity += dir * attack.forward_momentum
	player.head.add_trauma(attack.shake)
	Game.notify_combat()
	# Counterattack bonus window.
	var counter: bool = Time.get_ticks_msec() / 1000.0 - player.last_hurt_at < 1.2
	var dmg: float = attack.damage * (1.6 if counter else 1.0)
	var killed_any := _hit_around(attack, dmg)
	if counter and (killed_any or attack.aoe):
		VFX.screen_hit(0.15)


func _hit_around(attack, dmg_mult := 1.0, once_list: Array = []) -> bool:
	var space := get_world_3d().direct_space_state
	var center: Vector3 = player.global_position + Vector3.UP * 1.2
	var dir: Vector3 = -player.head.global_transform.basis.z
	var q := PhysicsShapeQueryParameters3D.new()
	_sphere.radius = attack.range_m
	q.shape = _sphere
	q.transform = Transform3D(Basis(), center + dir * attack.range_m * 0.5)
	q.collision_mask = 4
	q.exclude = [player.get_rid()]
	var hits := space.intersect_shape(q, 24)
	var killed_any := false
	var hit_any := false
	for h in hits:
		var col: Node = h["collider"]
		if col == null or not col.has_method("take_hit"):
			continue
		if col in once_list:
			continue
		var to_enemy: Vector3 = col.global_position - center
		to_enemy.y *= 0.4
		if not attack.aoe and dir.dot(to_enemy.normalized()) < 0.15:
			continue
		hit_any = true
		var kb_dir := to_enemy.normalized()
		kb_dir.y = 0.35
		if once_list.size() > 0 or _ram_time > 0.0:
			once_list.append(col)
		var was_dead: bool = col.dead if "dead" in col else false
		col.take_hit(attack.damage * dmg_mult, kb_dir, attack.move_id)
		if not was_dead and ("dead" in col and col.dead):
			killed_any = true
		var hit_pos: Vector3 = col.global_position + Vector3.UP * 2.5
		VFX.burst("sparks", hit_pos, dir, 14)
		VFX.burst("blood", hit_pos, dir, 10)
		VFX.decal(hit_pos, -dir, 0.4)
		style_add(attack, killed_any)
	if hit_any:
		AudioManager.play_at("hit", player.global_position + dir * 2.0, randf_range(0.9, 1.2))
		_hand_attack_anim("slash", true)
	return killed_any


func slide_attack() -> void:
	if _cooldown <= 0.0:
		_do_attack(slide_data)


func start_dive() -> void:
	_diving = true
	player.velocity = Vector3(0, -120, 0)  # strictly vertical, terminal slam speed
	AudioManager.play("dash", 0.7, -2.0)
	AudioManager.play("heavy_whoosh", 0.7, -2.0)
	_hand_attack_anim("heavy", false)


func style_add(attack, killed: bool) -> void:
	if player.has_node("StyleRank"):
		player.get_node("StyleRank").add_hit(attack, killed)


# ------------------------------------------------------------------ hand animation

func _hand_attack_anim(kind: String, both: bool) -> void:
	var tex: Texture2D = _tex[kind]
	if both:
		_right.texture = tex
		_left.texture = tex
	else:
		_right.texture = tex
	var vp := _layer.get_viewport().get_visible_rect().size
	var lunge := -480.0 if kind != "ram" else -580.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_right, "position", _hand_base(1.0) + Vector2(-180, lunge - 160), 0.07)
	tw.tween_property(_right, "rotation", -0.15, 0.07)
	if both:
		tw.tween_property(_left, "position", _hand_base(-1.0) + Vector2(180, lunge - 160), 0.07)
		tw.tween_property(_left, "rotation", 0.15, 0.07)
	tw.chain().tween_interval(0.05)
	tw.chain().tween_property(_right, "position", _hand_base(1.0), 0.2).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_right, "rotation", 0.5, 0.2)
	if both:
		tw.parallel().tween_property(_left, "position", _hand_base(-1.0), 0.2).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_left, "rotation", -0.5, 0.2)
	tw.chain().tween_callback(func():
		_right.texture = _tex["idle"]
		_left.texture = _tex["idle"])


func _animate_viewmodel(delta: float) -> void:
	# Living 2D hands: speed bob, turn sway, strafe drift, charge pullback.
	var sp: float = player.current_speed()
	var sf: float = clampf(sp / 16.0, 0.0, 1.6)
	_bob_phase += delta * (3.0 + sp * 0.9)
	var yaw: float = player.get_node("Head").yaw
	var yaw_delta: float = wrapf(yaw - _last_yaw, -PI, PI)
	_last_yaw = yaw
	var target := Vector2(
		clampf(-yaw_delta * 220.0, -26.0, 26.0),
		sin(_bob_phase * 2.0) * 7.0 * sf + absf(sin(_bob_phase)) * 5.0 * sf)
	_sway = _sway.lerp(target, 10.0 * delta)
	var base_l := _hand_base(-1.0) + _sway + Vector2(6 * sf, sin(_bob_phase) * 4.0 * sf)
	var base_r := _hand_base(1.0) + _sway + Vector2(-6 * sf, -sin(_bob_phase) * 4.0 * sf)
	if _charging:
		var pull := minf(_charge / 0.6, 1.0)
		base_l += Vector2(-30, 40) * pull
		base_r += Vector2(30, 40) * pull
		var tex: Texture2D = _tex["heavy"] if pull > 0.7 else _tex["idle"]
		_left.texture = tex
		_right.texture = tex
	# Only move hands when no attack tween is running.
	if _busy <= 0.0:
		_left.position = _left.position.lerp(base_l, 12.0 * delta)
		_right.position = _right.position.lerp(base_r, 12.0 * delta)
		_left.rotation = lerpf(_left.rotation, -0.5, 8.0 * delta)
		_right.rotation = lerpf(_right.rotation, 0.5, 8.0 * delta)
