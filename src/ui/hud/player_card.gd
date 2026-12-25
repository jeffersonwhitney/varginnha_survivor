class_name PlayerCard
extends PanelContainer

## Tactical dossier card for one ET (top-left HUD): name, level, HP and XP bars.

var _level_label: Label = null
var _hp_bar: ProgressBar = null
var _xp_bar: ProgressBar = null
var _status_label: Label = null


func setup(display_name: String, accent: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.09, 0.82)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(210.0, 0.0)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var name_label := Label.new()
	name_label.text = display_name
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	_level_label = Label.new()
	_level_label.text = "LV 1"
	_level_label.add_theme_font_size_override("font_size", 13)
	_level_label.add_theme_color_override("font_color", accent)
	header.add_child(_level_label)

	_hp_bar = _make_bar(Color(0.80, 0.28, 0.30), 8.0)
	box.add_child(_hp_bar)
	_xp_bar = _make_bar(Color(0.35, 0.75, 1.00), 3.0)
	box.add_child(_xp_bar)

	_status_label = Label.new()
	_status_label.text = "--"
	_status_label.add_theme_font_size_override("font_size", 10)
	_status_label.add_theme_color_override("font_color", Color(0.55, 0.62, 0.68))
	box.add_child(_status_label)


func _make_bar(fill: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, height)
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = 1.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.14, 0.17, 0.9)
	bar.add_theme_stylebox_override("background", bg)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func refresh(player: Node) -> void:
	if player == null:
		return
	_level_label.text = "LV %d" % int(player.level)
	var max_hp: float = maxf(float(player.max_hp), 1.0)
	_hp_bar.value = clampf(float(player.hp) / max_hp, 0.0, 1.0)
	_xp_bar.value = clampf(float(player.xp) / maxf(float(player.xp_to_next), 1.0), 0.0, 1.0)
	if player.is_downed():
		_status_label.text = "DOWN"
		_status_label.add_theme_color_override("font_color", Color(0.85, 0.30, 0.30))
	else:
		_status_label.text = "%d / %d" % [int(round(float(player.hp))), int(round(max_hp))]
		_status_label.add_theme_color_override("font_color", Color(0.55, 0.62, 0.68))
