class_name Hud
extends CanvasLayer

## Closed tactical HUD layout:
##   top-left      ET cards (portrait colour, HP/XP bars, level)
##   top-center    wave + timer + horde progress
##   top-right     settings button only
##   bottom-left   minimap
##   bottom-right  active upgrades
##   bottom-center intentionally empty (attacks are automatic)

var _arena: Node = null
var _cards: Dictionary = {}
var _wave_label: Label = null
var _timer_label: Label = null
var _horde_bar: ProgressBar = null
var _upgrade_box: HBoxContainer = null
var _settings_panel: PanelContainer = null
var _minimap: Minimap = null


func setup(arena: Node, cfg: MatchConfig) -> void:
	_arena = arena
	layer = 5

	var root := Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# ---------------------------------------------------------- top-left: ET cards
	var cards_box := VBoxContainer.new()
	cards_box.name = "PlayerCards"
	cards_box.position = Vector2(12.0, 12.0)
	cards_box.add_theme_constant_override("separation", 6)
	root.add_child(cards_box)
	for i in cfg.player_count():
		var peer_id := cfg.peer_ids[i]
		var loadout: LoadoutConfig = cfg.loadouts[i]
		var accent := loadout.accent_color if loadout != null else Color(0.35, 0.95, 0.55)
		var card := PlayerCard.new()
		card.setup(loadout.display_name if loadout != null else "ET", accent)
		cards_box.add_child(card)
		_cards[peer_id] = card

	# ---------------------------------------------------------- top-center: wave state
	var wave_box := VBoxContainer.new()
	wave_box.name = "WaveStatus"
	wave_box.anchor_left = 0.5
	wave_box.anchor_right = 0.5
	wave_box.offset_left = -160.0
	wave_box.offset_right = 160.0
	wave_box.offset_top = 12.0
	wave_box.offset_bottom = 76.0
	wave_box.add_theme_constant_override("separation", 2)
	root.add_child(wave_box)

	var header := HBoxContainer.new()
	wave_box.add_child(header)
	_wave_label = Label.new()
	_wave_label.text = "ONDA 1"
	_wave_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wave_label.add_theme_font_size_override("font_size", 16)
	_wave_label.add_theme_color_override("font_color", Color(0.78, 0.88, 0.82))
	header.add_child(_wave_label)
	_timer_label = Label.new()
	_timer_label.text = "00:45"
	_timer_label.add_theme_font_size_override("font_size", 16)
	_timer_label.add_theme_color_override("font_color", Color(0.62, 0.72, 0.80))
	header.add_child(_timer_label)

	_horde_bar = ProgressBar.new()
	_horde_bar.show_percentage = false
	_horde_bar.custom_minimum_size = Vector2(0.0, 6.0)
	_horde_bar.min_value = 0.0
	_horde_bar.max_value = 1.0
	_horde_bar.step = 0.001
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.10, 0.12, 0.15, 0.9)
	_horde_bar.add_theme_stylebox_override("background", bar_bg)
	var bar_fg := StyleBoxFlat.new()
	bar_fg.bg_color = Color(0.85, 0.35, 0.30)
	_horde_bar.add_theme_stylebox_override("fill", bar_fg)
	wave_box.add_child(_horde_bar)

	# ---------------------------------------------------------- top-right: settings
	var settings_button := Button.new()
	settings_button.name = "SettingsButton"
	settings_button.text = "SETTINGS"
	settings_button.focus_mode = Control.FOCUS_NONE
	settings_button.anchor_left = 1.0
	settings_button.anchor_right = 1.0
	settings_button.offset_left = -140.0
	settings_button.offset_right = -12.0
	settings_button.offset_top = 12.0
	settings_button.offset_bottom = 40.0
	settings_button.pressed.connect(_toggle_settings)
	root.add_child(settings_button)

	_settings_panel = _build_settings_panel()
	root.add_child(_settings_panel)

	# ---------------------------------------------------------- bottom-left: minimap
	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_minimap.anchor_top = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = 12.0
	_minimap.offset_right = 184.0
	_minimap.offset_top = -184.0
	_minimap.offset_bottom = -12.0
	root.add_child(_minimap)
	_minimap.setup(_arena)

	# ---------------------------------------------------------- bottom-right: upgrades
	_upgrade_box = HBoxContainer.new()
	_upgrade_box.name = "Upgrades"
	_upgrade_box.alignment = BoxContainer.ALIGNMENT_END
	_upgrade_box.add_theme_constant_override("separation", 4)
	_upgrade_box.anchor_left = 1.0
	_upgrade_box.anchor_right = 1.0
	_upgrade_box.anchor_top = 1.0
	_upgrade_box.anchor_bottom = 1.0
	_upgrade_box.offset_left = -460.0
	_upgrade_box.offset_right = -12.0
	_upgrade_box.offset_top = -44.0
	_upgrade_box.offset_bottom = -12.0
	root.add_child(_upgrade_box)

	EventBus.upgrade_applied.connect(_on_upgrade_applied)


func _build_settings_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.visible = false
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -244.0
	panel.offset_right = -12.0
	panel.offset_top = 46.0
	panel.offset_bottom = 178.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.09, 0.94)
	style.border_color = Color(0.30, 0.45, 0.38)
	style.set_border_width_all(1)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var info := Label.new()
	info.text = "WASD  mover     ESC  fechar\nAtaques automaticos\nSlice 0 - build local"
	info.add_theme_font_size_override("font_size", 11)
	info.add_theme_color_override("font_color", Color(0.70, 0.78, 0.84))
	box.add_child(info)

	var leave_button := Button.new()
	leave_button.text = "DESCONECTAR"
	leave_button.focus_mode = Control.FOCUS_NONE
	leave_button.pressed.connect(_on_leave_pressed)
	box.add_child(leave_button)
	return panel


func _toggle_settings() -> void:
	_settings_panel.visible = not _settings_panel.visible


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_settings"):
		_toggle_settings()


func _on_leave_pressed() -> void:
	NetworkManager.leave()
	Game.end_match()
	get_tree().change_scene_to_file("res://scenes/main/orchestrator.tscn")


func _process(_delta: float) -> void:
	if _arena == null:
		return
	var players: Dictionary = _arena.get_players()
	for peer_id in _cards:
		_cards[peer_id].refresh(players.get(peer_id, null))

	var horde: Node = _arena.get_horde()
	if horde != null:
		_wave_label.text = "ONDA %d" % int(horde.wave)
		var t: float = maxf(float(horde.time_left), 0.0)
		_timer_label.text = "%02d:%02d" % [int(t) / 60, int(t) % 60]
		_horde_bar.value = clampf(float(horde.progress), 0.0, 1.0)


func _on_upgrade_applied(target_peer: int, upgrade_index: int) -> void:
	if target_peer != multiplayer.get_unique_id():
		return
	var def := UpgradePool.def_by_index(upgrade_index)
	if def != null:
		_add_chip(def)


func _add_chip(def: UpgradeDef) -> void:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.10, 0.92)
	style.border_color = def.rarity_color()
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = def.title
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", def.rarity_color())
	chip.add_child(label)
	_upgrade_box.add_child(chip)