class_name Hud
extends CanvasLayer

## HUD layout based on the reference render:
##   top-left      ET cards: avatar + name + HP bar + XP bar + level badge
##   top-center    "ONDA n  mm:ss" pill + red "HORDA nn%" bar
##   top-right     "NÍVEL n" + XP bar + XP numbers, skull kill counter, sound+pause
##   bottom-left   minimap
##   bottom-center key hints (dash / interact)
##   bottom-right  upgrade icon chips of the local ET
##   world         Nameplates node: floating name + HP bar over every ET
## The HUD keeps processing while the tree is paused (pause + card screens).

var _arena: Node = null
var _cards: Dictionary = {}
var _xp_bar: ProgressBar = null
var _level_label: Label = null
var _xp_numbers: Label = null
var _wave_label: Label = null
var _timer_label: Label = null
var _kills_label: Label = null
var _horde_bar: ProgressBar = null
var _horde_label: Label = null
var _upgrade_box: HBoxContainer = null
var _minimap: Minimap = null
var _nameplates: Nameplates = null
var _damage_indicator: DamageIndicator = null
var _sound_button: Button = null
var _sound_restore: float = 1.0
var _last_wave: int = -1
var _weapon_signature: String = ""
var _weapon_box: HBoxContainer = null
var _upgrade_chips: Dictionary = {}


func setup(arena: Node, cfg: MatchConfig) -> void:
	_arena = arena
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS

	var root := Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_nameplates = Nameplates.new()
	_nameplates.name = "Nameplates"
	root.add_child(_nameplates)
	_nameplates.setup(_arena)

	_damage_indicator = DamageIndicator.new()
	_damage_indicator.name = "DamageIndicator"
	root.add_child(_damage_indicator)
	_damage_indicator.setup(_arena)

	_build_cards(root, cfg)
	_build_wave_status(root)
	_build_level_panel(root)
	_build_minimap(root)
	_build_hints(root)
	_build_build_panel(root)

	EventBus.upgrade_applied.connect(_on_upgrade_applied)
	EventBus.player_damaged.connect(_on_player_damaged)
	_refresh_sound_icon()


## Red pulse + direction arrow whenever the local ET takes damage.
func _on_player_damaged(player_peer: int, from_pos: Vector3) -> void:
	if player_peer != NetworkManager.local_id():
		return
	if _damage_indicator != null:
		_damage_indicator.add_hit(from_pos)


# ------------------------------------------------------------------ top-left: ET cards

func _build_cards(root: Control, cfg: MatchConfig) -> void:
	var cards_box := VBoxContainer.new()
	cards_box.name = "PlayerCards"
	cards_box.offset_left = 12.0
	cards_box.offset_top = 10.0
	cards_box.add_theme_constant_override("separation", 6)
	cards_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cards_box)
	for i in cfg.player_count():
		var peer_id := cfg.peer_ids[i]
		var loadout: LoadoutConfig = cfg.loadouts[i]
		var accent := loadout.accent_color if loadout != null else UiStyle.ACCENT
		var card := PlayerCard.new()
		card.setup(loadout.display_name if loadout != null else "ET", accent, peer_id == NetworkManager.local_id())
		cards_box.add_child(card)
		_cards[peer_id] = card


# ------------------------------------------------------------------ top-center: wave + horde

func _build_wave_status(root: Control) -> void:
	var column := VBoxContainer.new()
	column.name = "WaveStatus"
	column.anchor_left = 0.5
	column.anchor_right = 0.5
	column.offset_left = -170.0
	column.offset_right = 170.0
	column.offset_top = 10.0
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(column)

	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UiStyle.box(Color(0.03, 0.05, 0.06, 0.90), Color(0.42, 0.95, 0.62, 0.55), 1, 8, 14.0, 6.0))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(row)
	_wave_label = UiStyle.label("ONDA 01", 20, UiStyle.TEXT)
	row.add_child(_wave_label)
	var sep := UiStyle.label("/", 20, UiStyle.TEXT_DIM)
	row.add_child(sep)
	_timer_label = UiStyle.label("05:32", 20, UiStyle.TEXT)
	row.add_child(_timer_label)

	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", UiStyle.box(Color(0.10, 0.03, 0.03, 0.86), Color(0.95, 0.32, 0.28, 0.75), 1, 8, 12.0, 5.0))
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 8)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(bar_row)
	_horde_bar = UiStyle.progress_bar(Color(0.95, 0.32, 0.28), 9.0, 4)
	_horde_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_horde_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_row.add_child(_horde_bar)
	_horde_label = UiStyle.label("HORDA 0%", 13, Color(1.0, 0.86, 0.84))
	_horde_label.custom_minimum_size = Vector2(84.0, 0.0)
	_horde_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar_row.add_child(_horde_label)


# ------------------------------------------------------------------ top-right: level, XP, kills

func _build_level_panel(root: Control) -> void:
	var column := VBoxContainer.new()
	column.name = "LevelPanel"
	column.anchor_left = 1.0
	column.anchor_right = 1.0
	column.offset_left = -250.0
	column.offset_right = -12.0
	column.offset_top = 10.0
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(column)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.03, 0.05, 0.08, 0.90), Color(0.35, 0.70, 1.00, 0.55), 1, 8, 12.0, 6.0))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_END
	header.add_theme_constant_override("separation", 6)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(header)
	header.add_child(UiStyle.icon_rect(UiStyle.icon(&"ui_level"), 16.0, Color(0.55, 0.85, 1.00)))
	_level_label = UiStyle.label("NÍVEL 1", 16, UiStyle.TEXT)
	header.add_child(_level_label)

	_xp_bar = UiStyle.progress_bar(Color(0.30, 0.72, 1.00), 11.0, 4)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_xp_bar)

	_xp_numbers = UiStyle.label("XP 0 / 10", 11, UiStyle.TEXT_DIM)
	_xp_numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_xp_numbers)

	var kills_panel := PanelContainer.new()
	kills_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	kills_panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.03, 0.05, 0.06, 0.88), Color(0.85, 0.55, 0.50, 0.45), 1, 8, 12.0, 4.0))
	kills_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(kills_panel)
	var kills_row := HBoxContainer.new()
	kills_row.add_theme_constant_override("separation", 6)
	kills_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kills_panel.add_child(kills_row)
	kills_row.add_child(UiStyle.icon_rect(UiStyle.icon(&"ui_skull"), 18.0, Color(0.95, 0.88, 0.86)))
	_kills_label = UiStyle.label("0", 16, UiStyle.TEXT)
	kills_row.add_child(_kills_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 6)
	column.add_child(buttons)

	_sound_button = Button.new()
	_sound_button.name = "SoundButton"
	_sound_button.custom_minimum_size = Vector2(36.0, 36.0)
	_sound_button.icon = UiStyle.icon(&"ui_sound_on")
	_sound_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sound_button.tooltip_text = "Som"
	UiStyle.style_button(_sound_button, &"ghost", UiStyle.ACCENT, 12, 18)
	_sound_button.pressed.connect(_on_sound_pressed)
	buttons.add_child(_sound_button)

	var pause_button := Button.new()
	pause_button.name = "PauseButton"
	pause_button.custom_minimum_size = Vector2(36.0, 36.0)
	pause_button.icon = UiStyle.icon(&"ui_pause")
	pause_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_button.tooltip_text = "Pausa / ajustes (ESC)"
	UiStyle.style_button(pause_button, &"ghost", UiStyle.ACCENT, 12, 18)
	pause_button.pressed.connect(_on_pause_pressed)
	buttons.add_child(pause_button)


func _on_sound_pressed() -> void:
	var vol := AudioManager.get_bus_volume(&"Master")
	if vol > 0.001:
		_sound_restore = vol
		AudioManager.set_bus_volume(&"Master", 0.0)
	else:
		AudioManager.set_bus_volume(&"Master", _sound_restore)
	_refresh_sound_icon()


func _refresh_sound_icon() -> void:
	if _sound_button == null:
		return
	var muted := AudioManager.get_bus_volume(&"Master") <= 0.001
	_sound_button.icon = UiStyle.icon(&"ui_sound_off" if muted else &"ui_sound_on")


func _on_pause_pressed() -> void:
	if _arena != null and _arena.has_method("open_pause"):
		_arena.open_pause()


# ------------------------------------------------------------------ bottom-left: minimap

func _build_minimap(root: Control) -> void:
	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_minimap.anchor_top = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = 12.0
	_minimap.offset_right = 188.0
	_minimap.offset_top = -196.0
	_minimap.offset_bottom = -20.0
	root.add_child(_minimap)
	_minimap.setup(_arena)

	var caption := UiStyle.label("MAPA", 10, UiStyle.TEXT_DIM)
	caption.anchor_top = 1.0
	caption.anchor_bottom = 1.0
	caption.offset_left = 14.0
	caption.offset_top = -18.0
	caption.offset_right = 80.0
	caption.offset_bottom = -4.0
	root.add_child(caption)


# ------------------------------------------------------------------ bottom-center: key hints

func _build_hints(root: Control) -> void:
	var row := HBoxContainer.new()
	row.name = "KeyHints"
	row.anchor_left = 0.5
	row.anchor_right = 0.5
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = -150.0
	row.offset_right = 150.0
	row.offset_top = -86.0
	row.offset_bottom = -12.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	_add_key_hint(row, &"upg_speed", "ESPAÇO", "DASH", UiStyle.ACCENT)
	_add_key_hint(row, &"ui_heart", "E", "INTERAGIR", Color(0.55, 0.85, 1.00))
	_add_key_hint(row, &"ui_pause", "ESC", "PAUSA", UiStyle.TEXT_DIM)


func _add_key_hint(parent: Control, icon_id: StringName, key_text: String, caption: String, color: Color) -> void:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(column)

	var key_panel := PanelContainer.new()
	key_panel.custom_minimum_size = Vector2(48.0, 48.0)
	key_panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.04, 0.06, 0.07, 0.86), Color(color.r, color.g, color.b, 0.75), 2, 10, 6.0, 6.0))
	key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(key_panel)
	var icon := UiStyle.icon_rect(UiStyle.icon(icon_id), 26.0, color)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_panel.add_child(icon)

	var key_label := UiStyle.label(key_text, 10, UiStyle.TEXT)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(key_label)
	var caption_label := UiStyle.label(caption, 9, UiStyle.TEXT_DIM)
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption_label)


# ------------------------------------------------------------------ bottom-right: build

func _build_build_panel(root: Control) -> void:
	var column := VBoxContainer.new()
	column.name = "BuildPanel"
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 6)
	column.anchor_left = 1.0
	column.anchor_right = 1.0
	column.anchor_top = 1.0
	column.anchor_bottom = 1.0
	column.offset_left = -540.0
	column.offset_right = -12.0
	column.offset_top = -110.0
	column.offset_bottom = -12.0
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(column)

	_upgrade_box = HBoxContainer.new()
	_upgrade_box.name = "Upgrades"
	_upgrade_box.alignment = BoxContainer.ALIGNMENT_END
	_upgrade_box.add_theme_constant_override("separation", 4)
	_upgrade_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_upgrade_box)

	_weapon_box = HBoxContainer.new()
	_weapon_box.name = "Weapons"
	_weapon_box.alignment = BoxContainer.ALIGNMENT_END
	_weapon_box.add_theme_constant_override("separation", 6)
	_weapon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_weapon_box)


# ------------------------------------------------------------------ per-frame refresh

func _process(_delta: float) -> void:
	if _arena == null:
		return
	var players: Dictionary = _arena.get_players()
	for peer_id in _cards:
		_cards[peer_id].refresh(players.get(peer_id, null))

	var local: Node = _arena.get_local_player()
	if local != null:
		_level_label.text = "NÍVEL %d" % int(local.level)
		_xp_bar.value = clampf(float(local.xp) / maxf(float(local.xp_to_next), 1.0), 0.0, 1.0)
		_xp_numbers.text = "XP %d / %d" % [int(local.xp), int(local.xp_to_next)]
		_refresh_weapons(local.stats)

	var horde: Node = _arena.get_horde()
	if horde != null:
		var wave: int = int(horde.wave)
		if wave != _last_wave:
			if _last_wave >= 0:
				AudioManager.play(&"wave_start", -6.0)
			_last_wave = wave
		_wave_label.text = "ONDA %02d" % wave
		var t: float = maxf(float(horde.time_left), 0.0)
		_timer_label.text = "%02d:%02d" % [int(t) / 60, int(t) % 60]
		var progress := clampf(float(horde.progress), 0.0, 1.0)
		_horde_bar.value = progress
		_horde_label.text = "HORDA %d%%" % int(round(progress * 100.0))
		_kills_label.text = str(int(horde.kills))


func _refresh_weapons(stats: PlayerStats) -> void:
	var signature := ""
	for id in stats.weapon_ids:
		signature += String(id) + ","
	if signature == _weapon_signature:
		return
	_weapon_signature = signature
	for child in _weapon_box.get_children():
		child.queue_free()
	for id in stats.weapon_ids:
		_weapon_box.add_child(_make_weapon_chip(id))


func _make_weapon_chip(weapon_id: StringName) -> Control:
	var def: WeaponDef = null
	var path := Consts.DATA_WEAPONS_DIR + String(weapon_id) + ".tres"
	if ResourceLoader.exists(path):
		def = load(path) as WeaponDef
	var color: Color = def.fx_color if def != null else UiStyle.ACCENT
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(42.0, 42.0)
	chip.add_theme_stylebox_override("panel", UiStyle.box(Color(0.04, 0.06, 0.07, 0.88), Color(color.r, color.g, color.b, 0.75), 1, 8, 6.0, 6.0))
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.tooltip_text = def.display_name if def != null else String(weapon_id)
	var icon := UiStyle.icon_rect(UiStyle.icon(StringName("wpn_" + String(weapon_id))), 28.0, color)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(icon)
	return chip


# ------------------------------------------------------------------ upgrade chips

func _on_upgrade_applied(target_peer: int, upgrade_index: int) -> void:
	if target_peer != NetworkManager.local_id():
		return
	AudioManager.play(&"upgrade_pick", -6.0)
	var def: UpgradeDef = UpgradePool.def_by_index(upgrade_index)
	if def == null:
		return
	if _upgrade_chips.has(upgrade_index):
		var entry: Dictionary = _upgrade_chips[upgrade_index]
		entry["stacks"] = int(entry["stacks"]) + 1
		(entry["count"] as Label).text = "x%d" % int(entry["stacks"])
		return
	_add_upgrade_chip(upgrade_index, def)


func _add_upgrade_chip(upgrade_index: int, def: UpgradeDef) -> void:
	var color := def.rarity_color()
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(48.0, 42.0)
	chip.add_theme_stylebox_override("panel", UiStyle.box(Color(0.04, 0.06, 0.07, 0.90), Color(color.r, color.g, color.b, 0.85), 1, 8, 4.0, 4.0))
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.tooltip_text = def.title
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	var icon := UiStyle.icon_rect(UiStyle.icon(StringName(String(def.id))), 24.0, color)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var count := UiStyle.label("x1", 11, color)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	_upgrade_box.add_child(chip)
	_upgrade_chips[upgrade_index] = {"node": chip, "count": count, "stacks": 1}

