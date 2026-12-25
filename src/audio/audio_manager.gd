extends Node

## Autoload `AudioManager`: small SFX mixer on top of the procedural sound pack.
##   1. buses "SFX" and "Ambience" are created at boot (children of Master)
##   2. one-shot voice pool, non-positional (Slice 0 has no 3D audio)
##   3. per-sound throttling so a 250-enemy horde cannot flood the mixer
##   4. `res://assets/audio/<id>.wav|.ogg` overrides the synthesized stream
## Volumes live in `user://audio.cfg`.

const VOICES := 14
const OVERRIDE_DIR := "res://assets/audio/"
const OVERRIDE_EXTS := [".wav", ".ogg"]
const CONFIG_PATH := "user://audio.cfg"
const BUSES := ["SFX", "Ambience"]

## Minimum milliseconds between two plays of the same id (0 = no limit).
const THROTTLE_MS := {
	&"shoot_pulse": 55, &"shoot_arc": 60, &"shoot_plasma": 70,
	&"hit": 45, &"kill": 45, &"hurt": 200, &"crystal": 45, &"crystal_blue": 60,
	&"enemy_shot": 70, &"enemy_slash": 90,
	&"ui_hover": 40, &"ui_click": 30,
}

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _last_ms: Dictionary = {}
var _ambience: AudioStreamPlayer = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_buses()
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "Voice%02d" % i
		voice.bus = &"SFX"
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(voice)
		_voices.append(voice)
	_ambience = AudioStreamPlayer.new()
	_ambience.name = "Ambience"
	_ambience.bus = &"Ambience"
	_ambience.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ambience)
	load_volumes()


func _setup_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")


## Release every playback before the tree shuts down so headless runs do not
## report leaked audio objects on quit.
func _exit_tree() -> void:
	for voice in _voices:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream = null
	if _ambience != null and is_instance_valid(_ambience):
		_ambience.stop()
		_ambience.stream = null
	_streams.clear()


# ------------------------------------------------------------------ playback

func play(id: StringName, volume_db: float = 0.0, pitch_jitter: float = 0.06) -> void:
	var stream := _stream(id)
	if stream == null:
		return
	var now := Time.get_ticks_msec()
	var throttle: int = int(THROTTLE_MS.get(id, 0))
	if throttle > 0 and now - int(_last_ms.get(id, -100000)) < throttle:
		return
	_last_ms[id] = now
	var voice := _free_voice()
	if voice == null:
		return
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	voice.play()


func start_ambience() -> void:
	var stream := _stream(&"ambience")
	if stream == null:
		return
	if _ambience.stream == stream and _ambience.playing:
		return
	_ambience.stream = stream
	_ambience.volume_db = -6.0
	_ambience.play()


func stop_ambience() -> void:
	_ambience.stop()


## Stops every voice and the ambience (called before quitting headless tests so
## no audio playback is alive when the process exits).
func stop_all() -> void:
	for voice in _voices:
		if is_instance_valid(voice):
			voice.stop()
	if _ambience != null and is_instance_valid(_ambience):
		_ambience.stop()


func _free_voice() -> AudioStreamPlayer:
	for i in VOICES:
		_next_voice = (_next_voice + 1) % VOICES
		if not _voices[_next_voice].playing:
			return _voices[_next_voice]
	if _voices.is_empty():
		return null
	_next_voice = (_next_voice + 1) % VOICES
	return _voices[_next_voice]


func _stream(id: StringName) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var stream: AudioStream = null
	for ext in OVERRIDE_EXTS:
		var path: String = OVERRIDE_DIR + String(id) + String(ext)
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
			if stream != null:
				break
	if stream == null:
		stream = SfxSynth.make(id)
	_streams[id] = stream
	return stream


# ------------------------------------------------------------------ volumes

func set_bus_volume(bus: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	var v := clampf(linear, 0.0, 1.5)
	AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))
	save_volumes()


func get_bus_volume(bus: StringName) -> float:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return 1.0
	if AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


func save_volumes() -> void:
	var cfg := ConfigFile.new()
	for bus in ["Master"] + BUSES:
		cfg.set_value("volumes", bus, get_bus_volume(bus))
	cfg.save(CONFIG_PATH)


func load_volumes() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	for bus in ["Master"] + BUSES:
		var v: float = float(cfg.get_value("volumes", bus, 1.0))
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		AudioServer.set_bus_mute(idx, v <= 0.001)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))
