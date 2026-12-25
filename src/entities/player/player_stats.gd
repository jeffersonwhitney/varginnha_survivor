class_name PlayerStats
extends RefCounted

## Host-side stat block of one ET. Multipliers are accumulated additively on top
## of the base values so the result never depends on upgrade pick order.

var level: int = 1
var xp: int = 0
var xp_to_next: int = 10

var max_hp: float = Consts.PLAYER_MAX_HP
var move_speed: float = Consts.PLAYER_SPEED
var damage_mult: float = 0.0
var attack_speed_mult: float = 0.0
var range_add: float = 0.0
var pickup_radius_mult: float = 0.0
var armor: float = 0.0
var regen_per_sec: float = 0.0

var weapon_ids: Array[StringName] = []
var upgrade_stacks: Dictionary = {}
var _bonus_move_speed: float = 0.0


func _init(starting_weapon: StringName = &"pulse_rifle") -> void:
	xp_to_next = XpCurve.xp_for_level(level)
	weapon_ids = [starting_weapon]


func add_xp(amount: int) -> int:
	xp += amount
	var gained := 0
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		gained += 1
		xp_to_next = XpCurve.xp_for_level(level)
	return gained


func apply_upgrade(def: UpgradeDef) -> void:
	if def == null:
		return
	upgrade_stacks[def.id] = int(upgrade_stacks.get(def.id, 0)) + 1
	max_hp += def.max_hp_add
	damage_mult += def.damage_mult
	attack_speed_mult += def.attack_speed_mult
	range_add += def.range_add
	pickup_radius_mult += def.pickup_radius_mult
	armor = clampf(armor + def.armor_add, 0.0, 0.85)
	regen_per_sec += def.regen_per_sec
	_bonus_move_speed += def.move_speed_mult
	move_speed = Consts.PLAYER_SPEED * (1.0 + _bonus_move_speed)
	if def.grant_weapon_id != &"" and not weapon_ids.has(def.grant_weapon_id):
		weapon_ids.append(def.grant_weapon_id)


func pickup_radius() -> float:
	return Consts.PLAYER_PICKUP_RADIUS * (1.0 + pickup_radius_mult)
