class_name SmokeReporter
extends Node

## Persistent probe used by tests/net_smoke.gd (see that file for usage).
## Host: hosts, readies, starts, and holds "move_forward" pressed to exercise
## input -> movement -> replication. Client: joins and readies. Both print the
## arena state and compare player positions between two samples.

var role: String = ""
var report_time: float = 12.0

var _elapsed: float = 0.0
var _host_started: bool = false
var _sample: Dictionary = {}
var _sample_taken: bool = false
var _reported: bool = false
var _xp_pushed: bool = false
var _level_ups_seen: int = 0
var _upgrades_applied: int = 0


func _ready() -> void:
	print("[smoke:%s] start" % role)
	NetworkManager.connection_failed.connect(_on_failed)
	NetworkManager.connected_to_host.connect(_on_connected)
	EventBus.level_up_offered.connect(_on_level_up_offered)
	EventBus.upgrade_applied.connect(_on_upgrade_applied)
	if role == "host":
		print("[smoke:host] host_game err=", NetworkManager.host_game(Consts.DEFAULT_PORT))
	else:
		print("[smoke:client] join_game err=", NetworkManager.join_game("127.0.0.1", Consts.DEFAULT_PORT))


## Client side: auto-pick the first card of every offer (validates the pick RPC).
func _on_level_up_offered(player_peer: int, indices: PackedInt32Array) -> void:
	_level_ups_seen += 1
	print("[smoke:%s] level_up_offered peer=%d cards=%s" % [role, player_peer, str(indices)])
	if role == "client" and not indices.is_empty():
		NetworkManager.pick_upgrade(indices[0])


func _on_upgrade_applied(target_peer: int, upgrade_index: int) -> void:
	_upgrades_applied += 1
	var def := UpgradePool.def_by_index(upgrade_index)
	print("[smoke:%s] upgrade_applied peer=%d index=%d (%s)" % [role, target_peer, upgrade_index, def.title if def != null else "?"])


func _on_failed(reason: String) -> void:
	print("[smoke:%s] connection_failed: %s" % [role, reason])


func _on_connected() -> void:
	print("[smoke:client] connected -> ready")
	NetworkManager.set_ready(true)


func _process(delta: float) -> void:
	_elapsed += delta

	if role == "host":
		if _elapsed > 3.0 and not _host_started:
			_host_started = true
			print("[smoke:host] roster=%d -> ready + start" % NetworkManager.roster.size())
			NetworkManager.set_ready(true)
			NetworkManager.request_start_match()
		if _elapsed > 5.0 and _elapsed < 10.0:
			Input.action_press("move_forward")
		elif _elapsed >= 10.0:
			Input.action_release("move_forward")

	if _elapsed > 6.0 and not _sample_taken:
		_sample_taken = true
		_sample = _positions_of_players()

	if role == "host" and _elapsed > 7.0 and not _xp_pushed:
		_xp_pushed = true
		var arena := get_tree().current_scene
		if arena != null and arena.has_method("get_players"):
			var players: Dictionary = arena.get_players()
			for peer_id in players:
				if peer_id == NetworkManager.local_id():
					continue
				print("[smoke:host] pushing 40 xp into remote ET P_%d (exercises level-up RPCs)" % peer_id)
				players[peer_id].add_xp(40)
				break

	if _elapsed >= report_time and not _reported:
		_reported = true
		_report()
		# Freeze gameplay so no new sound starts while the audio server drains,
		# then quit (headless exits otherwise report leaked playbacks).
		get_tree().paused = true
		AudioManager.stop_all()
		get_tree().create_timer(0.25, true, false, true).timeout.connect(func() -> void:
			AudioManager.stop_all()
			get_tree().quit(0))


func _positions_of_players() -> Dictionary:
	var out := {}
	var arena := get_tree().current_scene
	if arena == null or not arena.has_method("get_players"):
		return out
	var players: Dictionary = arena.get_players()
	for peer_id in players:
		out[peer_id] = (players[peer_id] as Node3D).global_position
	return out


func _report() -> void:
	var arena := get_tree().current_scene
	print("[smoke:%s] current_scene=%s" % [role, arena.name if arena != null else "null"])
	if arena == null or not arena.has_method("get_horde"):
		print("[smoke:%s] RESULT: FAIL (arena not loaded)" % role)
		return

	var horde: Node = arena.get_horde()
	var pickups: Node = arena.get_pickups()
	var players: Dictionary = arena.get_players()
	var cam := get_viewport().get_camera_3d()
	print("[smoke:%s] seed=%d players=%d camera=%s" % [role, Game.match_state.map_seed if Game.match_state != null else -1, players.size(), cam.name if cam != null else "null"])
	print("[smoke:%s] wave=%d sim_count=%d render_alive=%d counts=%s crystals=%d" % [role, horde.wave, horde.sim.count, horde.renderer.alive_count(), str(horde.renderer.debug_counts()), pickups.debug_count()])

	for peer_id in players:
		var p: Node3D = players[peer_id]
		var pos := p.global_position
		var moved := ""
		if _sample.has(peer_id):
			var d: Vector3 = pos - _sample[peer_id]
			moved = " moved=%.2f" % d.length()
		print("[smoke:%s]   P_%d pos=(%.2f, %.2f, %.2f) hp=%.0f lv=%d anim=%d%s" % [role, peer_id, pos.x, pos.y, pos.z, p.hp, p.level, p.anim_state, moved])
	print("[smoke:%s] upgrade_pool=%d level_ups_seen=%d upgrades_applied=%d" % [role, UpgradePool.defs().size(), _level_ups_seen, _upgrades_applied])
	if arena.has_method("get_local_player") and arena.get_local_player() != null:
		var local: Node = arena.get_local_player()
		print("[smoke:%s] local stats: dmg=%.2f aspd=%.2f armor=%.2f max_hp=%.0f stacks=%s" % [role, local.stats.damage_mult, local.stats.attack_speed_mult, local.stats.armor, local.stats.max_hp, str(local.stats.upgrade_stacks)])
	print("[smoke:%s] RESULT: OK" % role)
