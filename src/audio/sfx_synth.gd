class_name SfxSynth
extends RefCounted

## Procedural sound pack. Every SFX id is synthesized into an AudioStreamWAV at
## runtime (16-bit mono, 22050 Hz) so the repo carries no binary audio and there
## is no import step. AudioManager checks `res://assets/audio/<id>.wav|.ogg`
## first, so a real sound pack can replace any id later without code changes.

const RATE := 22050

const IDS: Array[StringName] = [
	&"shoot_pulse", &"shoot_arc", &"shoot_plasma", &"hit", &"kill", &"hurt",
	&"enemy_shot", &"enemy_slash",
	&"crystal", &"crystal_blue", &"level_up", &"upgrade_pick", &"wave_start",
	&"player_down", &"game_over", &"ui_click", &"ui_hover", &"ambience",
]


static func make(id: StringName) -> AudioStreamWAV:
	match id:
		&"shoot_pulse":
			return _shoot_pulse()
		&"shoot_arc":
			return _shoot_arc()
		&"shoot_plasma":
			return _shoot_plasma()
		&"hit":
			return _hit()
		&"kill":
			return _kill()
		&"hurt":
			return _hurt()
		&"enemy_shot":
			return _enemy_shot()
		&"enemy_slash":
			return _enemy_slash()
		&"crystal":
			return _crystal()
		&"crystal_blue":
			return _crystal_blue()
		&"level_up":
			return _level_up()
		&"upgrade_pick":
			return _upgrade_pick()
		&"wave_start":
			return _wave_start()
		&"player_down":
			return _player_down()
		&"game_over":
			return _game_over()
		&"ui_click":
			return _ui_click()
		&"ui_hover":
			return _ui_hover()
		&"ambience":
			return _ambience()
	return null


# ------------------------------------------------------------------ synthesis helpers

static func _buf(duration: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(maxi(1, int(duration * RATE)))
	return b


## shape: 0 sine, 1 saw, 2 square, 3 triangle. Pitch sweeps f0 -> f1.
static func _tone(buf: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, amp: float, decay_power: float = 2.0, shape: int = 0, attack: float = 0.004) -> void:
	var i0 := int(start * RATE)
	var n := int(dur * RATE)
	if n <= 0:
		return
	var atk := int(maxf(attack, 0.0) * RATE)
	var phase := 0.0
	for i in n:
		var idx := i0 + i
		if idx >= buf.size():
			break
		var t := float(i) / float(n)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(RATE)
		var env := pow(1.0 - t, decay_power)
		if atk > 0 and i < atk:
			env *= float(i) / float(atk)
		var cyc := fposmod(phase / TAU, 1.0)
		var s := 0.0
		match shape:
			1:
				s = cyc * 2.0 - 1.0
			2:
				s = 1.0 if cyc < 0.5 else -1.0
			3:
				s = absf(cyc * 4.0 - 2.0) - 1.0
			_:
				s = sin(phase)
		buf[idx] += s * amp * env


## One-pole low-passed white noise burst (lp 1.0 = bright, 0.05 = rumble).
static func _noise(buf: PackedFloat32Array, start: float, dur: float, amp: float, decay_power: float = 2.0, lp: float = 0.6, seed_value: int = 7, attack: float = 0.002) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var i0 := int(start * RATE)
	var n := int(dur * RATE)
	if n <= 0:
		return
	var atk := int(maxf(attack, 0.0) * RATE)
	var y := 0.0
	for i in n:
		var idx := i0 + i
		if idx >= buf.size():
			break
		var t := float(i) / float(n)
		var x := rng.randf_range(-1.0, 1.0)
		y += (x - y) * lp
		var env := pow(1.0 - t, decay_power)
		if atk > 0 and i < atk:
			env *= float(i) / float(atk)
		buf[idx] += y * amp * env


static func _to_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var peak := 0.0
	for i in samples.size():
		peak = maxf(peak, absf(samples[i]))
	var gain := 0.9 / peak if peak > 0.0001 else 0.0
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(round(clampf(samples[i] * gain, -1.0, 1.0) * 32000.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


# ------------------------------------------------------------------ sound bank

static func _shoot_pulse() -> AudioStreamWAV:
	var buf := _buf(0.14)
	_tone(buf, 0.0, 0.13, 1500.0, 340.0, 0.40, 2.6, 1)
	_tone(buf, 0.0, 0.10, 720.0, 200.0, 0.22, 2.0, 2)
	_noise(buf, 0.0, 0.035, 0.30, 2.0, 0.92, 11)
	return _to_wav(buf)


static func _shoot_arc() -> AudioStreamWAV:
	var buf := _buf(0.18)
	_tone(buf, 0.0, 0.16, 1900.0, 760.0, 0.26, 1.6, 2)
	_tone(buf, 0.0, 0.16, 950.0, 420.0, 0.22, 2.2, 3)
	_noise(buf, 0.0, 0.17, 0.26, 1.5, 0.86, 23)
	_noise(buf, 0.04, 0.12, 0.18, 2.4, 0.95, 29)
	return _to_wav(buf)


static func _shoot_plasma() -> AudioStreamWAV:
	var buf := _buf(0.30)
	_tone(buf, 0.0, 0.28, 540.0, 110.0, 0.50, 1.6, 0)
	_tone(buf, 0.0, 0.24, 270.0, 70.0, 0.26, 1.8, 3)
	_noise(buf, 0.0, 0.26, 0.16, 1.4, 0.22, 41, 0.03)
	return _to_wav(buf)


static func _hit() -> AudioStreamWAV:
	var buf := _buf(0.06)
	_noise(buf, 0.0, 0.055, 0.42, 3.0, 0.70, 53)
	_tone(buf, 0.0, 0.05, 420.0, 180.0, 0.22, 3.0, 3)
	return _to_wav(buf)


static func _kill() -> AudioStreamWAV:
	var buf := _buf(0.22)
	_tone(buf, 0.0, 0.20, 780.0, 150.0, 0.38, 1.8, 3)
	_noise(buf, 0.0, 0.14, 0.24, 2.4, 0.55, 67)
	_tone(buf, 0.02, 0.16, 390.0, 90.0, 0.18, 2.2, 1)
	return _to_wav(buf)


static func _hurt() -> AudioStreamWAV:
	var buf := _buf(0.30)
	_tone(buf, 0.0, 0.28, 200.0, 62.0, 0.46, 1.4, 1)
	_tone(buf, 0.0, 0.24, 100.0, 48.0, 0.34, 1.6, 2)
	_noise(buf, 0.0, 0.22, 0.30, 1.6, 0.16, 71)
	return _to_wav(buf)


## Enemy rifle shot: lower and duller than the ET pulse rifle so both read apart.
static func _enemy_shot() -> AudioStreamWAV:
	var buf := _buf(0.16)
	_tone(buf, 0.0, 0.15, 820.0, 235.0, 0.42, 2.2, 1)
	_tone(buf, 0.0, 0.12, 410.0, 150.0, 0.24, 2.0, 2)
	_noise(buf, 0.0, 0.045, 0.24, 2.2, 0.85, 131)
	return _to_wav(buf)


## Enemy melee swing: short band-limited whoosh.
static func _enemy_slash() -> AudioStreamWAV:
	var buf := _buf(0.15)
	_noise(buf, 0.0, 0.14, 0.36, 1.8, 0.76, 137, 0.02)
	_tone(buf, 0.0, 0.10, 300.0, 120.0, 0.22, 2.4, 3)
	return _to_wav(buf)


static func _crystal() -> AudioStreamWAV:
	var buf := _buf(0.10)
	_tone(buf, 0.0, 0.08, 1240.0, 1860.0, 0.34, 2.4, 0, 0.002)
	_tone(buf, 0.03, 0.07, 1860.0, 2500.0, 0.22, 2.6, 0, 0.002)
	return _to_wav(buf)


static func _crystal_blue() -> AudioStreamWAV:
	var buf := _buf(0.22)
	_tone(buf, 0.0, 0.09, 880.0, 880.0, 0.30, 2.2, 0, 0.002)
	_tone(buf, 0.05, 0.09, 1320.0, 1320.0, 0.28, 2.2, 0, 0.002)
	_tone(buf, 0.10, 0.11, 1760.0, 1760.0, 0.26, 2.0, 0, 0.002)
	return _to_wav(buf)


static func _level_up() -> AudioStreamWAV:
	var buf := _buf(0.62)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for i in notes.size():
		var start := float(i) * 0.10
		_tone(buf, start, 0.34, notes[i], notes[i], 0.32, 1.8, 3, 0.004)
		_tone(buf, start, 0.30, notes[i] * 2.0, notes[i] * 2.0, 0.12, 2.4, 0, 0.004)
	_noise(buf, 0.32, 0.28, 0.10, 1.6, 0.9, 83, 0.05)
	return _to_wav(buf)


static func _upgrade_pick() -> AudioStreamWAV:
	var buf := _buf(0.26)
	_tone(buf, 0.0, 0.08, 880.0, 1046.5, 0.34, 2.0, 3, 0.002)
	_tone(buf, 0.07, 0.18, 1174.7, 1568.0, 0.34, 2.0, 0, 0.003)
	_noise(buf, 0.0, 0.03, 0.16, 2.6, 0.92, 89)
	return _to_wav(buf)


static func _wave_start() -> AudioStreamWAV:
	var buf := _buf(0.80)
	_tone(buf, 0.0, 0.76, 118.0, 104.0, 0.34, 1.2, 1, 0.06)
	_tone(buf, 0.0, 0.76, 59.0, 52.0, 0.38, 1.2, 0, 0.08)
	_noise(buf, 0.10, 0.62, 0.18, 1.4, 0.16, 97, 0.22)
	_tone(buf, 0.32, 0.42, 236.0, 208.0, 0.16, 1.4, 3, 0.05)
	return _to_wav(buf)


static func _player_down() -> AudioStreamWAV:
	var buf := _buf(0.70)
	_tone(buf, 0.0, 0.66, 340.0, 52.0, 0.46, 1.2, 1, 0.01)
	_tone(buf, 0.0, 0.60, 170.0, 40.0, 0.30, 1.4, 2, 0.01)
	_noise(buf, 0.05, 0.50, 0.26, 1.2, 0.14, 101, 0.05)
	return _to_wav(buf)


static func _game_over() -> AudioStreamWAV:
	var buf := _buf(1.10)
	_tone(buf, 0.0, 0.42, 233.0, 208.0, 0.34, 1.2, 1, 0.02)
	_tone(buf, 0.30, 0.42, 196.0, 174.0, 0.32, 1.2, 1, 0.02)
	_tone(buf, 0.60, 0.48, 155.0, 98.0, 0.34, 1.0, 1, 0.02)
	_tone(buf, 0.0, 1.05, 58.0, 44.0, 0.36, 0.9, 0, 0.05)
	_noise(buf, 0.0, 1.0, 0.22, 0.9, 0.10, 113, 0.2)
	return _to_wav(buf)


static func _ui_click() -> AudioStreamWAV:
	var buf := _buf(0.05)
	_tone(buf, 0.0, 0.045, 920.0, 560.0, 0.34, 3.0, 0, 0.001)
	_noise(buf, 0.0, 0.02, 0.16, 3.0, 0.9, 127)
	return _to_wav(buf)


static func _ui_hover() -> AudioStreamWAV:
	var buf := _buf(0.035)
	_tone(buf, 0.0, 0.032, 1380.0, 1200.0, 0.20, 3.0, 0, 0.002)
	return _to_wav(buf)


## 5 s seamless loop: low-passed wind + two detuned drones with a slow LFO.
static func _ambience() -> AudioStreamWAV:
	var total := 5.0
	var fade := 0.5
	var raw := _buf(total + fade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var y := 0.0
	var y2 := 0.0
	var n := raw.size()
	for i in n:
		var x := rng.randf_range(-1.0, 1.0)
		y += (x - y) * 0.035
		y2 += (y - y2) * 0.08
		var t := float(i) / float(RATE)
		var lfo := 0.62 + 0.38 * sin(TAU * t / 4.5)
		var wind := y2 * 1.6 * lfo
		var drone := sin(TAU * 55.0 * t) * 0.10 + sin(TAU * 82.5 * t + 0.7) * 0.05
		raw[i] = wind * 0.55 + drone * lfo
	var fade_n := int(fade * RATE)
	var out := PackedFloat32Array()
	out.resize(n - fade_n)
	for i in out.size():
		if i < fade_n:
			var k := float(i) / float(fade_n)
			out[i] = raw[i] * k + raw[n - fade_n + i] * (1.0 - k)
		else:
			out[i] = raw[i]
	return _to_wav(out, true)

