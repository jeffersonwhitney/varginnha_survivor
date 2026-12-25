class_name EnemyArchetype
extends Resource

## One row of the horde table. Common enemies are simulated in flat arrays by
## HordeSim and rendered through a MultiMesh per archetype (static low-poly mesh).

enum Tier { SOLDIER, SCIENTIST, HAZMAT, DRONE, VEHICLE }

@export var id: StringName = &"soldier"
@export var tier: Tier = Tier.SOLDIER
@export var mesh: Mesh
## Optional real model (static mesh, no skin). When empty, HordeManager looks for
## assets/characters/enemies/<id>.glb|.gltf|.fbx|.tscn and uses it instead of the
## placeholder `mesh` (height is normalized to the placeholder's height).
@export var scene: PackedScene
@export var max_hp: float = 20.0
@export var move_speed: float = 2.8
@export var damage: float = 8.0
@export var attack_interval: float = 1.0
@export var attack_range: float = 1.6
@export var body_radius: float = 0.4
@export var armor: float = 0.0
@export var xp_value: int = 3
@export var green_crystal_chance: float = 0.6
@export var blue_crystal_chance: float = 0.05
@export var wave_min: int = 1
@export var spawn_weight: float = 1.0
@export var max_instances: int = 64
@export var is_elite: bool = false
@export var color: Color = Color(0.34, 0.37, 0.31)
@export var bob_amplitude: float = 0.06
@export var bob_speed: float = 6.0
