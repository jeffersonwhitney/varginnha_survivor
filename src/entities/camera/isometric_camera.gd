extends Node3D

## Fixed-angle orthographic camera that follows the local ET. Tuned to the
## reference render: steep "strategy" angle (-50 deg pitch) with a close zoom
## (~12 m of world height on screen) instead of the old distant 20 m view.

@export var follow_speed: float = 9.0
@export var ortho_size: float = 12.0
@export var distance: float = 60.0
@export var pitch_degrees: float = -50.0
@export var yaw_degrees: float = 45.0

var _target: Node3D = null
var _camera: Camera3D = null


func _ready() -> void:
	rotation_degrees = Vector3(pitch_degrees, yaw_degrees, 0.0)
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = ortho_size
	_camera.near = 0.05
	_camera.far = distance * 2.0
	_camera.position = Vector3(0.0, 0.0, distance)
	_camera.current = true
	add_child(_camera)


func set_target(node: Node3D) -> void:
	_target = node
	if node != null:
		var pos := node.global_position
		global_position = Vector3(pos.x, 0.0, pos.z)


func _process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var pos: Vector3 = _target.global_position
	if _target.has_method("get_visual_position"):
		pos = _target.get_visual_position()
	var goal := Vector3(pos.x, 0.0, pos.z)
	# Frame-rate independent smoothing so the camera trails the ET softly.
	global_position = global_position.lerp(goal, 1.0 - exp(-follow_speed * delta))
