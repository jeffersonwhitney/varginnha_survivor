class_name PauseOverlay
extends CanvasLayer

## ESC / pause-button overlay with the audio mixer (Master / SFX / Ambience).
## Offline it pauses the tree; online it only shows the menu because freezing
## the host would break host authority. Process mode is ALWAYS so it still gets
## input while the tree is paused.

const REASON := &"esc"

var _root: Control = null
var _title: Label = null
var _subtitle: Label = null
var _stats: Label = null
var _resume_button: Button = null
var _is_open: bool = false
var _slider_values: Dictionary = {}


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func is_open() -> bool:
	return _is_open


func open() -> void:
	if _is_open or _blocked():
		return
	_is_open = true
	_refresh_texts()
	_root.visible = true
	Game.set_pause_reason(REASON, true)
	AudioManager.play(&"ui_click", -8.0)


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_root.visible = false
	Game.set_pause_reason(REASON, false)


func toggle() -> void:
	if _is_open:
		close()
	else:
		open()


func _blocked() -> bool:
	var arena := get_tree().current_scene
	if arena != null and arena.has_method("is_game_over"):
		return arena.is_game_over()
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("toggle_settings"):
		return
	get_viewport().set_input_as_handled()
	if not _is_open and _blocked():
		return
	toggle()


func _build() -> void:
	_root = Control.new()
	_root.name = "PauseRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.02, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.glass(UiStyle.ACCENT, 0.95, 22.0, 18.0, 10))
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(420.0, 0.0)
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	_title = UiStyle.label("JOGO PAUSADO", 30, UiStyle.ACCENT_BRIGHT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)

	_subtitle = UiStyle.label("", 12, UiStyle.TEXT_DIM)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_subtitle)

	_stats = UiStyle.label("", 12, UiStyle.TEXT)
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_stats)

	column.add_child(_build_mixer())

	_resume_button = Button.new()
	_resume_button.text = "CONTINUAR"
	_resume_button.icon = UiStyle.icon(&"ui_play")
	_resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiStyle.style_button(_resume_button, &"primary", UiStyle.ACCENT, 18, 22)
	_resume_button.pressed.connect(close)
	column.add_child(_resume_button)

	var leave_button := Button.new()
	leave_button.text = "SAIR PARA O MENU"
	leave_button.icon = UiStyle.icon(&"ui_leave")
	leave_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiStyle.style_button(leave_button, &"danger", UiStyle.DANGER, 15, 20)
	leave_button.pressed.connect(_on_leave_pressed)
	column.add_child(leave_button)


func _build_mixer() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var rows := [
		{"bus": &"Master", "title": "VOLUME GERAL"},
		{"bus": &"SFX", "title": "EFEITOS"},
		{"bus": &"Ambience", "title": "AMBIENTE"},
	]
	for row in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		box.add_child(line)
		var label := UiStyle.label(String(row["title"]), 11, UiStyle.TEXT_DIM)
		label.custom_minimum_size = Vector2(140.0, 0.0)
		line.add_child(label)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiStyle.style_slider(slider)
		line.add_child(slider)
		var value_label := UiStyle.label("100%", 11, UiStyle.TEXT)
		value_label.custom_minimum_size = Vector2(44.0, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(value_label)
		var bus: StringName = row["bus"]
		slider.value = AudioManager.get_bus_volume(bus)
		value_label.text = "%d%%" % int(round(slider.value * 100.0))
		slider.value_changed.connect(_on_slider_changed.bind(bus, value_label))
		_slider_values[bus] = slider
	return box


func _on_slider_changed(value: float, bus: StringName, value_label: Label) -> void:
	AudioManager.set_bus_volume(bus, value)
	value_label.text = "%d%%" % int(round(value * 100.0))


func _refresh_texts() -> void:
	var online := NetworkManager.is_online()
	_title.text = "PARTIDA ONLINE" if online else "JOGO PAUSADO"
	_title.add_theme_color_override("font_color", UiStyle.WARN if online else UiStyle.ACCENT_BRIGHT)
	_subtitle.text = "Online: o host continua simulando, a pausa não congela a partida." if online else "O tempo parou — a horda está esperando."
	_resume_button.text = "FECHAR" if online else "CONTINUAR"

	var parts := PackedStringArray()
	var arena := get_tree().current_scene
	if arena != null and arena.has_method("get_horde"):
		var horde: Node = arena.get_horde()
		parts.append("ONDA %02d" % int(horde.wave))
		parts.append("%d ABATES" % int(horde.kills))
	if Game.match_state != null:
		parts.append("SEMENTE %d" % Game.match_state.map_seed)
	_stats.text = "   ·   ".join(parts)


func _on_leave_pressed() -> void:
	AudioManager.play(&"ui_click", -6.0)
	Game.leave_to_menu()
