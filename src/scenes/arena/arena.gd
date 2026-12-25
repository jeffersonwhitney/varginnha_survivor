extends Node3D

## Arena root: builds the world from the synced MatchConfig and wires the network
## callbacks (NetworkManager dispatches by method name on the current scene).

const PLAYER_SCENE := "res://src/entities/player/player.tscn"

@onready var atmosphere: Node3D = $Atmosphere
@onready var map_gen: Node3D = $Map
@onready var players_root: Node3D = $PlayersRoot
@onready var horde: Node3D = $HordeManager
@onready var pickups: Node3D = $Pickups
@onready var camera_rig: Node3D = $CameraRig

var _players: Dictionary = {}
var _player_list: Array[Node] = []
var _local_player: Node = null
var _hud: Hud = null
var _upgrade_select: UpgradeSelect = null
var _pause_overlay: PauseOverlay = null
var _game_over_overlay: GameOverOverlay = null
var _fx: ProjectileFx = null
var _game_over: bool = false
var _positions: PackedVector3Array = PackedVector3Array()


func _ready() -> void:
	var cfg := Game.match_state
	if cfg == null:
		push_error("[arena] loaded without a match config")
		return

	map_gen.setup(cfg.map_seed)
	horde.configure(map_gen, pickups)
	_spawn_players(cfg)
	pickups.start_run()
	horde.start_run()
	_positions.resize(_player_list.size())
	_sync_positions()
	_setup_camera()
	_setup_fx()
	_setup_ui(cfg)
	AudioManager.start_ambience()
	Game.run_active = true


func _process(_delta: float) -> void:
	_sync_positions()


func _physics_process(_delta: float) -> void:
	if _game_over or not NetworkManager.is_host():
		return
	if _check_capture():
		_trigger_capture()


func _sync_positions() -> void:
	for i in _player_list.size():
		_positions[i] = (_player_list[i] as Node3D).global_position
	if map_gen != null:
		map_gen.player_positions = _positions


func _spawn_players(cfg: MatchConfig) -> void:
	var local_id := NetworkManager.local_id()
	var scene := load(PLAYER_SCENE) as PackedScene
	for i in cfg.player_count():
		var peer_id := cfg.peer_ids[i]
		var player: Node3D = scene.instantiate()
		player.name = "P_%d" % peer_id
		player.configure(peer_id, cfg.slots[i], cfg.loadouts[i])
		player.position = _slot_spawn_position(cfg.slots[i])
		players_root.add_child(player)
		_player_list.append(player)
		_players[peer_id] = player
		horde.add_player(player)
		pickups.add_player(player)
		player.bind_horde(horde)
		if peer_id == local_id:
			_local_player = player
	if _local_player == null and not _player_list.is_empty():
		_local_player = _player_list[0]


func _slot_spawn_position(slot: int) -> Vector3:
	var angle := TAU * float(slot) / float(Consts.MAX_PLAYERS) + PI * 0.25
	return Vector3(cos(angle) * Consts.PLAYER_SPAWN_RADIUS, 0.05, sin(angle) * Consts.PLAYER_SPAWN_RADIUS)


func _setup_camera() -> void:
	if _local_player != null:
		camera_rig.set_target(_local_player)


func _setup_fx() -> void:
	_fx = ProjectileFx.new()
	_fx.name = "ProjectileFx"
	add_child(_fx)
	EventBus.shot_fired.connect(_fx.spawn_shot)
	EventBus.enemy_attacked.connect(_on_enemy_attacked)


## Enemy attack visual: ranged archetypes (attack_range > 2 m: drone, APC) fire
## a red bolt, melee ones show a quick slash. Cosmetic only.
func _on_enemy_attacked(origin: Vector3, target: Vector3, archetype_index: int) -> void:
	if _fx == null:
		return
	var archetype: EnemyArchetype = horde.archetype_at(archetype_index)
	var ranged := archetype != null and archetype.attack_range > Consts.ENEMY_RANGED_MIN_RANGE
	var color := Color(1.0, 0.30, 0.22)
	if archetype != null:
		match archetype.tier:
			EnemyArchetype.Tier.DRONE:
				color = Color(1.0, 0.42, 0.22)
			EnemyArchetype.Tier.VEHICLE:
				color = Color(1.0, 0.56, 0.18)
			_:
				pass
	_fx.spawn_enemy_attack(origin, target, ranged, color)
	AudioManager.play(&"enemy_shot" if ranged else &"enemy_slash", -9.0, 0.10)


func _setup_ui(cfg: MatchConfig) -> void:
	_hud = Hud.new()
	_hud.name = "Hud"
	add_child(_hud)
	_hud.setup(self, cfg)

	_upgrade_select = UpgradeSelect.new()
	_upgrade_select.name = "UpgradeSelect"
	add_child(_upgrade_select)

	_pause_overlay = PauseOverlay.new()
	_pause_overlay.name = "PauseOverlay"
	add_child(_pause_overlay)

	_game_over_overlay = GameOverOverlay.new()
	_game_over_overlay.name = "GameOverOverlay"
	add_child(_game_over_overlay)


# ------------------------------------------------------------------ pause / capture

func open_pause() -> void:
	if _game_over or _pause_overlay == null:
		return
	_pause_overlay.open()


## Host rule: offline a single down is the capture; online the squad is captured
## when every ET is down at the same time (a lone down still revives).
func _check_capture() -> bool:
	if _player_list.is_empty():
		return false
	if not NetworkManager.is_online():
		for p in _player_list:
			if p.peer_id == NetworkManager.local_id() and p.is_downed():
				return true
		return false
	if _player_list.size() < 2:
		return _player_list[0].is_downed()
	for p in _player_list:
		if not p.is_downed():
			return false
	return true


func _trigger_capture() -> void:
	if _game_over:
		return
	_apply_game_over()
	NetworkManager.broadcast_game_over()


## Client side of the capture (called through NetworkManager -> arena).
func on_game_over() -> void:
	_apply_game_over()


func _apply_game_over() -> void:
	if _game_over:
		return
	_game_over = true
	if _pause_overlay != null:
		_pause_overlay.close()
	horde.stop_run()
	Game.run_active = false
	NetworkManager.match_running = false
	var stats := {
		"wave": int(horde.wave),
		"time": Game.run_time,
		"kills": int(horde.kills),
		"level": int(_local_player.level) if _local_player != null else 1,
		"seed": Game.match_state.map_seed if Game.match_state != null else 0,
	}
	AudioManager.play(&"game_over", 0.0, 0.0)
	EventBus.game_over.emit(stats)


# ------------------------------------------------------------------ NetworkManager callbacks

func on_horde_spawn(enemy_id: int, arch_index: int, x: float, z: float) -> void:
	horde.on_net_spawn(enemy_id, arch_index, x, z)


func on_horde_despawn(enemy_id: int, _by_peer: int) -> void:
	horde.on_net_despawn(enemy_id)


func on_horde_snapshot(bytes: PackedByteArray) -> void:
	horde.on_net_snapshot(bytes)


func on_crystal_snapshot(bytes: PackedByteArray) -> void:
	pickups.on_net_snapshot(bytes)


func on_crystal_taken(crystal_id: int, by_peer: int) -> void:
	pickups.on_net_taken(crystal_id, by_peer)


func apply_upgrade_for(peer_id: int, upgrade_index: int) -> void:
	var player: Node = _players.get(peer_id, null)
	if player != null:
		player.apply_upgrade_index(upgrade_index)


# ------------------------------------------------------------------ accessors (HUD / minimap)

func get_players() -> Dictionary:
	return _players


func get_horde() -> Node:
	return horde


func get_pickups() -> Node:
	return pickups


func get_local_player() -> Node:
	return _local_player


func get_fx() -> ProjectileFx:
	return _fx


func is_game_over() -> bool:
	return _game_over
