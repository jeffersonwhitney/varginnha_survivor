class_name SoloReporter
extends Node

## Persistent probe used by tests/solo_smoke.gd (it lives on the tree root so it
## survives the menu <-> arena scene changes).
##   menu -> JOGAR (solo) -> hit flash -> level-up card (offline pause) ->
##   capture (game over overlay + pause) -> JOGAR NOVAMENTE (new seed) ->
##   back to menu.
## Prints PASS/FAIL per step and exits with code 0 (all pass) or 1.

const TIMEOUT := 20.0

var _t: float = 0.0
var _step: int = 0
var _steps: Array = []
var _fails: Array[String] = []
var _seed_first: int = 0
var _game_over_stats: Dictionary = {}
var _game_over_count: int = 0
var _paused_after_xp: bool = false
var _picked_cards: int = 0
var _damaged_events: int = 0
var _damaged_from: Vector3 = Vector3.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.game_over.connect(_on_game_over)
	EventBus.player_damaged.connect(_on_player_damaged)
	_steps = [
		{"t": 0.6, "name": "menu built with splash", "fn": _step_menu},
		{"t": 0.9, "name": "renderer snaps new enemies to their spawn point", "fn": _step_renderer_snap},
		{"t": 1.2, "name": "start solo", "fn": _step_start_solo},
		{"t": 2.2, "name": "arena running (1 ET, horde, fx)", "fn": _step_arena},
		{"t": 2.4, "name": "hit flash triggers", "fn": _step_hit},
		{"t": 2.48, "name": "hurt_serial replicated + shader hurt > 0", "fn": _step_hit_check},
		{"t": 2.9, "name": "level up pauses offline + cards open", "fn": _step_level_up},
		{"t": 3.5, "name": "pick every queued card -> unpaused", "fn": _step_pick_cards},
		{"t": 4.1, "name": "projectile fx pipeline", "fn": _step_fx},
		{"t": 4.7, "name": "kill local ET -> capture", "fn": _step_kill},
		{"t": 5.4, "name": "game over overlay + paused + horde stopped", "fn": _step_game_over},
		{"t": 6.0, "name": "retry match", "fn": _step_retry},
		{"t": 7.0, "name": "fresh arena, new seed, unpaused", "fn": _step_retry_check},
		{"t": 7.6, "name": "leave to menu", "fn": _step_leave},
		{"t": 8.4, "name": "menu restored, unpaused", "fn": _step_final},
	]


func _on_game_over(stats: Dictionary) -> void:
	_game_over_count += 1
	_game_over_stats = stats


func _on_player_damaged(player_peer: int, from_pos: Vector3) -> void:
	if player_peer != NetworkManager.local_id():
		return
	_damaged_events += 1
	_damaged_from = from_pos


func _process(delta: float) -> void:
	_t += delta
	if _t >= TIMEOUT:
		print("[solo] RESULT: FAIL (timeout at step %d/%d)" % [_step, _steps.size()])
		get_tree().quit(1)
		return
	while _step < _steps.size() and _t >= float(_steps[_step]["t"]):
		var step: Dictionary = _steps[_step]
		_step += 1
		(step["fn"] as Callable).call(step["name"])


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		print("[solo] PASS  %s %s" % [label, detail])
	else:
		print("[solo] FAIL  %s %s" % [label, detail])
		_fails.append(label)


func _arena() -> Node:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("get_players"):
		return scene
	return null


func _menu() -> Node:
	var scene := get_tree().current_scene
	if scene != null:
		return scene.get_node_or_null("MainMenu")
	return null


func _step_menu(label: String) -> void:
	_check(label, _menu() != null)


## Regression for the "enemies fly in from the map centre" bug: a freshly added
## enemy must render at its spawn point on the very first frame.
func _step_renderer_snap(label: String) -> void:
	var archetypes: Array[EnemyArchetype] = []
	for f in DirAccess.get_files_at(Consts.DATA_ENEMIES_DIR):
		var file_name := String(f)
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var res: Resource = load(Consts.DATA_ENEMIES_DIR + file_name)
		if res is EnemyArchetype:
			archetypes.append(res as EnemyArchetype)
	archetypes.sort_custom(func(a: EnemyArchetype, b: EnemyArchetype) -> bool: return String(a.id) < String(b.id))
	var renderer := HordeRenderer.new()
	add_child(renderer)
	renderer.setup(archetypes)
	renderer.add_enemy(1, 0, 20.0, -6.0)
	var positions := renderer.get_display_positions()
	var ok := positions.size() == 1 and absf(positions[0].x - 20.0) < 0.01 and absf(positions[0].z + 6.0) < 0.01
	_check(label, ok, "pos=%s archetypes=%d" % [str(positions[0]) if positions.size() > 0 else "none", archetypes.size()])
	renderer.queue_free()


func _step_start_solo(_label: String) -> void:
	NetworkManager.start_solo()


func _step_arena(label: String) -> void:
	var arena := _arena()
	_check(label, arena != null)
	if arena == null:
		return
	_seed_first = Game.match_state.map_seed
	var players: Dictionary = arena.get_players()
	var horde: Node = arena.get_horde()
	_check("arena", players.size() == 1 and horde != null and arena.get_fx() != null, "players=%d seed=%d" % [players.size(), _seed_first])


func _step_hit(_label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var local: Node = arena.get_local_player()
	# Attacker 10 m away so the HUD damage indicator has a real direction.
	local.take_damage(5.0, Vector3(8.0, 0.0, -6.0))


func _step_hit_check(label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var local: Node = arena.get_local_player()
	var hurt_param := -1.0
	if local._skin_material != null:
		hurt_param = float(local._skin_material.get_shader_parameter("hurt"))
	var hud := arena.get_node_or_null("Hud")
	var indicator: DamageIndicator = hud._damage_indicator if hud != null else null
	var indicator_ok: bool = indicator != null and indicator.visible and indicator._hits.size() > 0
	var from_ok := absf(_damaged_from.x - 8.0) < 0.01 and absf(_damaged_from.z + 6.0) < 0.01
	_check(label, int(local.hurt_serial) == 1 and local.hp < local.max_hp and hurt_param > 0.0 and _damaged_events == 1 and from_ok and indicator_ok,
		"serial=%d hp=%.0f hurt=%.2f damaged=%d from=%s indicator=%s" % [int(local.hurt_serial), local.hp, hurt_param, _damaged_events, str(_damaged_from), str(indicator_ok)])


func _step_level_up(_label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var local: Node = arena.get_local_player()
	local.add_xp(40)
	_paused_after_xp = get_tree().paused
	var select := arena.get_node_or_null("UpgradeSelect")
	var is_open: bool = select != null and select._open
	_check("level up", _paused_after_xp and is_open, "paused=%s open=%s" % [str(_paused_after_xp), str(is_open)])


func _step_pick_cards(label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var select := arena.get_node_or_null("UpgradeSelect")
	var guard := 0
	while select != null and select._queue.size() > 0 and guard < 12:
		guard += 1
		var indices: PackedInt32Array = select._current_indices
		if indices.is_empty():
			break
		# Same path as clicking a card: pick + advance the queue.
		select._on_card_pressed(indices[0])
		_picked_cards += 1
	var local: Node = arena.get_local_player()
	_check(label, not get_tree().paused and _picked_cards > 0 and not local.stats.upgrade_stacks.is_empty(), "cards=%d stacks=%s paused=%s" % [_picked_cards, str(local.stats.upgrade_stacks), str(get_tree().paused)])


func _step_fx(label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var fx: ProjectileFx = arena.get_fx()
	var before := fx.spawn_count()
	var local: Node = arena.get_local_player()
	var from: Vector3 = local.global_position + Vector3(0.0, 1.0, 0.0)
	EventBus.shot_fired.emit(from, from + Vector3(5.0, 0.0, 2.0), &"pulse_rifle")
	EventBus.shot_fired.emit(from, from + Vector3(-6.0, 0.0, 1.0), &"plasma_orb")
	EventBus.shot_fired.emit(from, from + Vector3(1.0, 0.0, 7.0), &"arc_emitter")
	# Enemy attacks: ranged (drone, index 1 in sorted order) + melee (soldier).
	var horde: Node = arena.get_horde()
	var drone_index := -1
	var soldier_index := -1
	for i in 8:
		var archetype: EnemyArchetype = horde.archetype_at(i)
		if archetype == null:
			break
		if archetype.id == &"drone":
			drone_index = i
		elif archetype.id == &"soldier":
			soldier_index = i
	var enemy_from: Vector3 = local.global_position + Vector3(-7.0, 0.0, 4.0)
	if drone_index >= 0:
		EventBus.enemy_attacked.emit(enemy_from, local.global_position, drone_index)
	if soldier_index >= 0:
		EventBus.enemy_attacked.emit(local.global_position + Vector3(1.2, 0.0, 0.6), local.global_position, soldier_index)
	var spawned := fx.spawn_count() - before
	_check(label, spawned >= 5 and fx.debug_active() > 0, "spawned=%d active=%d drone=%d soldier=%d" % [spawned, fx.debug_active(), drone_index, soldier_index])


func _step_kill(_label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var local: Node = arena.get_local_player()
	local.take_damage(99999.0)


func _step_game_over(label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var overlay := arena.get_node_or_null("GameOverOverlay")
	var horde: Node = arena.get_horde()
	var overlay_open: bool = overlay != null and overlay.is_open()
	_check(label, _game_over_count == 1 and overlay_open and get_tree().paused and not horde._running,
		"events=%d open=%s paused=%s kills=%d wave=%d" % [_game_over_count, str(overlay_open), str(get_tree().paused), int(_game_over_stats.get("kills", -1)), int(_game_over_stats.get("wave", -1))])


func _step_retry(_label: String) -> void:
	Game.restart_match()


func _step_retry_check(label: String) -> void:
	var arena := _arena()
	if arena == null:
		_check(label, false, "arena null after retry")
		return
	var new_seed: int = Game.match_state.map_seed
	_check(label, new_seed != _seed_first and not get_tree().paused and not arena.is_game_over(), "seed=%d (old %d) paused=%s" % [new_seed, _seed_first, str(get_tree().paused)])


func _step_leave(_label: String) -> void:
	Game.leave_to_menu()


func _step_final(label: String) -> void:
	_check(label, _menu() != null and not get_tree().paused)
	AudioManager.stop_all()
	# Let the audio server release the playbacks before quitting.
	await get_tree().create_timer(0.2, true, false, true).timeout
	if _fails.is_empty():
		print("[solo] RESULT: OK")
		get_tree().quit(0)
	else:
		print("[solo] RESULT: FAIL (%s)" % ", ".join(_fails))
		get_tree().quit(1)
