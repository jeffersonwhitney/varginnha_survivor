class_name CharacterPreview
extends SubViewportContainer

## Live 3D preview of the ET for the PERSONAGEM tab. Own SubViewport/world,
## orthographic camera, key + accent lights and the real player.tscn scene, so
## colour presets and accessories look exactly like in game. Drag with the left
## mouse button to rotate; slowly auto-rotates otherwise.

const PLAYER_SCENE := "res://src/entities/player/player.tscn"
const AUTO_SPEED := 0.45
const DRAG_SPEED := 0.012

var _viewport: SubViewport = null
var _player: Node3D = null
var _yaw: float = 0.5
var _dragging: bool = false


func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(280.0, 340.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_build_viewport()


func _build_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "PreviewViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.52, 0.60)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.12
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_viewport.add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
	key.light_color = Color(1.0, 0.96, 0.90)
	key.light_energy = 1.5
	key.shadow_enabled = false
	_viewport.add_child(key)

	var rim := OmniLight3D.new()
	rim.position = Vector3(-0.9, 1.5, -1.1)
	rim.light_color = Color(0.55, 1.0, 0.75)
	rim.light_energy = 2.4
	rim.omni_range = 5.0
	rim.shadow_enabled = false
	_viewport.add_child(rim)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.0
	camera.near = 0.05
	camera.far = 30.0
	_viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.05, 3.2), Vector3(0.0, 0.86, 0.0), Vector3.UP)
	camera.current = true

	# Small dark disc so the ET feels grounded on the panel.
	var disc := CylinderMesh.new()
	disc.top_radius = 0.78
	disc.bottom_radius = 0.86
	disc.height = 0.05
	disc.radial_segments = 28
	disc.rings = 1
	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.10, 0.14, 0.13)
	disc_mat.roughness = 0.9
	var disc_node := MeshInstance3D.new()
	disc_node.mesh = disc
	disc_node.material_override = disc_mat
	disc_node.position = Vector3(0.0, -0.03, 0.0)
	disc_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(disc_node)


## Rebuilds the previewed ET from a loadout (colour preset + accessory list).
func set_loadout(loadout: LoadoutConfig) -> void:
	if _viewport == null:
		return
	if _player != null and is_instance_valid(_player):
		_player.queue_free()
		_player = null
	if loadout == null or not ResourceLoader.exists(PLAYER_SCENE):
		return
	var scene := load(PLAYER_SCENE) as PackedScene
	var instance := scene.instantiate() as Node3D
	instance.name = "PreviewET"
	instance.configure(1, 0, loadout)
	# Preview only: no movement/gravity simulation, just the visuals.
	instance.set_physics_process(false)
	instance.rotation.y = _yaw
	_viewport.add_child(instance)
	_player = instance


func _process(delta: float) -> void:
	if not _dragging:
		_yaw += delta * AUTO_SPEED
	if _player != null and is_instance_valid(_player):
		# Player._process copies rotation.y into the (top_level) visual pivot.
		_player.rotation.y = _yaw


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_yaw -= (event as InputEventMouseMotion).relative.x * DRAG_SPEED
		accept_event()
