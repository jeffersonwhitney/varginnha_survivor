class_name WeaponDef
extends Resource

## Automatic weapon definition. All weapons fire without player input; target
## selection is done by AutoAttackController on the host.

@export var id: StringName = &"pulse_rifle"
@export var display_name: String = "Pulse Rifle"
@export var base_damage: float = 12.0
@export var base_cooldown: float = 0.35
@export var attack_range: float = 12.0
@export var pierce: int = 0             # extra targets hit per shot
@export var splash_radius: float = 0.0  # 0 = no splash
@export var splash_ratio: float = 0.6
