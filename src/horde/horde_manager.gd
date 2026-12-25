extends Node3D

## Host-authoritative horde. Owns the simulation, the wave director, the renderer
## and the snapshot encoder. Clients never simulate: they only decode snapshots.

signal enemy_killed(enemy_id: int, archetype_id: StringName, world_pos: Vector3)

const ENEMY_MODEL_DIR := "res://assets/characters/enemies/"
const ENEMY_MODEL_EXTS := [".glb", ".gltf", ".fbx", ".tscn"]

var sim: HordeSim = null
var renderer: HordeRenderer = null
var spawner: HordeSpawner = null

var wave: int = 1
var time_left: float = 0.0
var progress: float = 0.0
var kills: int = 0

var _archetypes: Array[EnemyArchetype] = []
var _players: Array[Node] = []
var _player_positions: PackedVector3Array = PackedVector3Array()
var _pickups: Node = null
var _sim_accum: float = 0.0
var _snap_accum: float = 0.0
var _running: bool = false


func _ready() -> void:
	_load_archetypes()

	sim = HordeSim.new()
	sim.name = "HordeSim"
	add_child(sim)
	sim.setup(_archetypes)

	renderer = HordeRenderer.new()
	renderer.name = "HordeRenderer"
	add_child(renderer)
	renderer.setup(_archetypes)

	spawner = HordeSpawner.new()
	spawner.name = "HordeSpawner"
	add_child(spawner)


func _load_archetypes() -> void:
	_archetypes.clear()
	var seen: Dictionary = {}
	var files := DirAccess.get_files_at(Consts.DATA_ENEMIES_DIR)
	for f in files:
		var file_name := String(f)
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var res: Resource = load(Consts.DATA_ENEMIES_DIR + file_name)
		if res is EnemyArchetype and not seen.has(res.id):
			seen[res.id] = true
			_archetypes.append(res)
	# Stable order on every peer: archetype indices travel over the network.
	_archetypes.sort_custom(_sort_archetypes)
	_attach_enemy_models()


## Drop-in models: assets/characters/enemies/<archetype id>.<ext> replaces the
## placeholder capsule/box on every peer (same files -> same look).
func _attach_enemy_models() -> void:
	for archetype in _archetypes:
		if archetype.scene != null:
			continue
		for ext in ENEMY_MODEL_EXTS:
			var path: String = ENEMY_MODEL_DIR + String(archetype.id) + String(ext)
			if not ResourceLoader.exists(path):
				continue
			var res: Resource = load(path)
			if res is PackedScene:
				archetype.scene = res as PackedScene
			break


func _sort_archetypes(a: EnemyArchetype, b: EnemyArchetype) -> bool:
	return String(a.id) < String(b.id)


func configure(map_node: Node, pickups_node: Node) -> void:
	_pickups = pickups_node
	if sim != null:
		sim.map_provider = map_node


func add_player(player: Node) -> void:
	_players.append(player)
	_player_positions.resize(_players.size())


func start_run() -> void:
	if not NetworkManager.is_host():
		return
	spawner.setup(_archetypes, Game.run_rng)
	_running = true


## Freezes the simulation (game over / capture). Clients never simulate.
func stop_run() -> void:
	_running = false


func archetype_at(index: int) -> EnemyArchetype:
	if index < 0 or index >= _archetypes.size():
		return null
	return _archetypes[index]


# ------------------------------------------------------------------ host loop

func _physics_process(delta: float) -> void:
	if not _running or not NetworkManager.is_host() or _players.is_empty():
		return
	for i in _players.size():
		var p: Node3D = _players[i]
		_player_positions[i] = p.global_position

	var step := 1.0 / Consts.HORDE_SIM_HZ
	_sim_accum += delta
	while _sim_accum >= step:
		_sim_accum -= step
		sim.step(step, _player_positions)
		_apply_melee_damage()
		spawner.tick(step, sim.count, _player_positions, _spawn_from_spawner)
		wave = spawner.wave
		time_left = spawner.time_left
		progress = spawner.progress

	_snap_accum += delta
	if _snap_accum >= 1.0 / Consts.HORDE_SNAPSHOT_HZ:
		_snap_accum = 0.0
		NetworkManager.broadcast_horde_snapshot(_build_snapshot())


func _process(_delta: float) -> void:
	if NetworkManager.is_host() and sim != null and renderer != null:
		renderer.sync_from_sim(sim)


func _apply_melee_damage() -> void:
	# 1) ranged shots fired this step -> visible bolt (host local + clients).
	for i in sim.fired_count:
		EventBus.enemy_attacked.emit(sim.fired_from[i], sim.fired_target[i], sim.fired_arch[i])
		NetworkManager.broadcast_enemy_attack(sim.fired_from[i], sim.fired_target[i], sim.fired_arch[i])
	sim.clear_fired()

	# 2) landed hits (melee instant + projectiles that reached their target).
	for i in sim.damage_count:
		var idx := sim.damage_player[i]
		if idx < 0 or idx >= _players.size():
			continue
		var p: Node = _players[idx]
		if p == null or not p.has_method("take_damage"):
			continue
		var source: Vector3 = sim.damage_from[i]
		var arch_index: int = sim.damage_arch[i]
		var target_pos: Vector3 = (p as Node3D).global_position
		p.take_damage(sim.damage_amount[i], source)
	sim.clear_damage()


func _spawn_from_spawner(arch_index: int, pos: Vector3) -> void:
	spawn_enemy(arch_index, pos)


func spawn_enemy(arch_index: int, pos: Vector3) -> int:
	if not NetworkManager.is_host():
		return -1
	var enemy_id := sim.add(arch_index, pos)
	if enemy_id < 0:
		return -1
	renderer.add_enemy(enemy_id, arch_index, pos.x, pos.z)
	NetworkManager.broadcast_horde_spawn(enemy_id, arch_index, pos)
	return enemy_id


# ------------------------------------------------------------------ combat API (used by AutoAttackController)

func find_targets(origin: Vector3, max_dist: float, target_count: int) -> PackedInt32Array:
	return sim.find_targets(origin, max_dist, target_count)


## Returns the hit position (used by splash weapons) or Vector3.ZERO.
func apply_damage(enemy_id: int, amount: float, by_peer: int) -> Vector3:
	if not NetworkManager.is_host() or sim == null:
		return Vector3.ZERO
	var arch := sim.damage(enemy_id, amount)
	var hit_pos := sim.last_hit_pos
	if arch >= 0:
		AudioManager.play(&"hit", -10.0, 0.14)
		_drain_deaths(by_peer)
	return hit_pos


func apply_damage_in_radius(center: Vector3, radius: float, amount: float, exclude_id: int, by_peer: int) -> void:
	if not NetworkManager.is_host() or sim == null:
		return
	sim.damage_radius(center, radius, amount, exclude_id)
	_drain_deaths(by_peer)


func _drain_deaths(by_peer: int) -> void:
	for i in sim.death_count:
		var enemy_id := sim.death_ids[i]
		var arch_index := sim.death_archetypes[i]
		var pos := sim.death_positions[i]
		renderer.remove_enemy(enemy_id)
		kills += 1
		AudioManager.play(&"kill", -10.0, 0.12)
		NetworkManager.broadcast_horde_despawn(enemy_id, by_peer)
		var archetype := archetype_at(arch_index)
		if archetype == null:
			continue
		enemy_killed.emit(enemy_id, archetype.id, pos)
		if _pickups != null and _pickups.has_method("drop"):
			_pickups.drop(pos, archetype)
	sim.clear_deaths()


# ------------------------------------------------------------------ snapshot (host -> clients)

## Header: u8 wave, u16 time_left*10, u8 progress*100, u16 count.
## Entry (8 bytes): u16 id, u16 qx, u16 qz, u8 yaw, u8 flags.
func _build_snapshot() -> PackedByteArray:
	var n := sim.count
	var buf := PackedByteArray()
	buf.resize(6 + n * 8)
	buf.encode_u8(0, wave)
	buf.encode_u16(1, clampi(int(round(time_left * 10.0)), 0, 65535))
	buf.encode_u8(3, clampi(int(round(progress * 100.0)), 0, 100))
	buf.encode_u16(4, n)
	var offset := 6
	for i in n:
		var p := sim.pos_at(i)
		buf.encode_u16(offset, sim.id_at(i) & 0xFFFF)
		buf.encode_u16(offset + 2, NetProtocol.world_to_q(p.x, Consts.ARENA_HALF_EXTENT))
		buf.encode_u16(offset + 4, NetProtocol.world_to_q(p.z, Consts.ARENA_HALF_EXTENT))
		buf.encode_u8(offset + 6, NetProtocol.yaw_to_q8(sim.yaw_at(i)))
		buf.encode_u8(offset + 7, sim.flags_at(i))
		offset += 8
	return buf


# ------------------------------------------------------------------ client callbacks (called by the arena)

func on_net_spawn(enemy_id: int, arch_index: int, x: float, z: float) -> void:
	renderer.add_enemy(enemy_id, arch_index, x, z)


func on_net_despawn(enemy_id: int) -> void:
	renderer.remove_enemy(enemy_id)
	kills += 1
	AudioManager.play(&"kill", -12.0, 0.12)


func on_net_snapshot(bytes: PackedByteArray) -> void:
	if bytes.size() < 6:
		return
	wave = bytes.decode_u8(0)
	time_left = float(bytes.decode_u16(1)) / 10.0
	progress = float(bytes.decode_u8(3)) / 100.0
	var count := bytes.decode_u16(4)
	var offset := 6
	var half := Consts.ARENA_HALF_EXTENT
	for i in count:
		if offset + 8 > bytes.size():
			break
		var enemy_id := bytes.decode_u16(offset)
		var x := NetProtocol.q_to_world(bytes.decode_u16(offset + 2), half)
		var z := NetProtocol.q_to_world(bytes.decode_u16(offset + 4), half)
		var yaw := NetProtocol.q8_to_yaw(bytes.decode_u8(offset + 6))
		renderer.update_target(enemy_id, x, z, yaw, bytes.decode_u8(offset + 7))
		offset += 8