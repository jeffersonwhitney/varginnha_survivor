class_name GameOverOverlay
extends CanvasLayer

## "VOCÊ FOI CAPTURADO" screen. Shown when the host decides the run is lost:
## offline the first down is the capture; online the squad is captured when
## every ET is down at the same time. Offline the tree pauses; online the arena
## already stopped simulating. Offers retry (solo / host) and back-to-menu.

var _root: Control = null
var _stats_row: HBoxContainer = null
var _retry_button: Button = null
var _wait_label: Label = null
var _open: bool = false


func _ready() -> void:
	layer = 16
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	EventBus.game_over.connect(_on_game_over)


func is_open() -> bool:
	return _open


func _on_game_over(stats: Dictionary) -> void:
	if _open:
		return
	_open = true
	Game.set_pause_reason(&"game_over", true)
	_fill_stats(stats)
	var can_retry := NetworkManager.is_host()
	_retry_button.visible = can_retry
	_wait_label.visible = not can_retry
	_root.visible = true
	AudioManager.play(&"player_down", -4.0, 0.0)


func _build() -> void:
	_root = Control.new()
	_root.name = "GameOverRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.01, 0.01, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.06, 0.02, 0.02, 0.95), Color(0.95, 0.32, 0.28, 0.75), 2, 12, 30.0, 26.0))
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(560.0, 0.0)
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 12)
	column.add_child(title_row)
	title_row.add_child(UiStyle.icon_rect(UiStyle.icon(&"ui_skull"), 44.0, Color(1.0, 0.45, 0.38)))
	title_row.add_child(UiStyle.label("VOCÊ FOI CAPTURADO", 44, Color(1.0, 0.45, 0.38)))

	var subtitle := UiStyle.label("A horda tomou a floresta. Os ETs foram levados para o laboratório.", 14, Color(0.92, 0.80, 0.78))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subtitle)

	_stats_row = HBoxContainer.new()
	_stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stats_row.add_theme_constant_override("separation", 10)
	column.add_child(_stats_row)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)

	_retry_button = Button.new()
	_retry_button.text = "JOGAR NOVAMENTE"
	_retry_button.icon = UiStyle.icon(&"ui_play")
	_retry_button.custom_minimum_size = Vector2(230.0, 56.0)
	UiStyle.style_button(_retry_button, &"primary", UiStyle.ACCENT, 18, 24)
	_retry_button.pressed.connect(_on_retry_pressed)
	buttons.add_child(_retry_button)

	var menu_button := Button.new()
	menu_button.text = "VOLTAR AO MENU"
	menu_button.icon = UiStyle.icon(&"ui_leave")
	menu_button.custom_minimum_size = Vector2(230.0, 56.0)
	UiStyle.style_button(menu_button, &"secondary", UiStyle.ACCENT, 18, 24)
	menu_button.pressed.connect(_on_menu_pressed)
	buttons.add_child(menu_button)

	_wait_label = UiStyle.label("Aguardando o host iniciar outra partida…", 12, UiStyle.TEXT_DIM)
	_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait_label.visible = false
	column.add_child(_wait_label)


func _fill_stats(stats: Dictionary) -> void:
	for child in _stats_row.get_children():
		child.queue_free()
	var time_s := float(stats.get("time", 0.0))
	_add_stat(&"ui_wave", "ONDA", "%02d" % int(stats.get("wave", 1)))
	_add_stat(&"ui_clock", "TEMPO", "%02d:%02d" % [int(time_s) / 60, int(time_s) % 60])
	_add_stat(&"ui_skull", "ABATES", str(int(stats.get("kills", 0))))
	_add_stat(&"ui_level", "NÍVEL", str(int(stats.get("level", 1))))


func _add_stat(icon_id: StringName, caption: String, value: String) -> void:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", UiStyle.box(Color(0.10, 0.05, 0.05, 0.92), Color(0.95, 0.32, 0.28, 0.45), 1, 8, 14.0, 8.0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	pill.add_child(box)
	var icon := UiStyle.icon_rect(UiStyle.icon(icon_id), 22.0, Color(1.0, 0.62, 0.56))
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)
	var value_label := UiStyle.label(value, 22, UiStyle.TEXT)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(value_label)
	var caption_label := UiStyle.label(caption, 10, Color(0.86, 0.66, 0.62))
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption_label)
	_stats_row.add_child(pill)


func _on_retry_pressed() -> void:
	AudioManager.play(&"ui_click", -6.0)
	Game.restart_match()


func _on_menu_pressed() -> void:
	AudioManager.play(&"ui_click", -6.0)
	Game.leave_to_menu()
