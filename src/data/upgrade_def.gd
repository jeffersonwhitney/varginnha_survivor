class_name UpgradeDef
extends Resource

## Level-up card definition. Host rolls the cards, the owning client picks one.

enum Rarity { COMMON, RARE, EPIC, LEGENDARY }

@export var id: StringName = &""
@export var title: String = ""
@export_multiline var description: String = ""
@export var rarity: Rarity = Rarity.COMMON
@export var weight: float = 1.0
@export var max_stacks: int = 5

@export_group("Stat mods")
@export var max_hp_add: float = 0.0
@export var move_speed_mult: float = 0.0
@export var damage_mult: float = 0.0
@export var attack_speed_mult: float = 0.0
@export var range_add: float = 0.0
@export var pickup_radius_mult: float = 0.0
@export var armor_add: float = 0.0
@export var regen_per_sec: float = 0.0
@export var grant_weapon_id: StringName = &""


func rarity_color() -> Color:
	match rarity:
		Rarity.COMMON:
			return Color(0.72, 0.78, 0.85)
		Rarity.RARE:
			return Color(0.35, 0.70, 1.00)
		Rarity.EPIC:
			return Color(0.72, 0.45, 1.00)
		_:
			return Color(1.00, 0.72, 0.25)
