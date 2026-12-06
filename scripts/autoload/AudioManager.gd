extends Node
## AudioManager: buses, procedural SFX synthesis + recorded SFX files,
## external music tracks (calm/combat), analog-horror enemy hiss.

const RATE := 22050

var _sfx_streams := {}
var _music_calm_player: AudioStreamPlayer
var _music_combat_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _sfx_players_2d: Array = []
var _clang_timer: float = 6.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1337
	_setup_buses()
	_load_file_sfx()
	_build_sfx_library()
	_music_calm_player = _make_music_player()
	_music_combat_player = _make_music_player()
	_music_calm_player.stream = _music_stream("calm")
	_music_combat_player.stream = _music_stream("combat")
	_music_calm_player.play()
	_music_combat_player.play()
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = "Ambient"
	_ambient_player.stream = _make_ambient_bed()
	add_child(_ambient_player)
	_ambient_player.play()


func _process(delta: float) -> void:
	var t := Game.combat_intensity
	_music_calm_player.volume_db = linear_to_db(maxf(1.0 - t, 0.02))
	_music_combat_player.volume_db = linear_to_db(maxf(t, 0.02))
	# Distant metal clangs on the ambient bus.
	_clang_timer -= delta
	if _clang_timer <= 0.0:
		_clang_timer = _rng.randf_range(7.0, 18.0)
		play("distant_clang", _rng.randf_range(0.6, 1.1), -14.0)


func _setup_buses() -> void:
	for bus_name in ["Music", "SFX", "Ambient", "UI"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	Settings.apply_audio_volumes()


func play(name: String, pitch := 1.0, vol_db := 0.0, bus := "SFX") -> void:
	if not _sfx_streams.has(name):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _sfx_streams[name]
	p.bus = bus
	p.pitch_scale = pitch
	p.volume_db = vol_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func play_at(name: String, pos: Vector3, pitch := 1.0, vol_db := 0.0) -> void:
	if not _sfx_streams.has(name):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _sfx_streams[name]
	p.bus = "SFX"
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.unit_size = 14.0
	p.max_db = 3.0
	get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func play_ui(name: String) -> void:
	play(name, 1.0, 0.0, "UI")


# ------------------------------------------------------------------ synthesis

func _wav(samples: PackedFloat32Array, looped := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32000.0)
		bytes.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _silence(sec: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(sec * RATE))
	return a


func _add(out: PackedFloat32Array, src: PackedFloat32Array, at: int, gain := 1.0) -> void:
	for i in src.size():
		var j := at + i
		if j >= out.size():
			break
		out[j] += src[i] * gain


func _noise(sec: float) -> PackedFloat32Array:
	var n := _silence(sec)
	for i in n.size():
		n[i] = _rng.randf_range(-1.0, 1.0)
	return n


func _lowpass(src: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var rc := 1.0 / (TAU * cutoff)
	var dt := 1.0 / RATE
	var alpha := dt / (rc + dt)
	var out := PackedFloat32Array()
	out.resize(src.size())
	out[0] = src[0]
	for i in range(1, src.size()):
		out[i] = out[i - 1] + alpha * (src[i] - out[i - 1])
	return out


func _highpass(src: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var lp := _lowpass(src, cutoff)
	var out := PackedFloat32Array()
	out.resize(src.size())
	for i in src.size():
		out[i] = src[i] - lp[i]
	return out


func _env_exp(n: int, decay: float) -> PackedFloat32Array:
	var e := PackedFloat32Array()
	e.resize(n)
	for i in n:
		e[i] = exp(-decay * i / float(RATE))
	return e


func _tone(freq: float, sec: float, wave := "sine", decay := 6.0, vib := 0.0, vib_hz := 5.0) -> PackedFloat32Array:
	var n := int(sec * RATE)
	var out := _silence(sec)
	var env := _env_exp(n, decay)
	var phase := 0.0
	for i in n:
		var f := freq * (1.0 + vib * sin(TAU * vib_hz * i / RATE))
		phase += TAU * f / RATE
		var s := 0.0
		match wave:
			"sine":
				s = sin(phase)
			"square":
				s = 1.0 if fmod(phase, TAU) < PI else -1.0
			"saw":
				s = 2.0 * fmod(phase, TAU) / TAU - 1.0
			"tri":
				var p := fmod(phase, TAU) / TAU
				s = 4.0 * absf(p - 0.5) - 1.0
		out[i] = s * env[i]
	return out


func _distort(src: PackedFloat32Array, drive := 3.0) -> PackedFloat32Array:
	var out := _silence(src.size() / float(RATE))
	for i in src.size():
		out[i] = tanh(src[i] * drive) * 0.7
	return out


func _normalize(src: PackedFloat32Array, peak := 0.85) -> PackedFloat32Array:
	var mx := 0.001
	for v in src:
		mx = maxf(mx, absf(v))
	var g := peak / mx
	for i in src.size():
		src[i] *= g
	return src


# ------------------------------------------------------------------ SFX library

func _build_sfx_library() -> void:
	# Impact / hits.
	var hit := _lowpass(_noise(0.25), 1800.0)
	var thump := _tone(90.0, 0.25, "sine", 18.0)
	_add(hit, thump, 0, 0.8)
	_sfx_streams["hit"] = _wav(_normalize(hit))
	var heavy_hit := _lowpass(_noise(0.5), 900.0)
	_add(heavy_hit, _tone(55.0, 0.5, "sine", 8.0), 0, 1.0)
	_sfx_streams["heavy_hit"] = _wav(_normalize(heavy_hit))
	# Whooshes.
	var w := _highpass(_lowpass(_noise(0.3), 2500.0), 300.0)
	for i in w.size():
		w[i] *= sin(PI * i / w.size())
	_sfx_streams["whoosh"] = _wav(_normalize(w, 0.6))
	var heavy_w := _lowpass(_noise(0.45), 1400.0)
	for i in heavy_w.size():
		heavy_w[i] *= sin(PI * i / heavy_w.size())
	_sfx_streams["heavy_whoosh"] = _wav(_normalize(heavy_w, 0.7))
	# Jump / land.
	var jump := _highpass(_lowpass(_noise(0.18), 2200.0), 500.0)
	for i in jump.size():
		jump[i] *= sin(PI * i / jump.size())
	_sfx_streams["jump"] = _wav(_normalize(jump, 0.45))
	var land := _lowpass(_noise(0.3), 700.0)
	_add(land, _tone(70.0, 0.3, "sine", 14.0), 0, 0.9)
	_sfx_streams["land"] = _wav(_normalize(land, 0.6))
	_sfx_streams["land_hard"] = _wav(_normalize(_distort(land, 1.5), 0.8))
	# Dash.
	var dash := _highpass(_lowpass(_noise(0.35), 4000.0), 800.0)
	for i in dash.size():
		var k := float(i) / dash.size()
		dash[i] *= k * k
	_sfx_streams["dash"] = _wav(_normalize(dash, 0.55))
	# Hook.
	var hook := _silence(0.22)
	_add(hook, _tone(300.0, 0.1, "square", 2.0), 0, 0.5)
	_add(hook, _tone(900.0, 0.12, "square", 8.0), 60, 0.4)
	_sfx_streams["hook_fire"] = _wav(_normalize(hook, 0.5))
	var hook_hit := _silence(0.15)
	_add(hook_hit, _tone(1200.0, 0.12, "tri", 20.0), 0, 0.7)
	_add(hook_hit, _noise(0.05), 0, 0.4)
	_sfx_streams["hook_hit"] = _wav(_normalize(hook_hit, 0.5))
	# Wall sounds.
	var wall := _highpass(_lowpass(_noise(0.25), 1600.0), 200.0)
	for i in wall.size():
		wall[i] *= sin(PI * i / wall.size())
	_sfx_streams["walljump"] = _wav(_normalize(wall, 0.5))
	_sfx_streams["slide_loop"] = _wav(_lowpass(_noise(1.0), 900.0), true)
	_sfx_streams["wind_loop"] = _wav(_highpass(_lowpass(_noise(2.0), 1400.0), 250.0), true)
	# Enemy sounds.
	var growl := _tone(95.0, 0.7, "saw", 4.0, 0.25, 11.0)
	growl = _distort(_lowpass(growl, 700.0), 2.0)
	_sfx_streams["growl"] = _wav(_normalize(growl, 0.55))
	var howl := _tone(340.0, 1.0, "saw", 1.6, 0.06, 6.0)
	howl = _lowpass(howl, 2000.0)
	_sfx_streams["howl"] = _wav(_normalize(howl, 0.5))
	var brute_roar := _tone(60.0, 1.1, "square", 2.2, 0.2, 7.0)
	brute_roar = _distort(_lowpass(brute_roar, 400.0), 2.5)
	_sfx_streams["brute_roar"] = _wav(_normalize(brute_roar, 0.65))
	# Slam / shockwave.
	var slam := _lowpass(_noise(0.8), 500.0)
	_add(slam, _tone(42.0, 0.8, "sine", 5.0), 0, 1.2)
	_sfx_streams["slam"] = _wav(_normalize(slam))
	# Distant clang.
	var clang := _tone(174.0, 2.5, "tri", 1.4, 0.015, 2.0)
	clang = _distort(_highpass(_lowpass(clang, 1200.0), 100.0), 1.2)
	_sfx_streams["distant_clang"] = _wav(_normalize(clang, 0.5))
	# UI.
	_sfx_streams["ui_click"] = _wav(_normalize(_tone(600.0, 0.07, "square", 30.0), 0.4))
	_sfx_streams["ui_hover"] = _wav(_normalize(_tone(400.0, 0.05, "sine", 40.0), 0.3))
	# Death of player / stinger.
	var stinger := _tone(110.0, 2.0, "saw", 1.0, 0.1, 3.0)
	stinger = _distort(_lowpass(stinger, 600.0), 3.0)
	_sfx_streams["stinger"] = _wav(_normalize(stinger, 0.7))
	# Style rank up.
	var rank_up := _silence(0.3)
	_add(rank_up, _tone(523.0, 0.15, "tri", 12.0), 0, 0.6)
	_add(rank_up, _tone(784.0, 0.2, "tri", 10.0), 1000, 0.6)
	_sfx_streams["rank_up"] = _wav(_normalize(rank_up, 0.5))


# ------------------------------------------------------------------ file assets

## Real recorded SFX override the synthesized ones where they fit better.
const _FILE_SFX := {
	"jump": "Jump.mp3",
	"land": "Landing.mp3",
	"land_hard": "LandingHeavy.mp3",
	"dash": "Dash.mp3",
	"walljump": "Dodge.wav",
	"hook_fire": "Dodge2.wav",
	"hook_hit": "Ricochet.mp3",
	"whoosh": "PunchSwoosh.wav",
	"slide_loop": "Slide.mp3",
	"howl": "8bitAhh.wav",
}


func _load_file_sfx() -> void:
	for key in _FILE_SFX:
		var path: String = "res://assets/audio/sfx/" + _FILE_SFX[key]
		if not ResourceLoader.exists(path):
			push_warning("Missing SFX file: " + path)
			continue
		var s: AudioStream = load(path)
		if s == null:
			continue
		if key.ends_with("_loop"):
			s.loop = true
		_sfx_streams[key] = s


func _music_stream(which: String) -> AudioStream:
	var path := "res://assets/audio/music/%s.mp3" % which
	if not ResourceLoader.exists(path):
		push_warning("Missing music file: " + path)
		return AudioStreamMP3.new()
	var s: AudioStream = load(path)
	if s:
		s.loop = true
	return s


## Quiet high-frequency stereo static: the "wrong signal" presence of an
## analog-horror entity. Stereo white noise filtered up high, looped.
func make_hiss_player() -> AudioStreamPlayer2D:
	var sec := 2.0
	var n := int(sec * RATE)
	var left := _highpass(_noise(sec), 3600.0)
	var right := _highpass(_noise(sec), 3600.0)
	# Crackle: sparse amplitude spikes so it breathes instead of a flat hiss.
	for ch in [left, right]:
		var t := 0.0
		for i in n:
			t += 1.0 / RATE
			ch[i] *= 0.45 + 0.3 * sin(TAU * t * 0.7)
		var spikes := 26
		for s in spikes:
			var at := _rng.randi_range(0, n - 1)
			var ln := int(RATE * 0.015)
			for k in ln:
				if at + k < n:
					ch[at + k] += sin(TAU * 5200.0 * k / RATE) * exp(-k / float(ln) * 6.0) * 0.5
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	for i in n:
		bytes.encode_s16(i * 4, int(clampf(left[i], -1.0, 1.0) * 12000.0))
		bytes.encode_s16(i * 4 + 2, int(clampf(right[i], -1.0, 1.0) * 12000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = true
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	var p := AudioStreamPlayer2D.new()
	p.stream = w
	p.bus = "SFX"
	p.volume_db = -30.0
	p.max_distance = 12.0
	p.attenuation = 2.0
	return p


func _make_ambient_bed() -> AudioStreamWAV:
	# Very low rumble + air, 8 second loop.
	var out := _silence(8.0)
	var hum := _tone(36.0, 8.0, "sine", 0.0)
	var hum2 := _tone(36.5, 8.0, "saw", 0.0)
	var air := _lowpass(_noise(8.0), 300.0)
	for i in out.size():
		out[i] = hum[i] * 0.5 + hum2[i] * 0.12 + air[i] * 0.25
		out[i] *= 0.8 + 0.2 * sin(TAU * i / out.size() * 2.0)
	return _wav(_normalize(out, 0.5), true)


func _make_music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	add_child(p)
	return p
