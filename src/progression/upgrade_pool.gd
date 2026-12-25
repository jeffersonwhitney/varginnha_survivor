class_name UpgradePool
extends RefCounted

## Deterministic registry of UpgradeDef resources. Order is sorted by id so an
## index means the same card on every peer (the host sends indices, not names).

static var _defs: Array[UpgradeDef] = []
static var _loaded: bool = false


static func defs() -> Array[UpgradeDef]:
	if not _loaded:
		_load_defs()
	return _defs


static func _load_defs() -> void:
	_loaded = true
	_defs.clear()
	var seen: Dictionary = {}
	var files := DirAccess.get_files_at(Consts.DATA_UPGRADES_DIR)
	for f in files:
		var file_name := String(f)
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var res: Resource = load(Consts.DATA_UPGRADES_DIR + file_name)
		if res is UpgradeDef and not seen.has(res.id):
			seen[res.id] = true
			_defs.append(res)
	_defs.sort_custom(_sort_by_id)


static func _sort_by_id(a: UpgradeDef, b: UpgradeDef) -> bool:
	return String(a.id) < String(b.id)


static func index_of(id: StringName) -> int:
	var all := defs()
	for i in all.size():
		if all[i].id == id:
			return i
	return -1


static func def_by_index(index: int) -> UpgradeDef:
	var all := defs()
	if index < 0 or index >= all.size():
		return null
	return all[index]


## Weighted roll of `count` distinct cards that still have stacks left.
static func roll_indices(count: int, stats: PlayerStats, rng: RandomNumberGenerator) -> PackedInt32Array:
	var all := defs()
	var pool: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	for i in all.size():
		var d := all[i]
		if int(stats.upgrade_stacks.get(d.id, 0)) >= d.max_stacks:
			continue
		pool.append(i)
		weights.append(maxf(d.weight, 0.001))

	var out := PackedInt32Array()
	var picks: int = mini(count, pool.size())
	for n in picks:
		var total := 0.0
		for w in weights:
			total += w
		var r := rng.randf() * total
		var chosen := weights.size() - 1
		for k in weights.size():
			r -= weights[k]
			if r <= 0.0:
				chosen = k
				break
		out.append(pool[chosen])
		pool.remove_at(chosen)
		weights.remove_at(chosen)
	return out
