class_name WolfModel
extends Node3D
## 2D sprite wolves: pixel-art frames generated in code, rendered on a
## billboard Sprite3D. Kept the same API as the old 3D model so the FSM
## doesn't change: build(), animate(), set_attack_pose(), flash(), set_dead().

const W := 96
const H := 96

var sprite: Sprite3D
var shadow: MeshInstance3D
var frames := {}
var phase := 0.0
var speed_ratio := 0.0
var head_target: Vector3 = Vector3.ZERO
var attack_pose := 0.0
var hurt_flash := 0.0
var stagger_lean := 0.0
var scale_factor := 1.0

var _fur: Color
var _fur_d: Color
var _eye: Color
var _accent: Color


func build(fur: Color, accent: Color, size: float, eye_color := Color(1.0, 0.35, 0.1), kind := "human") -> void:
	scale_factor = size
	_kind = kind
	_fur = fur
	_fur_d = fur.darkened(0.5)
	_eye = eye_color
	_accent = accent
	frames = {
		"idle": _tex(_draw_frame(0.0, false)),
		"run0": _tex(_draw_frame(0.0, true)),
		"run1": _tex(_draw_frame(PI * 0.5, true)),
		"run2": _tex(_draw_frame(PI, true)),
		"run3": _tex(_draw_frame(PI * 1.5, true)),
		"attack": _tex(_draw_attack()),
		"dead": _tex(_draw_dead()),
	}
	sprite = Sprite3D.new()
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = 0.078 * size  # x3 chunkier
	sprite.offset = Vector2(0, H / 2)  # feet at node origin
	sprite.position.y = 0.1 * size
	sprite.texture = ImageTexture.create_from_image(frames["idle"])
	add_child(sprite)
	# Soft blob shadow to ground the sprite.
	shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4.5 * size, 4.5 * size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0.28)
	q.material = m
	shadow.mesh = q
	shadow.rotation_degrees.x = -90
	shadow.position.y = 0.03
	add_child(shadow)
	scale = Vector3.ONE * size
	# Sprite handles its own size; keep the node scale for gameplay only.
	sprite.top_level = false
	scale = Vector3.ONE


# ------------------------------------------------------------ frame drawing
# Analog-horror bestiary: distorted humans (Hunter), surveillance machines
# (Stalker) and meat masses (Brute). All frames get a VHS glitch pass.

var _kind := "human"
# Frame-skip twitch: the entity's signal stutters — holds a frame, then
# jumps. Stillness that suddenly moves is what reads as wrong.
var _twitch_timer := randf_range(2.0, 6.0)
var _twitch_freeze := 0.0

func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


func _img() -> Image:
	return Image.create(W, H, false, Image.FORMAT_RGBA8)


func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	for y in range(maxi(int(cy - ry), 0), mini(int(cy + ry) + 1, H)):
		for x in range(maxi(int(cx - rx), 0), mini(int(cx + rx) + 1, W)):
			var dx := (x - cx) / rx
			var dy := (y - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, col)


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
				if xx >= 0 and xx < W and yy >= 0 and yy < H:
					img.set_pixel(xx, yy, col)


func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for yy in range(maxi(y, 0), mini(y + h, H)):
		for xx in range(maxi(x, 0), mini(x + w, W)):
			img.set_pixel(xx, yy, col)


## VHS damage: shift a few horizontal bands sideways, sprinkle static noise.
func _glitch(img: Image, seed_i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	for b in 3:
		var y0 := rng.randi_range(16, 84)
		var bh := rng.randi_range(2, 5)
		var shift := rng.randi_range(3, 9) * (1 if rng.randf() < 0.5 else -1)
		for y in range(y0, mini(y0 + bh, H)):
			var row := []
			for x in W:
				row.append(img.get_pixel(x, y))
			for x in W:
				var sx := posmod(x - shift, W)
				img.set_pixel(x, y, row[sx])
	# Static speckles.
	for i in 14:
		var px := rng.randi_range(0, W - 1)
		var py := rng.randi_range(0, H - 1)
		if rng.randf() < 0.6 or img.get_pixel(px, py).a > 0.0:
			img.set_pixel(px, py, Color(1, 1, 1, 0.35))


func _draw_frame(leg_phase: float, running: bool) -> Image:
	var img: Image
	match _kind:
		"robot":
			img = _draw_robot(leg_phase, running)
		"monster":
			img = _draw_monster(leg_phase, running)
		_:
			img = _draw_human(leg_phase, running)
	_glitch(img, int(leg_phase * 13.0) + (7 if running else 0))
	# The palette is drained: every color one step toward grey. The glitch
	# is the signal; the desaturation is the mood of a corrupted broadcast.
	for y in H:
		for x in W:
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				var g := (c.r + c.g + c.b) / 3.0
				img.set_pixel(x, y, Color(c.r * 0.68 + g * 0.32, c.g * 0.68 + g * 0.32, c.b * 0.68 + g * 0.32, c.a))
	return img


func _draw_attack() -> Image:
	var img: Image
	match _kind:
		"robot":
			img = _draw_robot_attack()
		"monster":
			img = _draw_monster_attack()
		_:
			img = _draw_human_attack()
	_glitch(img, 999)
	return img


func _draw_dead() -> Image:
	var img: Image
	match _kind:
		"robot":
			img = _draw_robot_dead()
		"monster":
			img = _draw_monster_dead()
		_:
			img = _draw_human_dead()
	_glitch(img, 1234)
	return img


# ----------------------------------------------------------------- the hollow one

func _draw_human(leg_phase: float, running: bool) -> Image:
	# A gaunt, wrong person: too-long arms, smooth faceless head, dark stains.
	var img := _img()
	var skin := Color(0.72, 0.68, 0.62)
	var skin_d := Color(0.5, 0.46, 0.42)
	var stain := Color(0.16, 0.05, 0.05)
	var mouth := Color(0.05, 0.03, 0.04)
	var lift := -2.0 if running else 0.0
	# Legs: two-segment, walking. Far dark, near lit.
	var hip := Vector2(46, 58)
	for i in 2:
		var swing := sin(leg_phase + i * PI) * 9.0 if running else (2.0 if i == 0 else -2.0)
		var col := skin_d if i == 0 else skin
		var knee := Vector2(hip.x + swing * 0.5, 68 + lift)
		var foot := Vector2(hip.x + swing, 78 + lift)
		_line(img, hip.x, hip.y, knee.x, knee.y, 3, col)
		_line(img, knee.x, knee.y, foot.x, foot.y, 3, col)
		_line(img, foot.x, foot.y, foot.x + 4.0, foot.y, 2, col)
	# Torso: narrow, sunken.
	_ellipse(img, 46, 46 + lift, 9, 14, skin_d)
	_ellipse(img, 45, 45 + lift, 7, 12, skin)
	# Rib ridges.
	for r in 3:
		_line(img, 40 + r, 42 + lift, 40 + r, 52 + lift, 1, skin_d)
	# Arms: far too long, hanging to the knees, wrong joints.
	for i in 2:
		var swing := sin(leg_phase + i * PI + PI) * 5.0 if running else (1.0 if i == 0 else -1.0)
		var col := skin_d if i == 0 else skin
		var sh := Vector2(46 + (2 if i == 0 else -2), 38 + lift)
		var elb := Vector2(sh.x + 4.0 + swing, 56 + lift)
		var hand := Vector2(elb.x + 2.0 + swing * 0.5, 72 + lift)
		_line(img, sh.x, sh.y, elb.x, elb.y, 3, col)
		_line(img, elb.x, elb.y, hand.x, hand.y, 3, col)
		for f in 3:  # overlong fingers
			_line(img, hand.x, hand.y, hand.x + 2.0 + f, hand.y + 6.0 + f, 1, col)
	# Neck: stretched.
	_line(img, 46, 30 + lift, 46, 38 + lift, 4, skin_d)
	# Head: smooth oval, tilted, featureless.
	_ellipse(img, 47, 24 + lift, 7, 9, skin_d)
	_ellipse(img, 47, 23 + lift, 5, 7, skin)
	# Face: the upper half sinks into a shadow band — the viewer's brain
	# fills in what is missing. Eyes misaligned, the right pit deeper and
	# lower; the mouth slit runs past the edge of the head.
	_rect(img, 41, 19 + int(lift), 12, 3, Color(0.07, 0.07, 0.08))
	_rect(img, 43, 22 + int(lift), 2, 2, mouth)
	_rect(img, 49, 22 + int(lift), 4, 3, mouth)
	_line(img, 41, 27 + lift, 55, 26 + lift, 2, mouth)
	# Dark stains running from the eyes and a wound on the flank.
	_line(img, 44, 24 + lift, 43, 32 + lift, 1, stain)
	_line(img, 51, 24 + lift, 52, 33 + lift, 1, stain)
	_ellipse(img, 50, 48 + lift, 3, 4, stain)
	return img


func _draw_human_attack() -> Image:
	var img := _draw_human(0.0, false)
	var skin := Color(0.72, 0.68, 0.62)
	var mouth := Color(0.04, 0.02, 0.03)
	# Arms thrown up, fingers splayed like roots.
	_line(img, 44, 38, 34, 24, 3, skin)
	_line(img, 34, 24, 28, 14, 3, skin)
	for f in 4:
		_line(img, 28, 14, 26 + f * 2, 8 + f, 1, skin)
	_line(img, 48, 38, 58, 26, 3, skin)
	_line(img, 58, 26, 64, 16, 3, skin)
	for f in 4:
		_line(img, 64, 16, 62 + f * 2, 10 + f, 1, skin)
	# The mouth tears open: a vertical void where a face was.
	_ellipse(img, 47, 27, 4, 7, mouth)
	_glitch(img, 555)
	return img


func _draw_human_dead() -> Image:
	var img := _img()
	var skin := Color(0.6, 0.56, 0.5)
	var skin_d := Color(0.42, 0.39, 0.35)
	var stain := Color(0.2, 0.05, 0.05)
	# Crumpled heap, limbs folded wrong.
	_ellipse(img, 46, 80, 22, 8, skin_d)
	_ellipse(img, 46, 79, 19, 6, skin)
	_line(img, 30, 82, 22, 74, 3, skin_d)  # arm up over the head
	_line(img, 60, 82, 70, 86, 3, skin_d)
	_line(img, 38, 84, 34, 90, 3, skin_d)
	_line(img, 54, 84, 58, 90, 3, skin_d)
	_ellipse(img, 68, 78, 7, 8, skin)  # head turned to the sky
	_rect(img, 66, 74, 2, 3, stain)
	_rect(img, 71, 74, 2, 3, stain)
	_ellipse(img, 40, 86, 26, 4, stain)  # spreading stain
	_glitch(img, 777)
	return img


# ----------------------------------------------------------------- the watcher

func _draw_robot(leg_phase: float, running: bool) -> Image:
	# Boxy surveillance frame: CRT head, cable arms, piston legs, rusted.
	var img := _img()
	var shell := Color(0.3, 0.3, 0.33)
	var shell_d := Color(0.18, 0.18, 0.2)
	var rust := Color(0.4, 0.22, 0.1)
	var screen := Color(0.02, 0.05, 0.03)
	var eye := _eye
	var lift := -2.0 if running else 0.0
	# Legs: thin pistons, wide stamp feet.
	for i in 2:
		var swing := sin(leg_phase + i * PI) * 7.0 if running else (2.0 if i == 0 else -2.0)
		var col := shell_d if i == 0 else shell
		var hipx := 42 if i == 0 else 52
		var knee := Vector2(hipx + swing * 0.5, 66 + lift)
		var foot := Vector2(hipx + swing, 76 + lift)
		_line(img, hipx, 56 + lift, knee.x, knee.y, 3, col)
		_line(img, knee.x, knee.y, foot.x, foot.y, 3, col)
		_rect(img, int(foot.x) - 4, int(foot.y), 9, 3, col)
	# Torso: box with panel seam and hazard chevrons.
	_rect(img, 38, 32 + int(lift), 20, 26, shell)
	_rect(img, 38, 32 + int(lift), 20, 3, shell_d)
	_line(img, 38, 45 + lift, 57, 45 + lift, 1, shell_d)
	for c in 3:
		_line(img, 40 + c * 6, 52 + lift, 44 + c * 6, 56 + lift, 2, _accent)
	# Rust patches.
	_ellipse(img, 44, 50 + lift, 3, 2, rust)
	_ellipse(img, 54, 36 + lift, 2, 3, rust)
	# Cable arms: sagging wires ending in three-prong claws.
	for i in 2:
		var sway := sin(leg_phase * 0.5 + i * PI) * 4.0
		var col := shell_d if i == 0 else shell
		var sx := 38 if i == 0 else 58
		var mid := Vector2(sx - 6.0 + sway, 52 + lift)
		var tip := Vector2(sx - 8.0 + sway * 1.5, 66 + lift)
		_line(img, sx, 36 + lift, mid.x, mid.y, 2, col)
		_line(img, mid.x, mid.y, tip.x, tip.y, 2, col)
		for p in 3:
			_line(img, tip.x, tip.y, tip.x - 3.0 + p * 2.0, tip.y + 6.0, 1, col)
	# Neck.
	_rect(img, 45, 24 + int(lift), 6, 8, shell_d)
	# Head: CRT monitor.
	_rect(img, 34, 6 + int(lift), 28, 20, shell)
	_rect(img, 37, 9 + int(lift), 22, 14, screen)
	# Face on the screen: two square eyes + static line.
	_rect(img, 41, 12 + int(lift), 5, 5, eye)
	_rect(img, 50, 12 + int(lift), 5, 5, eye)
	for s in 3:
		_line(img, 38, 15 + s * 3 + lift, 58, 15 + s * 3 + lift, 1, Color(0.2, 0.5, 0.3, 0.35))
	# Antenna with a light on top.
	_line(img, 48, 6 + lift, 48, 1 + lift, 1, shell_d)
	_rect(img, 47, 0 + int(lift), 3, 2, _accent)
	# Red REC dot in the screen corner.
	_rect(img, 55, 10 + int(lift), 2, 2, Color(1, 0.1, 0.1))
	return img


func _draw_robot_attack() -> Image:
	var img := _draw_robot(0.0, false)
	# Screen floods white-hot, eyes burning.
	_rect(img, 37, 9, 22, 14, Color(0.85, 0.95, 0.9))
	_rect(img, 41, 12, 5, 5, Color(1.0, 0.15, 0.05))
	_rect(img, 50, 12, 5, 5, Color(1.0, 0.15, 0.05))
	# Cable claws whipped forward, sparking.
	for i in 2:
		var sx := 38 if i == 0 else 58
		_line(img, sx, 36, sx + (14 if i == 0 else 18), 30 + i * 6, 2, Color(0.25, 0.25, 0.28))
		for p in 3:
			_line(img, sx + (14 if i == 0 else 18), 30 + i * 6, sx + (20 if i == 0 else 24) + p * 2, 28 + i * 6 + p * 2, 1, Color(0.4, 0.4, 0.45))
	for s in 6:  # sparks
		_line(img, 60 + s * 3, 26 + (s % 3) * 5, 63 + s * 3, 28 + (s % 3) * 5, 1, Color(1.0, 0.9, 0.5))
	_glitch(img, 888)
	return img


func _draw_robot_dead() -> Image:
	var img := _img()
	var shell := Color(0.26, 0.26, 0.29)
	var shell_d := Color(0.15, 0.15, 0.17)
	# Tipped on its side, screen cracked to static, sparks dying.
	_rect(img, 24, 72, 30, 16, shell)
	_rect(img, 27, 75, 24, 10, Color(0.03, 0.04, 0.03))
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 40:
		var px := rng.randi_range(27, 50)
		var py := rng.randi_range(75, 84)
		img.set_pixel(px, py, Color(0.3, 0.6, 0.4, 0.5))
	_line(img, 54, 78, 66, 82, 3, shell_d)  # neck
	_line(img, 66, 82, 74, 78, 8, shell)   # monitor flat
	_line(img, 20, 84, 10, 88, 2, shell_d)  # cables limp
	_line(img, 26, 88, 30, 92, 2, shell_d)
	for s in 4:
		_line(img, 50 + s * 4, 70 - s, 54 + s * 4, 66 - s, 1, Color(1.0, 0.85, 0.4, 0.6))
	_glitch(img, 4321)
	return img


# ----------------------------------------------------------------- the mass

func _draw_monster(leg_phase: float, running: bool) -> Image:
	# A huge hunched mass of meat: too many eyes, a torn vertical maw,
	# mismatched limbs, sinew and blood.
	var img := _img()
	var meat := Color(0.52, 0.3, 0.28)
	var meat_d := Color(0.34, 0.17, 0.16)
	var blood := Color(0.45, 0.03, 0.04)
	var bone := Color(0.82, 0.79, 0.72)
	var lift := -2.0 if running else 0.0
	# Stub legs: four uneven masses of limbs.
	var hips := [Vector2(34, 62), Vector2(44, 64), Vector2(54, 62), Vector2(60, 58)]
	for i in hips.size():
		var swing := sin(leg_phase + i * PI * 0.7) * 6.0 if running else (0.0 if i % 2 == 0 else 2.0)
		var col := meat_d if i % 2 == 0 else meat
		_line(img, hips[i].x, hips[i].y, hips[i].x + swing, 78 + lift + (i % 2) * 2, 5, col)
	# Body: overlapping tumorous bulk, hunched high on the left.
	_ellipse(img, 46, 48 + lift, 22, 17, meat_d)
	_ellipse(img, 44, 46 + lift, 19, 14, meat)
	_ellipse(img, 30, 42 + lift, 9, 8, meat)   # shoulder hump
	_ellipse(img, 58, 54 + lift, 8, 7, meat)   # rear lobe
	_ellipse(img, 52, 38 + lift, 6, 5, meat_d)  # tumor
	_ellipse(img, 38, 58 + lift, 5, 4, meat_d)  # tumor
	# Sinew strands stretched across the bulk.
	for s in 4:
		_line(img, 28 + s * 8, 40 + lift, 34 + s * 8, 58 + lift, 1, meat_d)
	# Spine ridges along the top.
	for s in 4:
		var sx := 30 + s * 8
		_line(img, sx, 34 + lift, sx - 1, 28 + lift - (s % 2), 2, meat_d)
	# The maw: vertical tear with teeth, drooling.
	_line(img, 44, 40 + lift, 46, 62 + lift, 3, Color(0.08, 0.02, 0.02))
	for t in 6:
		_line(img, 43, 42 + t * 3.5 + lift, 46, 44 + t * 3.5 + lift, 1, bone)
	_line(img, 45, 62 + lift, 44, 72 + lift, 1, blood)  # drool thread
	_rect(img, 43, 72 + int(lift), 2, 2, blood)
	# Eye cluster: a scattering of glowing eyes, none the same size.
	_ellipse(img, 34, 38 + lift, 3, 2, _eye)
	_rect(img, 40, 34 + int(lift), 3, 2, _eye)
	_rect(img, 50, 36 + int(lift), 2, 2, _eye)
	_ellipse(img, 56, 44 + lift, 2, 2, _eye)
	_rect(img, 30, 46 + int(lift), 2, 2, _eye)
	# Blood streaks down the hide.
	_line(img, 48, 40 + lift, 47, 56 + lift, 2, blood)
	_line(img, 36, 52 + lift, 35, 64 + lift, 1, blood)
	return img


func _draw_monster_attack() -> Image:
	var img := _draw_monster(0.0, false)
	var blood := Color(0.5, 0.03, 0.04)
	var bone := Color(0.85, 0.82, 0.75)
	# Maw splits wide, fangs out, spraying.
	_ellipse(img, 45, 50, 5, 13, Color(0.06, 0.01, 0.01))
	for t in 7:
		_line(img, 42, 39 + t * 3.5, 45, 41 + t * 3.5, 1, bone)
		_line(img, 48, 40 + t * 3.5, 45, 42 + t * 3.5, 1, bone)
	for sp in 5:
		_line(img, 44, 62, 40 + sp * 3, 74 + (sp % 3) * 2, 1, blood)
	# Front limbs raised to strike.
	_line(img, 30, 42, 20, 30, 5, Color(0.52, 0.3, 0.28))
	_line(img, 20, 30, 14, 20, 4, Color(0.52, 0.3, 0.28))
	for c in 3:
		_line(img, 14, 20, 12 + c * 3, 12 + c * 2, 2, bone)
	_glitch(img, 666)
	return img


func _draw_monster_dead() -> Image:
	var img := _img()
	var meat := Color(0.45, 0.26, 0.24)
	var meat_d := Color(0.3, 0.14, 0.13)
	var blood := Color(0.33, 0.02, 0.03)
	var bone := Color(0.8, 0.77, 0.7)
	# Deflated bulk in a wide pool, eyes dark.
	_ellipse(img, 46, 84, 32, 7, blood)
	_ellipse(img, 46, 82, 26, 9, meat_d)
	_ellipse(img, 44, 81, 22, 7, meat)
	_ellipse(img, 60, 78, 8, 5, meat)  # skull-ish lobe
	_rect(img, 57, 77, 3, 2, Color(0.2, 0.05, 0.05))  # dead eye
	_rect(img, 63, 77, 2, 2, Color(0.2, 0.05, 0.05))
	for r in 4:
		_line(img, 32 + r * 5, 78, 33 + r * 5, 86, 1, bone)  # ribs through the hide
	_line(img, 24, 86, 14, 90, 3, meat_d)  # a limb straightened out
	_glitch(img, 1111)
	return img


# ------------------------------------------------------------ animation API

func animate(delta: float, moving_speed: float, max_speed: float, attacking := false) -> void:
	speed_ratio = clampf(moving_speed / maxf(max_speed, 0.1), 0.0, 1.4)
	if _twitch_freeze > 0.0:
		_twitch_freeze -= delta  # hold the current frame dead still
	else:
		phase += delta * (2.0 + speed_ratio * 10.0)
		_twitch_timer -= delta
		if _twitch_timer <= 0.0:
			_twitch_timer = randf_range(2.5, 7.0)
			_twitch_freeze = randf_range(0.12, 0.35)
	hurt_flash = maxf(hurt_flash - delta * 3.0, 0.0)
	stagger_lean = maxf(stagger_lean - delta * 2.0, 0.0)

	var tex: ImageTexture
	if attack_pose > 0.35:
		tex = frames["attack"]
	elif speed_ratio > 0.15:
		var f := int(phase) % 4
		tex = frames["run%d" % f]
	else:
		tex = frames["idle"]
	if sprite.texture != tex:
		sprite.texture = tex

	# Squash & stretch by speed, lean into stagger/attack.
	sprite.scale = Vector3(1.0 + speed_ratio * 0.12, 1.0 - speed_ratio * 0.06, 1.0)
	sprite.rotation.z = -stagger_lean * 0.5 + attack_pose * 0.15
	sprite.position.y = 0.05 * scale_factor + absf(sin(phase)) * 0.03 * speed_ratio
	shadow.position.y = 0.03
	shadow.scale = Vector3.ONE * (1.0 - speed_ratio * 0.1)
	# Hurt flash tint.
	if hurt_flash > 0.01:
		sprite.modulate = Color(1.0, 0.4, 0.4).lerp(Color.WHITE, 1.0 - hurt_flash)
	else:
		sprite.modulate = Color.WHITE


func set_attack_pose(v: float) -> void:
	attack_pose = clampf(v, 0.0, 1.0)


func flash() -> void:
	hurt_flash = 1.0


func set_dead() -> void:
	sprite.texture = frames["dead"]
	sprite.modulate = Color(0.7, 0.6, 0.6)
	shadow.visible = false
