extends Node3D

## Night-time Varginha atmosphere: dark sky, dense exponential fog and a weak
## blue moonlight. Volumetric fog stays off by default (GPU cost); the radial
## visibility around the ETs comes from their personal OmniLight3D.

@export var fog_density: float = 0.022
@export var ambient_energy: float = 0.35
@export var moon_energy: float = 0.45
@export var glow_intensity: float = 0.7
@export var volumetric_fog: bool = false


func _ready() -> void:
	_setup_environment()
	_setup_moon()


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.018, 0.028)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.28, 0.36)
	env.ambient_light_energy = ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_ACES

	env.glow_enabled = true
	env.glow_intensity = glow_intensity
	env.glow_bloom = 0.15

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.09, 0.13, 0.18)
	env.fog_density = fog_density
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


func _setup_moon() -> void:
	var moon := DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	moon.light_color = Color(0.62, 0.72, 0.95)
	moon.light_energy = moon_energy
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 40.0
	add_child(moon)
