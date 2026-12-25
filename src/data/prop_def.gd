class_name PropDef
extends Resource

## Nature prop entry for the procedural map. The FBX is normalized by
## PropMeshCache so `target_height` is always in meters.

@export var id: StringName = &"tree"
@export var scene: PackedScene
@export var target_height: float = 3.2
@export var scale_jitter: Vector2 = Vector2(0.85, 1.15)
@export var collision_radius: float = 0.30
@export var blocking: bool = true
@export var density: float = 2.0        # expected instances per chunk
@export var max_per_chunk: int = 4
@export var cast_shadow: bool = true
@export var is_grass: bool = false
