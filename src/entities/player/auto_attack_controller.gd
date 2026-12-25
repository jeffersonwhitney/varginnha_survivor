class_name AutoAttackController
extends Node

## Automatic weapon battery of one ET. Host only: picks targets through the
## horde spatial grid and applies damage. No player input is involved.

var _player: Node3D = null
var _horde: Node = null
var _weapons: Array[WeaponDef] = []
var _cooldowns: PackedFloat32Array = PackedFloat32Array()


func bind(player: Node3D, horde: Node) -> void:
	_player = player
	_horde = horde


## Rebuilds the weapon list from the player's stats, preserving cooldowns of
## weapons that were already equipped.
func refresh_weapons(stats: PlayerStats) -> void:
	var old := {}
	for i in _weapons.size():
		if i < _cooldowns.size():
			old[_weapons[i].id] = _cooldowns[i]
	_weapons.clear()
	_cooldowns = PackedFloat32Array()
	for id in stats.weapon_ids:
		var def := load(Consts.DATA_WEAPONS_DIR + String(id) + ".tres") as WeaponDef
		if def == null:
			continue
		_weapons.append(def)
		_cooldowns.append(float(old.get(def.id, 0.0)))


func _physics_process(delta: float) -> void:
	if _player == null or _horde == null or _weapons.is_empty():
		return
	if _player.is_downed():
		return
	var origin: Vector3 = _player.global_position
	for i in _weapons.size():
		_cooldowns[i] = maxf(0.0, _cooldowns[i] - delta)
		if _cooldowns[i] > 0.0:
			continue
		var weapon := _weapons[i]
		var targets: PackedInt32Array = _horde.find_targets(origin, _range_of(weapon), 1 + weapon.pierce)
		if targets.is_empty():
			continue
		_cooldowns[i] = _cooldown_of(weapon)
		_fire(weapon, targets)


func _fire(weapon: WeaponDef, targets: PackedInt32Array) -> void:
	var damage := weapon.base_damage * (1.0 + _stats().damage_mult)
	var origin: Vector3 = _player.global_position
	var farthest := origin
	var farthest_d := -1.0
	for enemy_id in targets:
		var hit_pos: Vector3 = _horde.apply_damage(enemy_id, damage, _player.peer_id)
		if weapon.splash_radius > 0.0:
			_horde.apply_damage_in_radius(hit_pos, weapon.splash_radius, damage * weapon.splash_ratio, enemy_id, _player.peer_id)
		var d := origin.distance_squared_to(hit_pos)
		if d > farthest_d:
			farthest_d = d
			farthest = hit_pos
	if farthest_d < 0.0:
		return
	# Cosmetic tracer: one event per trigger pull, aimed at the farthest target
	# hit (piercing arcs draw a beam through every target). The host sees it
	# locally; clients get the 9-byte RPC.
	var muzzle := Vector3(origin.x, origin.y + 1.05, origin.z)
	var flat := Vector3(farthest.x - origin.x, 0.0, farthest.z - origin.z)
	if flat.length_squared() > 0.0001:
		muzzle += flat.normalized() * 0.45
	var weapon_index: int = maxi(Consts.WEAPON_IDS.find(weapon.id), 0)
	EventBus.shot_fired.emit(muzzle, farthest, weapon.id)
	NetworkManager.broadcast_shot(muzzle, farthest, weapon_index)


func _stats() -> PlayerStats:
	return _player.stats


func _range_of(weapon: WeaponDef) -> float:
	return weapon.attack_range + _stats().range_add


func _cooldown_of(weapon: WeaponDef) -> float:
	return weapon.base_cooldown / maxf(0.2, 1.0 + _stats().attack_speed_mult)
