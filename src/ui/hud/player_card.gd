class_name PlayerCard
extends PanelContainer

## Compact ET card (top-left HUD, reference layout): avatar block with level
## badge, name, HP bar and XP bar. The card border flashes red when its ET
## takes damage.

const BG := Color(0.03, 0.05, 0.06, 0.86)

var _accent: Color = Color(0.35, 0.95, 0.55)
var _is_local: bool = false
var _level_label: Label = null
var _name_label: Label = null
var _hp_bar: ProgressBar = null
var _xp_bar: ProgressBar = null
var _status_label: Label = null
var _panel_style: StyleBoxFlat = null
var _flash: float = 0.0
var _last_hp: float = -1.0
var _base_border: Color = Color(0.35, 0.95, 0.55, 0.45)


func setup(display_name: String, accent: Color, is_local: bool = false) -> void:
	_accent = accent
	_is_local = is_local
	_base_border = Color(accent.r, accent.g, accent.b, 0.90 if is_local else 0.45)
	_panel_style = UiStyle.box(BG, _base_border, 2 if is_local else 1, 10, 8.0, 6.0)
	add_theme_stylebox_override("panel", _panel_style)
	custom_minimum_size = Vector2(240.0, 68.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	# ---- avatar + level badge
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(50.0, 54.0)
	avatar.add_theme_stylebox_override("panel", UiStyle.box(Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.95), Color(accent.r, accent.g, accent.b, 0.80), 1, 8, 4.0, 4.0))
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(avatar)
	var avatar_box := VBoxContainer.new()
	avatar_box.alignment = BoxContainer.ALIGNMENT_CENTER
	avatar_box.add_theme_constant_override("separation", 0)
	avatar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar.add_child(avatar_box)
	var avatar_icon := UiStyle.icon_rect(UiStyle.icon(&"ui_char"), 30.0, accent)
	avatar_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	avatar_box.add_child(avatar_icon)
	_level_label = UiStyle.label("Nv 1", 10, UiStyle.TEXT)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar_box.add_child(_level_label)

	# ---- name + bars
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)
	_name_label = UiStyle.label(display_name, 13, accent)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.clip_text = true
	header.add_child(_name_label)
	_status_label = UiStyle.label("", 10, UiStyle.DANGER)
	header.add_child(_status_label)

	_hp_bar = UiStyle.progress_bar(accent, 10.0, 4)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_hp_bar)
	_xp_bar = UiStyle.progress_bar(Color(0.95, 0.85, 0.35), 5.0, 2)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_xp_bar)


func refresh(player: Node) -> void:
	if player == null or _hp_bar == null:
		return
	var hp: float = float(player.hp)
	var max_hp: float = maxf(float(player.max_hp), 1.0)
	if _last_hp >= 0.0 and hp < _last_hp - 0.01:
		_flash = 1.0
	_last_hp = hp
	_level_label.text = "Nv %d" % int(player.level)
	_hp_bar.value = clampf(hp / max_hp, 0.0, 1.0)
	_xp_bar.value = clampf(float(player.xp) / maxf(float(player.xp_to_next), 1.0), 0.0, 1.0)
	if player.is_downed():
		_status_label.text = "DOWN"
	else:
		_status_label.text = ""


func _process(delta: float) -> void:
	if _flash <= 0.0 or _panel_style == null:
		return
	_flash = maxf(0.0, _flash - delta * 3.5)
	_panel_style.bg_color = BG.lerp(Color(0.34, 0.05, 0.05, 0.94), _flash)
	_panel_style.border_color = _base_border.lerp(Color(1.0, 0.30, 0.26, 1.0), _flash)
	queue_redraw()
