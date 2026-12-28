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
		{"t": 2.3, "name": "character model visible + normalized to ground", "fn": _step_character},
		{"t": 2.4, "name": "hit flash triggers", "fn": _step_hit},
		{"t": 2.48, "name": "hurt_serial replicated + shader hurt > 0", "fn": _step_hit_check},
		{"t": 2.9, "name": "level up pauses offline + cards open", "fn": _step_level_up},
		{"t": 3.5, "name": "pick every queued card -> unpaused", "fn": _step_pick_cards},
		{"t": 4.1, "name": "projectile fx pipeline", "fn": _step_fx},
		{"t": 4.3, "name": "spawn soldier next to the local ET", "fn": _step_enemy_attack_spawn},
		{"t": 4.9, "name": "sim enemy attack -> damage + enemy shot fx", "fn": _step_enemy_attack_check},
		{"t": 5.4, "name": "kill local ET -> capture", "fn": _step_kill},
		{"t": 6.0, "name": "game over overlay + paused + horde stopped", "fn": _step_game_over},
		{"t": 6.6, "name": "retry match", "fn": _step_retry},
		{"t": 7.6, "name": "fresh arena, new seed, unpaused", "fn": _step_retry_check},
		{"t": 8.2, "name": "leave to menu", "fn": _step_leave},
		{"t": 9.0, "name": "menu restored, unpaused", "fn": _step_final},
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

	# Swap-remove regression: killing a middle enemy then spawning another must
	# never leave two ids on the same row (that made enemies blink side to side).
	renderer.add_enemy(2, 0, 26.0, 4.0)
	renderer.add_enemy(3, 0, -18.0, 9.0)
	renderer.remove_enemy(2)
	renderer.add_enemy(4, 0, 12.0, -14.0)
	var used_rows: Dictionary = {}
	var unique := true
	for id in [1, 3, 4]:
		var r: int = renderer._row_by_id.get(id, -1)
		if r < 0 or used_rows.has(r):
			unique = false
		used_rows[r] = true
	for freed in renderer._row_free:
		if used_rows.has(freed):
			unique = false
	var slots_ok := true
	for s in renderer._arch_count[0]:
		var r2: int = renderer._slot_row[0][s]
		if renderer._row_slot[r2] != s:
			slots_ok = false
	var after := renderer.get_display_positions()
	var moved_ok := false
	for p in after:
		if absf(p.x + 18.0) < 0.01 and absf(p.z - 9.0) < 0.01:
			moved_ok = true
	_check("renderer swap-remove keeps rows unique", unique and slots_ok and moved_ok and after.size() == 3 and renderer._arch_count[0] == 3,
		"live_rows=%s free=%s slots_ok=%s moved_ok=%s shown=%d" % [str(used_rows.keys()), str(renderer._row_free), str(slots_ok), str(moved_ok), after.size()])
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


func _step_character(label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var local: Node = arena.get_local_player()
	if local == null:
		return
	var skel: Skeleton3D = local.skeleton
	var model: Node3D = local.get_node_or_null("TiltPivot/CharacterModel") as Node3D
	var mi: MeshInstance3D = null
	if skel != null:
		for c in skel.get_children():
			if c is MeshInstance3D:
				mi = c
				break
	# Bounds as the character is DRAWN, not MeshInstance3D.get_aabb(): the latter
	# reports the raw vertices, i.e. the T-pose the mesh was modelled in (feet at
	# y=-1 m), while the rig's rest pose is the idle stance with the feet at y=0.
	# Skinning is what puts the vertices there, so it is also what proves the
	# character really stands on the floor ~2 m tall (a broken bind draws a 3.5 m
	# smear, a wrong model offset lifts it a metre into the air).
	var drawn := _drawn_bounds(skel, mi) if skel != null and mi != null else AABB()
	var h := drawn.size.y
	var feet := drawn.position.y
	var py := model.position.y if model != null else 0.0
	# Skinning regression (slice-0.5): pose x bind must stay a unit-scale rotation.
	# The broken GLBs baked the 102.205 root scale into the IBM translation column,
	# so every vertex was flung 100-150 m from its bone (giant slanted sheet) while
	# the unskinned AABB above still looked right. Only the real skin catches it.
	var bind_scale := -1.0
	var bind_named := 0
	var bind_ok := false
	if skel != null and mi != null and mi.skin != null:
		var skin: Skin = mi.skin
		if skin.get_bind_count() > 0:
			bind_scale = 0.0
			for bi in skin.get_bind_count():
				var bind_name: StringName = skin.get_bind_name(bi)
				if bind_name == &"":
					continue
				var bone := skel.find_bone(bind_name)
				if bone < 0:
					continue
				bind_named += 1
				var pose_bind: Transform3D = skel.get_bone_global_pose(bone) * skin.get_bind_pose(bi)
				var s: Vector3 = pose_bind.basis.get_scale()
				bind_scale = maxf(bind_scale, maxf(s.x, maxf(s.y, s.z)))
		bind_ok = bind_named > 0 and bind_scale > 0.9 and bind_scale < 1.1
	var mat_ok: bool = mi != null and mi.material_override is ShaderMaterial
	_check(label, model != null and skel != null and mi != null and mi.visible and mat_ok and bind_ok
		and h > 1.6 and h < 2.6 and absf(feet) < 0.15,
		"model=%s mi=%s visible=%s mat=%s h=%.2f feet_y=%.2f py=%.2f bind_named=%d bind_scale=%.3f" % [
			str(model != null), str(mi != null), str(mi != null and mi.visible), str(mat_ok), h, feet,
			py, bind_named, bind_scale])


## World-space bounds of a skinned mesh in the skeleton's current pose: every
## vertex goes through `pose * bind_pose`, weighted by its skin weights.
func _drawn_bounds(skel: Skeleton3D, mi: MeshInstance3D) -> AABB:
	var mesh := mi.mesh
	var skin := mi.skin
	if mesh == null or skin == null:
		return mi.get_aabb()
	var xf: Array[Transform3D] = []
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		if bone < 0:
			bone = skel.find_bone(skin.get_bind_name(bi))
		xf.append(mi.global_transform * (skel.get_bone_global_pose(bone) * skin.get_bind_pose(bi))
			if bone >= 0 else Transform3D())
	var out := AABB()
	var has := false
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if verts.is_empty() or bones == null or weights == null \
				or bones.size() % verts.size() != 0:
			continue
		var per := int(bones.size() / verts.size())
		for i in verts.size():
			var p := Vector3.ZERO
			for k in per:
				var w: float = weights[i * per + k]
				if w != 0.0:
					p += (xf[bones[i * per + k]] * verts[i]) * w
			if has:
				out = out.expand(p)
			else:
				out = AABB(p, Vector3.ZERO)
				has = true
	return out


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


var _attack_fx_before: int = 0
var _attack_damaged_before: int = 0
var _attack_hp_before: float = 0.0


## End-to-end: a real simulated attack (soldier spawned 3 m away, inside its
## 8 m range) must hurt the ET and produce the enemy shot FX on its own.
func _step_enemy_attack_spawn(_label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var local: Node = arena.get_local_player()
	var horde: Node = arena.get_horde()
	var soldier_index := -1
	for i in 8:
		var archetype: EnemyArchetype = horde.archetype_at(i)
		if archetype == null:
			break
		if archetype.id == &"soldier":
			soldier_index = i
	if soldier_index < 0:
		return
	_attack_fx_before = arena.get_fx().spawn_count()
	_attack_damaged_before = _damaged_events
	_attack_hp_before = float(local.hp)
	var from: Vector3 = local.global_position + Vector3(3.0, 0.0, 0.0)
	horde.spawn_enemy(soldier_index, from)


func _step_enemy_attack_check(label: String) -> void:
	var arena := _arena()
	if arena == null:
		return
	var local: Node = arena.get_local_player()
	var fx_grew: int = arena.get_fx().spawn_count() - _attack_fx_before
	var damaged: int = _damaged_events - _attack_damaged_before
	var hurt: bool = float(local.hp) < _attack_hp_before
	_check(label, damaged >= 1 and hurt and fx_grew >= 1, "damaged=%d hurt=%s fx=%d hp=%.0f serial=%d" % [damaged, str(hurt), fx_grew, local.hp, int(local.hurt_serial)])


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
