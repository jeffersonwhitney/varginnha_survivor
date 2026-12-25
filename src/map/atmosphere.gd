extends Node3D

## Day/night cycle + Varginha night atmosphere. The phase is derived from the
## synced map seed and the shared run clock (Game.run_time), so host and clients
## always show the same time of day without sending a single extra byte.
##   0.00 sunrise · 0.25 noon · 0.50 sunset · 0.75 midnight
## Night keeps the dark forest mood (fog + blue moonlight + glow); day is sunlit.
## Volumetric fog stays off (GPU cost); the local read comes from the ET light.

@export var cycle_seconds: float = 300.0
@export var start_phase: float = 0.40
@export var volumetric_fog: bool = false

const DAY := {
	"ambient_color": Color(0.58, 0.64, 0.72), "ambient_energy": 0.90,
	"fog_color": Color(0.60, 0.68, 0.78), "fog_density": 0.0045,
	"bg": Color(0.38, 0.55, 0.76), "glow": 0.45, "exposure": 1.0,
	"sun_color": Color(1.0, 0.96, 0.88), "sun_energy": 1.65, "moon_energy": 0.0,
}
const DUSK := {
	"ambient_color": Color(0.50, 0.42, 0.44), "ambient_energy": 0.62,
	"fog_color": Color(0.44, 0.33, 0.32), "fog_density": 0.010,
	"bg": Color(0.20, 0.14, 0.20), "glow": 0.90, "exposure": 1.08,
	"sun_color": Color(1.0, 0.52, 0.26), "sun_energy": 0.70, "moon_energy": 0.28,
}
const NIGHT := {
	"ambient_color": Color(0.30, 0.36, 0.46), "ambient_energy": 0.55,
	"fog_color": Color(0.14, 0.19, 0.26), "fog_density": 0.013,
	"bg": Color(0.03, 0.045, 0.07), "glow": 0.85, "exposure": 1.15,
	"sun_color": Color(1.0, 0.55, 0.32), "sun_energy": 0.0, "moon_energy": 0.95,
}

var _env: Environment = null
var _sun: DirectionalLight3D = null
var _moon: DirectionalLight3D = null
var _phase_offset: float = 0.0
var _accum: float = 0.0
var _last_phase: float = -1.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int((Game.match_state.map_seed if Game.match_state != null else 1) & 0x7FFFFFFF)
	_phase_offset = fposmod(start_phase + rng.randf_range(-0.02, 0.02), 1.0)
	_setup_environment()
	_setup_lights()
	_apply_phase(current_phase())


func current_phase() -> float:
	if cycle_seconds <= 0.001:
		return _phase_offset
	return fposmod(_phase_offset + Game.run_time / cycle_seconds, 1.0)


func _process(delta: float) -> void:
	_accum += delta
	if _accum < 0.1:
		return
	_accum = 0.0
	var phase := current_phase()
	if absf(phase - _last_phase) < 0.0005 and _last_phase >= 0.0:
		return
	_apply_phase(phase)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = NIGHT["bg"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NIGHT["ambient_color"]
	env.ambient_light_energy = NIGHT["ambient_energy"]
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = NIGHT["exposure"]

	env.glow_enabled = true
	env.glow_intensity = NIGHT["glow"]
	env.glow_bloom = 0.15

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = NIGHT["fog_color"]
	env.fog_density = NIGHT["fog_density"]
	env.fog_sky_affect = 0.4

	env.volumetric_fog_enabled = volumetric_fog
	env.volumetric_fog_density = 0.03
	env.volumetric_fog_albedo = Color(0.55, 0.62, 0.72)
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_anisotropy = 0.4

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	_env = env


func _setup_lights() -> void:
	_moon = DirectionalLight3D.new()
	_moon.name = "MoonLight"
	_moon.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	_moon.light_color = Color(0.62, 0.72, 0.95)
	_moon.light_energy = NIGHT["moon_energy"]
	_moon.shadow_enabled = true
	_moon.directional_shadow_max_distance = 40.0
	add_child(_moon)

	_sun = DirectionalLight3D.new()
	_sun.name = "SunLight"
	_sun.rotation_degrees = Vector3(-60.0, 35.0, 0.0)
	_sun.light_color = DAY["sun_color"]
	_sun.light_energy = 0.0
	_sun.shadow_enabled = false
	_sun.directional_shadow_max_distance = 40.0
	add_child(_sun)


## phase in [0, 1): 0 sunrise, 0.25 noon, 0.5 sunset, 0.75 midnight.
func _apply_phase(phase: float) -> void:
	_last_phase = phase
	var elev := sin(TAU * phase)   # -1 midnight .. +1 noon
	var a: Dictionary
	var b: Dictionary
	var t := 0.0
	if elev >= 0.25:
		a = DAY
		b = DAY
		t = 0.0
	elif elev >= 0.0:
		a = DUSK
		b = DAY
		t = elev / 0.25
	elif elev >= -0.18:
		a = NIGHT
		b = DUSK
		t = (elev + 0.18) / 0.18
	else:
		a = NIGHT
		b = NIGHT
		t = 0.0
	if _env == null:
		return
	_env.ambient_light_color = (a["ambient_color"] as Color).lerp(b["ambient_color"], t)
	_env.ambient_light_energy = lerpf(a["ambient_energy"], b["ambient_energy"], t)
	_env.fog_light_color = (a["fog_color"] as Color).lerp(b["fog_color"], t)
	_env.fog_density = lerpf(a["fog_density"], b["fog_density"], t)
	_env.background_color = (a["bg"] as Color).lerp(b["bg"], t)
	_env.glow_intensity = lerpf(a["glow"], b["glow"], t)
	_env.tonemap_exposure = lerpf(a["exposure"], b["exposure"], t)
	if _moon != null:
		_moon.light_energy = lerpf(a["moon_energy"], b["moon_energy"], t)
		_moon.shadow_enabled = _moon.light_energy > 0.05
	if _sun != null:
		_sun.light_color = (a["sun_color"] as Color).lerp(b["sun_color"], t)
		_sun.light_energy = lerpf(a["sun_energy"], b["sun_energy"], t)
		var pitch := -lerpf(9.0, 64.0, clampf(elev, 0.0, 1.0))
		_sun.rotation_degrees = Vector3(pitch, 35.0, 0.0)
		_sun.shadow_enabled = _sun.light_energy > 0.08

