extends Node

## Autoload `NetworkManager`: owns the ENet peer, the lobby roster, the synced
## match config and every RPC in the game. Gameplay nodes never declare RPCs;
## they call the wrappers below and receive callbacks on the arena node.

signal roster_changed()
signal connected_to_host()
signal connection_failed(reason: String)
signal connection_lost()
signal match_begin()

var roster: PlayerRoster = PlayerRoster.new()
var local_loadout: LoadoutConfig = LoadoutConfig.new()
var local_display_name: String = "ET"
var host_port: int = Consts.DEFAULT_PORT
var match_running: bool = false

var _inputs: Dictionary = {}                  # peer_id -> PlayerInputState (host only)
var _last_input: PlayerInputState = PlayerInputState.new()
var _input_accum: float = 0.0
var _input_sequence: int = 0
var _pending_name: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	randomize()
	local_display_name = "ET-%02d" % (randi() % 100)


func is_host() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or not (peer is ENetMultiplayerPeer):
		return true
	var enet := peer as ENetMultiplayerPeer
	if enet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return false
	return enet.get_unique_id() == 1


func local_id() -> int:
	var peer := multiplayer.multiplayer_peer
	if peer == null or not (peer is ENetMultiplayerPeer):
		return 1
	var enet := peer as ENetMultiplayerPeer
	if enet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return 1
	return enet.get_unique_id()


func is_online() -> bool:
	return multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


# ------------------------------------------------------------------ lifecycle

func host_game(port: int = Consts.DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, Consts.MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	host_port = port
	roster = PlayerRoster.new()
	var entry := roster.add(local_id(), local_display_name, local_loadout)
	entry.loadout = local_loadout
	roster_changed.emit()
	return OK


func join_game(address: String, port: int = Consts.DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	host_port = port
	roster = PlayerRoster.new()
	return OK


func leave() -> void:
	match_running = false
	_inputs.clear()
	var peer := multiplayer.multiplayer_peer
	if peer != null and peer is ENetMultiplayerPeer:
		(peer as ENetMultiplayerPeer).close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	roster = PlayerRoster.new()


func set_local_loadout(loadout: LoadoutConfig) -> void:
	local_loadout = loadout
	if is_host():
		var e := roster.get_entry(local_id())
		if e != null:
			e.loadout = loadout
			e.display_name = loadout.display_name
		_broadcast_roster()
		roster_changed.emit()
	elif is_online():
		rpc_id(1, "_c2s_loadout", local_display_name, loadout.encode())


func set_ready(ready: bool) -> void:
	if is_host():
		var e := roster.get_entry(local_id())
		if e != null:
			e.ready = ready
		_broadcast_roster()
		roster_changed.emit()
	elif is_online():
		rpc_id(1, "_c2s_ready", ready)


func request_start_match() -> void:
	if not is_host() or not roster.all_ready():
		return
	rpc("_s2c_match_start", _build_match_config().encode())


## Offline quick start from the menu ("JOGAR"): no ENet peer, no RPCs. The
## local peer is the host and the whole simulation runs in-process.
func start_solo() -> void:
	leave()
	roster = PlayerRoster.new()
	var entry := roster.add(local_id(), local_display_name, local_loadout)
	entry.ready = true
	var cfg := _build_match_config()
	match_running = true
	_inputs.clear()
	match_begin.emit()
	Game.begin_match(cfg)


## Fresh map seed + frozen roster snapshot shared by every peer.
func _build_match_config() -> MatchConfig:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var cfg := MatchConfig.new()
	cfg.map_seed = rng.randi() & 0x7FFFFFFF
	cfg.mode = &"waves"
	for e in roster.entries:
		cfg.peer_ids.append(e.peer_id)
		cfg.slots.append(e.slot)
		cfg.display_names.append(e.display_name)
		cfg.loadouts.append(e.loadout if e.loadout != null else LoadoutConfig.new())
	return cfg


# ------------------------------------------------------------------ connection callbacks

func _on_connected_to_server() -> void:
	# Client -> host handshake: name + loadout travel once, here.
	rpc_id(1, "_c2s_hello", local_display_name, local_loadout.encode())
	connected_to_host.emit()


func _on_connection_failed() -> void:
	connection_failed.emit("Nao foi possivel conectar ao host.")


func _on_server_disconnected() -> void:
	match_running = false
	connection_lost.emit()


func _on_peer_connected(_peer_id: int) -> void:
	# The peer identifies itself with _c2s_hello right after connecting.
	pass


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_host():
		return
	roster.remove(peer_id)
	_inputs.erase(peer_id)
	_broadcast_roster()
	roster_changed.emit()


func _broadcast_roster() -> void:
	if is_host() and is_online():
		rpc("_s2c_roster", roster.encode())


# ------------------------------------------------------------------ control RPCs

@rpc("any_peer", "call_remote", "reliable", Consts.CH_CONTROL)
func _c2s_hello(display_name: String, loadout_bytes: PackedByteArray) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if roster.is_full() and not roster.has(sender):
		rpc_id(sender, "_s2c_denied", "Sala cheia: maximo de 5 ETs.")
		return
	var entry := roster.add(sender, display_name, LoadoutConfig.decode(loadout_bytes))
	entry.ready = false
	_broadcast_roster()
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable", Consts.CH_CONTROL)
func _c2s_loadout(display_name: String, loadout_bytes: PackedByteArray) -> void:
	if not is_host():
		return
	var entry := roster.get_entry(multiplayer.get_remote_sender_id())
	if entry == null:
		return
	entry.display_name = display_name
	entry.loadout = LoadoutConfig.decode(loadout_bytes)
	_broadcast_roster()
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable", Consts.CH_CONTROL)
func _c2s_ready(ready: bool) -> void:
	if not is_host():
		return
	var entry := roster.get_entry(multiplayer.get_remote_sender_id())
	if entry == null:
		return
	entry.ready = ready
	_broadcast_roster()
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable", Consts.CH_CONTROL)
func _s2c_roster(roster_bytes: PackedByteArray) -> void:
	roster = PlayerRoster.from_bytes(roster_bytes)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable", Consts.CH_CONTROL)
func _s2c_denied(reason: String) -> void:
	connection_failed.emit(reason)


@rpc("authority", "call_local", "reliable", Consts.CH_CONTROL)
func _s2c_match_start(config_bytes: PackedByteArray) -> void:
	var cfg := MatchConfig.decode(config_bytes)
	match_running = true
	_inputs.clear()
	match_begin.emit()
	Game.begin_match(cfg)


# ------------------------------------------------------------------ player input

func _physics_process(delta: float) -> void:
	if not match_running:
		return
	_input_accum += delta
	var interval := 1.0 / Consts.INPUT_SEND_HZ
	if _input_accum < interval:
		return
	_input_accum -= interval

	var state := PlayerInputState.new()
	state.move_dir = _sample_move_dir()
	state.dash = Input.is_action_pressed("dash")
	state.interact = Input.is_action_pressed("interact")
	_input_sequence = (_input_sequence + 1) & 0xFFFF
	state.sequence = _input_sequence
	_last_input = state
	if is_host():
		_inputs[local_id()] = state
	elif is_online():
		rpc_id(1, "_c2s_input", state.encode())


@rpc("any_peer", "call_remote", "unreliable_ordered", Consts.CH_INPUT)
func _c2s_input(input_bytes: PackedByteArray) -> void:
	if not is_host():
		return
	_inputs[multiplayer.get_remote_sender_id()] = PlayerInputState.decode(input_bytes)


func get_input_for(peer_id: int) -> PlayerInputState:
	var state: PlayerInputState = _inputs.get(peer_id, null)
	if state == null:
		return _last_input if peer_id == local_id() else PlayerInputState.new()
	return state


func _sample_move_dir() -> Vector2:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return Vector2.ZERO
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if iv.length_squared() < 0.0001:
		return Vector2.ZERO
	var right := cam.global_transform.basis.x
	right.y = 0.0
	var forward := -cam.global_transform.basis.z
	forward.y = 0.0
	if right.length_squared() < 0.0001 or forward.length_squared() < 0.0001:
		return Vector2.ZERO
	right = right.normalized()
	forward = forward.normalized()
	# Input.get_vector() gives y = -1 when moving forward.
	var world := right * iv.x + forward * (-iv.y)
	var out := Vector2(world.x, world.z)
	if out.length_squared() > 0.0001:
		out = out.normalized()
	return out


# ------------------------------------------------------------------ level up / upgrades

func send_level_up(target_peer: int, upgrade_indices: PackedInt32Array) -> void:
	if not is_host():
		return
	if target_peer == local_id():
		EventBus.level_up_offered.emit(target_peer, upgrade_indices)
	else:
		rpc_id(target_peer, "_s2c_level_up", upgrade_indices)


@rpc("authority", "call_remote", "reliable", Consts.CH_EVENT)
func _s2c_level_up(upgrade_indices: PackedInt32Array) -> void:
	EventBus.level_up_offered.emit(local_id(), upgrade_indices)


func pick_upgrade(upgrade_index: int) -> void:
	if is_host():
		var arena := _run_node(&"apply_upgrade_for")
		if arena != null:
			arena.apply_upgrade_for(local_id(), upgrade_index)
	elif is_online():
		rpc_id(1, "_c2s_pick_upgrade", upgrade_index)


@rpc("any_peer", "call_remote", "reliable", Consts.CH_CONTROL)
func _c2s_pick_upgrade(upgrade_index: int) -> void:
	if not is_host():
		return
	var arena := _run_node(&"apply_upgrade_for")
	if arena != null:
		arena.apply_upgrade_for(multiplayer.get_remote_sender_id(), upgrade_index)


func broadcast_upgrade_applied(target_peer: int, upgrade_index: int) -> void:
	if not is_host():
		return
	EventBus.upgrade_applied.emit(target_peer, upgrade_index)
	if is_online():
		rpc("_s2c_upgrade_applied", target_peer, upgrade_index)


@rpc("authority", "call_remote", "reliable", Consts.CH_EVENT)
func _s2c_upgrade_applied(target_peer: int, upgrade_index: int) -> void:
	EventBus.upgrade_applied.emit(target_peer, upgrade_index)


# ------------------------------------------------------------------ horde transport (host -> clients)

func broadcast_horde_spawn(enemy_id: int, archetype_index: int, pos: Vector3) -> void:
	if is_host() and is_online():
		rpc("_s2c_horde_spawn", enemy_id, archetype_index, pos.x, pos.z)


@rpc("authority", "call_remote", "reliable", Consts.CH_EVENT)
func _s2c_horde_spawn(enemy_id: int, archetype_index: int, x: float, z: float) -> void:
	var arena := _run_node(&"on_horde_spawn")
	if arena != null:
		arena.on_horde_spawn(enemy_id, archetype_index, x, z)


func broadcast_horde_despawn(enemy_id: int, by_peer: int) -> void:
	if is_host() and is_online():
		rpc("_s2c_horde_despawn", enemy_id, by_peer)


@rpc("authority", "call_remote", "reliable", Consts.CH_EVENT)
func _s2c_horde_despawn(enemy_id: int, by_peer: int) -> void:
	var arena := _run_node(&"on_horde_despawn")
	if arena != null:
		arena.on_horde_despawn(enemy_id, by_peer)


func broadcast_horde_snapshot(snapshot: PackedByteArray) -> void:
	if is_host() and is_online():
		rpc("_s2c_horde_snapshot", snapshot)


@rpc("authority", "call_remote", "unreliable", Consts.CH_STATE)
func _s2c_horde_snapshot(snapshot: PackedByteArray) -> void:
	var arena := _run_node(&"on_horde_snapshot")
	if arena != null:
		arena.on_horde_snapshot(snapshot)


# ------------------------------------------------------------------ crystal transport

func broadcast_crystal_snapshot(snapshot: PackedByteArray) -> void:
	if is_host() and is_online():
		rpc("_s2c_crystal_snapshot", snapshot)


@rpc("authority", "call_remote", "unreliable", Consts.CH_STATE)
func _s2c_crystal_snapshot(snapshot: PackedByteArray) -> void:
	var arena := _run_node(&"on_crystal_snapshot")
	if arena != null:
		arena.on_crystal_snapshot(snapshot)


func broadcast_crystal_taken(crystal_id: int, by_peer: int) -> void:
	if is_host() and is_online():
		rpc("_s2c_crystal_taken", crystal_id, by_peer)


@rpc("authority", "call_remote", "reliable", Consts.CH_EVENT)
func _s2c_crystal_taken(crystal_id: int, by_peer: int) -> void:
	var arena := _run_node(&"on_crystal_taken")
	if arena != null:
		arena.on_crystal_taken(crystal_id, by_peer)


# ------------------------------------------------------------------ projectile fx / game over

## Cosmetic tracer: 9 bytes (u8 weapon index + 4 quantized positions) on the
## unreliable state channel. Host emits EventBus.shot_fired locally; clients get
## this RPC. Gameplay never waits for it.
func broadcast_shot(origin: Vector3, target: Vector3, weapon_index: int) -> void:
	if not is_host() or not is_online():
		return
	var half := Consts.ARENA_HALF_EXTENT
	var buf := PackedByteArray()
	buf.resize(9)
	buf.encode_u8(0, clampi(weapon_index, 0, 255))
	buf.encode_u16(1, NetProtocol.world_to_q(origin.x, half))
	buf.encode_u16(3, NetProtocol.world_to_q(origin.z, half))
	buf.encode_u16(5, NetProtocol.world_to_q(target.x, half))
	buf.encode_u16(7, NetProtocol.world_to_q(target.z, half))
	rpc("_s2c_shot", buf)


@rpc("authority", "call_remote", "unreliable", Consts.CH_STATE)
func _s2c_shot(bytes: PackedByteArray) -> void:
	if bytes.size() < 9:
		return
	var half := Consts.ARENA_HALF_EXTENT
	var widx := bytes.decode_u8(0)
	var weapon_id: StringName = Consts.WEAPON_IDS[widx] if widx < Consts.WEAPON_IDS.size() else Consts.WEAPON_IDS[0]
	var origin := Vector3(NetProtocol.q_to_world(bytes.decode_u16(1), half), 1.0, NetProtocol.q_to_world(bytes.decode_u16(3), half))
	var target := Vector3(NetProtocol.q_to_world(bytes.decode_u16(5), half), 0.85, NetProtocol.q_to_world(bytes.decode_u16(7), half))
	EventBus.shot_fired.emit(origin, target, weapon_id)


## Cosmetic enemy attack: 9 bytes (u8 archetype index + 4 quantized positions) on
## the unreliable state channel. Host emits EventBus.enemy_attacked locally;
## clients get this RPC and emit the same signal.
func broadcast_enemy_attack(origin: Vector3, target: Vector3, archetype_index: int) -> void:
	if not is_host() or not is_online():
		return
	var half := Consts.ARENA_HALF_EXTENT
	var buf := PackedByteArray()
	buf.resize(9)
	buf.encode_u8(0, clampi(archetype_index, 0, 255))
	buf.encode_u16(1, NetProtocol.world_to_q(origin.x, half))
	buf.encode_u16(3, NetProtocol.world_to_q(origin.z, half))
	buf.encode_u16(5, NetProtocol.world_to_q(target.x, half))
	buf.encode_u16(7, NetProtocol.world_to_q(target.z, half))
	rpc("_s2c_enemy_attack", buf)


@rpc("authority", "call_remote", "unreliable", Consts.CH_STATE)
func _s2c_enemy_attack(bytes: PackedByteArray) -> void:
	if bytes.size() < 9:
		return
	var half := Consts.ARENA_HALF_EXTENT
	var arch := bytes.decode_u8(0)
	var origin := Vector3(NetProtocol.q_to_world(bytes.decode_u16(1), half), 1.0, NetProtocol.q_to_world(bytes.decode_u16(3), half))
	var target := Vector3(NetProtocol.q_to_world(bytes.decode_u16(5), half), 0.95, NetProtocol.q_to_world(bytes.decode_u16(7), half))
	EventBus.enemy_attacked.emit(origin, target, arch)


## Host decided the squad was captured (solo down or every ET downed at once).
func broadcast_game_over() -> void:
	if not is_host():
		return
	if is_online():
		rpc("_s2c_game_over")


@rpc("authority", "call_remote", "reliable", Consts.CH_EVENT)
func _s2c_game_over() -> void:
	var arena := _run_node(&"on_game_over")
	if arena != null:
		arena.on_game_over()


func _run_node(method: StringName) -> Node:
	var node := get_tree().current_scene
	if node != null and node.has_method(method):
		return node
	return null
