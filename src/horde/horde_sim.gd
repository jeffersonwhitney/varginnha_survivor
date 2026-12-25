class_name HordeSim
extends Node

## Host-only horde simulation. Data oriented on purpose: parallel Packed*Arrays,
## zero nodes, zero physics, zero navigation. Rendered through MultiMesh.
## Cost target: 250 enemies at 15 Hz in well under 2 ms.

var map_provider: Node = null          # ProceduralMapGenerator (obstacle queries)

var count: int = 0
var death_count: int = 0
var death_ids: PackedInt32Array = PackedInt32Array()
var death_positions: PackedVector3Array = PackedVector3Array()
var death_archetypes: PackedInt32Array = PackedInt32Array()
var damage_count: int = 0
var damage_player: PackedInt32Array = PackedInt32Array()
var damage_amount: PackedFloat32Array = PackedFloat32Array()
## Attacker position + archetype per pending hit (drives the visible enemy
## attack FX and the "where did this damage come from" HUD indicator).
var damage_from: PackedVector3Array = PackedVector3Array()
var damage_arch: PackedInt32Array = PackedInt32Array()
var last_hit_pos: Vector3 = Vector3.ZERO

# In-flight enemy projectiles (host only): a ranged enemy fires a visible bolt
# that only deals damage when it reaches the player, so dodging is possible.
const PROJ_CAPACITY := 128
var projectile_count: int = 0
var fired_count: int = 0
var fired_from: PackedVector3Array = PackedVector3Array()
var fired_target: PackedVector3Array = PackedVector3Array()
var fired_arch: PackedInt32Array = PackedInt32Array()

var _proj_from: PackedVector3Array = PackedVector3Array()
var _proj_dir: PackedVector3Array = PackedVector3Array()
var _proj_dist: PackedFloat32Array = PackedFloat32Array()
var _proj_travelled: PackedFloat32Array = PackedFloat32Array()
var _proj_damage: PackedFloat32Array = PackedFloat32Array()
var _proj_player: PackedInt32Array = PackedInt32Array()
var _proj_arch: PackedInt32Array = PackedInt32Array()

var _capacity: int = Consts.HORDE_CAPACITY
var _next_id: int = 1
var _archetypes: Array[EnemyArchetype] = []
var _half_extent: float = Consts.ARENA_HALF_EXTENT
var _grid_w: int = 0

# cached per-archetype values (Resource property lookups are too slow in the loop)
var _a_speed: PackedFloat32Array = PackedFloat32Array()
var _a_damage: PackedFloat32Array = PackedFloat32Array()
var _a_range: PackedFloat32Array = PackedFloat32Array()
var _a_interval: PackedFloat32Array = PackedFloat32Array()
var _a_radius: PackedFloat32Array = PackedFloat32Array()
var _a_armor: PackedFloat32Array = PackedFloat32Array()
var _a_max_hp: PackedFloat32Array = PackedFloat32Array()

# enemy slots: valid range is 0 .. count-1 (swap-remove keeps it dense)
var _id: PackedInt32Array = PackedInt32Array()
var _arch: PackedInt32Array = PackedInt32Array()
var _pos: PackedVector3Array = PackedVector3Array()
var _yaw: PackedFloat32Array = PackedFloat32Array()
var _hp: PackedFloat32Array = PackedFloat32Array()
var _attack_cd: PackedFloat32Array = PackedFloat32Array()
var _flash: PackedFloat32Array = PackedFloat32Array()
var _flags: PackedByteArray = PackedByteArray()
var _next: PackedInt32Array = PackedInt32Array()
var _cell_heads: PackedInt32Array = PackedInt32Array()


func setup(archetypes: Array[EnemyArchetype]) -> void:
	_archetypes = archetypes
	var n := archetypes.size()
	_a_speed.resize(n)
	_a_damage.resize(n)
	_a_range.resize(n)
	_a_interval.resize(n)
	_a_radius.resize(n)
	_a_armor.resize(n)
	_a_max_hp.resize(n)
	for i in n:
		var a := archetypes[i]
		_a_speed[i] = a.move_speed
		_a_damage[i] = a.damage
		_a_range[i] = a.attack_range
		_a_interval[i] = maxf(a.attack_interval, 0.05)
		_a_radius[i] = a.body_radius
		_a_armor[i] = clampf(a.armor, 0.0, 0.95)
		_a_max_hp[i] = a.max_hp

	_grid_w = int(ceil((_half_extent * 2.0) / Consts.GRID_CELL_SIZE))
	_cell_heads.resize(_grid_w * _grid_w)
	_cell_heads.fill(-1)

	_id.resize(_capacity)
	_arch.resize(_capacity)
	_pos.resize(_capacity)
	_yaw.resize(_capacity)
	_hp.resize(_capacity)
	_attack_cd.resize(_capacity)
	_flash.resize(_capacity)
	_flags.resize(_capacity)
	_next.resize(_capacity)

	death_ids.resize(_capacity)
	death_positions.resize(_capacity)
	death_archetypes.resize(_capacity)
	damage_player.resize(_capacity)
	damage_amount.resize(_capacity)
	damage_from.resize(_capacity)
	damage_arch.resize(_capacity)

	fired_from.resize(_capacity)
	fired_target.resize(_capacity)
	fired_arch.resize(_capacity)
	_proj_from.resize(PROJ_CAPACITY)
	_proj_dir.resize(PROJ_CAPACITY)
	_proj_dist.resize(PROJ_CAPACITY)
	_proj_travelled.resize(PROJ_CAPACITY)
	_proj_damage.resize(PROJ_CAPACITY)
	_proj_player.resize(PROJ_CAPACITY)
	_proj_arch.resize(PROJ_CAPACITY)


func clear() -> void:
	count = 0
	death_count = 0
	damage_count = 0
	fired_count = 0
	projectile_count = 0


func add(arch_index: int, pos: Vector3) -> int:
	if count >= _capacity or arch_index < 0 or arch_index >= _archetypes.size():
		return -1
	var i := count
	count += 1
	var enemy_id := _next_id
	_next_id = (_next_id + 1) & 0xFFFF
	if _next_id == 0:
		_next_id = 1
	_id[i] = enemy_id
	_arch[i] = arch_index
	_pos[i] = pos
	_yaw[i] = 0.0
	_hp[i] = _a_max_hp[arch_index]
	_attack_cd[i] = 0.0
	_flash[i] = 0.0
	_flags[i] = 0
	_next[i] = -1
	return enemy_id


# ------------------------------------------------------------------ accessors (renderer/snapshot)

func id_at(i: int) -> int:
	return _id[i]


func arch_at(i: int) -> int:
	return _arch[i]


func pos_at(i: int) -> Vector3:
	return _pos[i]


func yaw_at(i: int) -> float:
	return _yaw[i]


func flash_at(i: int) -> float:
	return _flash[i]


func flags_at(i: int) -> int:
	return _flags[i]


func clear_damage() -> void:
	damage_count = 0


func clear_fired() -> void:
	fired_count = 0


func clear_deaths() -> void:
	death_count = 0


# ------------------------------------------------------------------ simulation step

func step(dt: float, players: PackedVector3Array) -> void:
	damage_count = 0
	fired_count = 0
	var n := count
	if n == 0 or players.is_empty():
		if projectile_count > 0:
			_update_projectiles(dt, players)
		return
	_rebuild_grid()

	var player_count := players.size()
	var half := _half_extent
	var cell_size := Consts.GRID_CELL_SIZE
	var grid_w := _grid_w
	var sep_r := Consts.SEPARATION_RADIUS
	var sep_r2 := sep_r * sep_r
	var sep_w := Consts.SEPARATION_WEIGHT
	var max_nb := Consts.SEPARATION_MAX_NEIGHBORS
	var lod2 := Consts.HORDE_LOD_DISTANCE * Consts.HORDE_LOD_DISTANCE
	var obs_cell := Consts.OBSTACLE_CELL_SIZE

	for i in n:
		var p := _pos[i]
		var arch := _arch[i]

		# 1) closest player
		var best := 0
		var best_d2 := 1e30
		for k in player_count:
			var d2 := p.distance_squared_to(players[k])
			if d2 < best_d2:
				best_d2 = d2
				best = k
		var target := players[best]
		var dx := target.x - p.x
		var dz := target.z - p.z
		var dist := sqrt(best_d2)
		var mx := 0.0
		var mz := 0.0
		if dist > 0.0001:
			mx = dx / dist
			mz = dz / dist

		var near := best_d2 < lod2

		# 2) separation from neighbours in the 3x3 grid cells (far enemies use LOD)
		if near:
			var gx := clampi(int((p.x + half) / cell_size), 0, grid_w - 1)
			var gz := clampi(int((p.z + half) / cell_size), 0, grid_w - 1)
			for ox in 3:
				var cx := gx + ox - 1
				if cx < 0 or cx >= grid_w:
					continue
				for oz in 3:
					var cz := gz + oz - 1
					if cz < 0 or cz >= grid_w:
						continue
					var j := _cell_heads[cx + cz * grid_w]
					var checked := 0
					while j != -1 and checked < max_nb:
						if j != i:
							checked += 1
							var jp := _pos[j]
							var jx := p.x - jp.x
							var jz := p.z - jp.z
							var jd2 := jx * jx + jz * jz
							if jd2 < sep_r2 and jd2 > 0.000001:
								var jd := sqrt(jd2)
								var push := (1.0 - jd / sep_r) * sep_w / jd
								mx += jx * push
								mz += jz * push
						j = _next[j]

		# 3) push away from blocking props (circular obstacles from the map)
		if near and map_provider != null:
			var key := Vector2i(
				clampi(int(floor((p.x + half) / obs_cell)), 0, 255),
				clampi(int(floor((p.z + half) / obs_cell)), 0, 255))
			var obstacles: PackedVector4Array = map_provider.get_obstacle_cell(key)
			if not obstacles.is_empty():
				var body_r := _a_radius[arch]
				for o in obstacles:
					var ox2 := p.x - o.x
					var oz2 := p.z - o.y
					var rr := o.z + body_r
					var od2 := ox2 * ox2 + oz2 * oz2
					if od2 < rr * rr and od2 > 0.000001:
						var od := sqrt(od2)
						var w := (rr - od) / rr * 1.8 / od
						mx += ox2 * w
						mz += oz2 * w

		# 4) attack or move
		var atk_range := _a_range[arch]
		if dist <= atk_range:
			_yaw[i] = atan2(dx, dz)
			_attack_cd[i] -= dt
			if _attack_cd[i] <= 0.0:
				_attack_cd[i] = _a_interval[arch]
				if atk_range > Consts.ENEMY_RANGED_MIN_RANGE:
					# Ranged: launch a projectile that travels and only hits on
					# arrival (dodgeable). Melee enemies hit instantly below.
					_launch_projectile(p, target, best, arch)
				else:
					damage_player[damage_count] = best
					damage_amount[damage_count] = _a_damage[arch]
					damage_from[damage_count] = p
					damage_arch[damage_count] = arch
					damage_count += 1
		else:
			var m2 := mx * mx + mz * mz
			if m2 > 0.000001:
				var inv_m := 1.0 / sqrt(m2)
				mx *= inv_m
				mz *= inv_m
			var speed := _a_speed[arch]
			p.x = clampf(p.x + mx * speed * dt, -half, half)
			p.z = clampf(p.z + mz * speed * dt, -half, half)
			_pos[i] = p
			if m2 > 0.000001:
				_yaw[i] = atan2(mx, mz)

		# 5) hit flash decay + render flags (bit0 flash, bit1 attacking)
		var fl := _flash[i]
		if fl > 0.0:
			fl = maxf(0.0, fl - dt)
			_flash[i] = fl
		_flags[i] = (1 if fl > 0.0 else 0) | (2 if dist <= atk_range else 0)

	# Advance the in-flight projectiles and apply damage on arrival.
	_update_projectiles(dt, players)


func _launch_projectile(from: Vector3, target: Vector3, player_idx: int, arch: int) -> void:
	if projectile_count >= PROJ_CAPACITY or fired_count >= fired_from.size():
		return
	var delta := target - from
	var dist := delta.length()
	if dist < 0.001:
		return
	var j := projectile_count
	projectile_count += 1
	_proj_from[j] = from
	_proj_dir[j] = delta / dist
	_proj_dist[j] = dist
	_proj_travelled[j] = 0.0
	_proj_damage[j] = _a_damage[arch]
	_proj_player[j] = player_idx
	_proj_arch[j] = arch
	fired_from[fired_count] = from
	fired_target[fired_count] = target
	fired_arch[fired_count] = arch
	fired_count += 1


func _update_projectiles(dt: float, players: PackedVector3Array) -> void:
	var i := projectile_count - 1
	while i >= 0:
		_proj_travelled[i] += Consts.ENEMY_PROJ_SPEED * dt
		var pos := _proj_from[i] + _proj_dir[i] * minf(_proj_travelled[i], _proj_dist[i])
		var target_idx := _proj_player[i]
		var arrived := _proj_travelled[i] >= _proj_dist[i]
		var hit := target_idx >= 0 and target_idx < players.size() \
			and pos.distance_squared_to(players[target_idx]) <= Consts.ENEMY_PROJ_HIT_RADIUS * Consts.ENEMY_PROJ_HIT_RADIUS
		if hit and damage_count < damage_from.size():
			damage_player[damage_count] = target_idx
			damage_amount[damage_count] = _proj_damage[i]
			# Point the HUD at the shooter, not the impact point.
			damage_from[damage_count] = _proj_from[i]
			damage_arch[damage_count] = _proj_arch[i]
			damage_count += 1
		if hit or arrived:
			var last := projectile_count - 1
			if i != last:
				_proj_from[i] = _proj_from[last]
				_proj_dir[i] = _proj_dir[last]
				_proj_dist[i] = _proj_dist[last]
				_proj_travelled[i] = _proj_travelled[last]
				_proj_damage[i] = _proj_damage[last]
				_proj_player[i] = _proj_player[last]
				_proj_arch[i] = _proj_arch[last]
			projectile_count = last
		i -= 1


func _rebuild_grid() -> void:
	_cell_heads.fill(-1)
	var half := _half_extent
	var cell_size := Consts.GRID_CELL_SIZE
	var grid_w := _grid_w
	for i in count:
		var p := _pos[i]
		var gx := clampi(int((p.x + half) / cell_size), 0, grid_w - 1)
		var gz := clampi(int((p.z + half) / cell_size), 0, grid_w - 1)
		var c := gx + gz * grid_w
		_next[i] = _cell_heads[c]
		_cell_heads[c] = i


# ------------------------------------------------------------------ combat API

## Returns the archetype index when the enemy dies, -1 on a survivable hit and
## -2 when the id is unknown. Deaths are appended to the death_* buffers.
func damage(enemy_id: int, amount: float) -> int:
	for i in count:
		if _id[i] != enemy_id:
			continue
		var arch := _arch[i]
		last_hit_pos = _pos[i]
		_hp[i] -= amount * (1.0 - _a_armor[arch])
		_flash[i] = Consts.HIT_FLASH_TIME
		if _hp[i] <= 0.0:
			_push_death(enemy_id, _pos[i], arch)
			_remove_at(i)
			return arch
		return -1
	return -2


func damage_radius(center: Vector3, radius: float, amount: float, exclude_id: int) -> void:
	var r2 := radius * radius
	var i := count - 1
	while i >= 0:
		if _id[i] != exclude_id:
			var p := _pos[i]
			var dx := p.x - center.x
			var dz := p.z - center.z
			if dx * dx + dz * dz <= r2:
				var arch := _arch[i]
				_hp[i] -= amount * (1.0 - _a_armor[arch])
				_flash[i] = Consts.HIT_FLASH_TIME
				if _hp[i] <= 0.0:
					_push_death(_id[i], p, arch)
					_remove_at(i)
		i -= 1


## `target_count` closest enemies to `origin` within `max_dist`, nearest first.
func find_targets(origin: Vector3, max_dist: float, target_count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := count
	if n == 0 or target_count <= 0:
		return out
	var max_d2 := max_dist * max_dist
	var best_ids: Array[int] = []
	var best_d2: Array[float] = []
	for i in n:
		var p := _pos[i]
		var dx := p.x - origin.x
		var dz := p.z - origin.z
		var d2 := dx * dx + dz * dz
		if d2 > max_d2:
			continue
		var insert_at := best_ids.size()
		for k in best_ids.size():
			if d2 < best_d2[k]:
				insert_at = k
				break
		if insert_at < target_count:
			best_ids.insert(insert_at, _id[i])
			best_d2.insert(insert_at, d2)
			if best_ids.size() > target_count:
				best_ids.pop_back()
				best_d2.pop_back()
	for enemy_id in best_ids:
		out.append(enemy_id)
	return out


func _push_death(enemy_id: int, pos: Vector3, arch: int) -> void:
	if death_count >= _capacity:
		return
	death_ids[death_count] = enemy_id
	death_positions[death_count] = pos
	death_archetypes[death_count] = arch
	death_count += 1


func _remove_at(i: int) -> void:
	var last := count - 1
	if i != last:
		_id[i] = _id[last]
		_arch[i] = _arch[last]
		_pos[i] = _pos[last]
		_yaw[i] = _yaw[last]
		_hp[i] = _hp[last]
		_attack_cd[i] = _attack_cd[last]
		_flash[i] = _flash[last]
		_flags[i] = _flags[last]
		_next[i] = _next[last]
	count = last
