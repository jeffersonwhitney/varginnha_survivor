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

@export_group("Projectile VFX")
## 0 = bolt tracer, 1 = arc beam, 2 = plasma orb. Purely cosmetic (see ProjectileFx).
@export var fx_style: int = 0
@export var fx_color: Color = Color(1.0, 0.62, 0.18)
## Travel speed of the visual tracer in m/s (arcs are instant).
@export var fx_speed: float = 70.0
