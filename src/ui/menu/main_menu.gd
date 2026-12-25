class_name MainMenu
extends CanvasLayer

## Host/Join lobby (Slice 0). Also owns the ET loadout controls: name, skin
## preset and one accessory, sent to the host once when they change.

var _name_edit: LineEdit = null
var _ip_edit: LineEdit = null
var _skin_option: OptionButton = null
var _accessory_check: CheckBox = null
var _status_label: Label = null
var _roster_label: Label = null
var _host_button: Button = null
var _join_button: Button = null
var _ready_button: Button = null
var _start_button: Button = null
var _local_ready: bool = false


func _ready() -> void:
	layer = 20
	_build()
	NetworkManager.roster_changed.connect(_refresh_roster)
	NetworkManager.connection_failed.connect(_on_error)
	NetworkManager.connection_lost.connect(_on_connection_lost)
	NetworkManager.connected_to_host.connect(_on_connected_to_host)
	_name_edit.text = NetworkManager.local_display_name
	_apply_loadout()
	_refresh_roster()
	_refresh_controls()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.022, 0.030)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(460.0, 0.0)
	column.add_theme_constant_override("separation", 8)
	center.add_child(column)

	var title := Label.new()
	title.text = "VARGINHA SURVIVOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.62, 0.92, 0.72))
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "DOSSIÊ 01 // CAÇADA GOVERNAMENTAL // CO-OP 5 ETs"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", Color(0.45, 0.55, 0.60))
	column.add_child(subtitle)

	column.add_child(_row("ET", _make_name_edit()))
	column.add_child(_row("SKIN", _make_skin_option()))
	column.add_child(_row("ACESSÓRIO", _make_accessory_check()))
	column.add_child(_row("HOST IP", _make_ip_edit()))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	column.add_child(buttons)
	_host_button = _make_button("HOSPEDAR", _on_host_pressed)
	buttons.add_child(_host_button)
	_join_button = _make_button("ENTRAR", _on_join_pressed)
	buttons.add_child(_join_button)

	var buttons2 := HBoxContainer.new()
	buttons2.add_theme_constant_override("separation", 8)
	column.add_child(buttons2)
	_ready_button = _make_button("PRONTO", _on_ready_pressed)
	buttons2.add_child(_ready_button)
	_start_button = _make_button("INICIAR PARTIDA", _on_start_pressed)
	buttons2.add_child(_start_button)

	_roster_label = Label.new()
	_roster_label.add_theme_font_size_override("font_size", 12)
	_roster_label.add_theme_color_override("font_color", Color(0.72, 0.80, 0.86))
	column.add_child(_roster_label)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.85, 0.60, 0.35))
	column.add_child(_status_label)


func _row(label_text: String, control: Control) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(96.0, 0.0)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.55, 0.65, 0.72))
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _make_name_edit() -> LineEdit:
	_name_edit = LineEdit.new()
	_name_edit.max_length = 16
	_name_edit.text_changed.connect(func(_t: String) -> void: _apply_loadout())
	return _name_edit


func _make_ip_edit() -> LineEdit:
	_ip_edit = LineEdit.new()
	_ip_edit.text = "127.0.0.1"
	return _ip_edit


func _make_skin_option() -> OptionButton:
	_skin_option = OptionButton.new()
	var names := ["Classic", "Ash", "Toxic", "Ember"]
	for i in names.size():
		_skin_option.add_item(names[i], i)
	_skin_option.item_selected.connect(func(_i: int) -> void: _apply_loadout())
	return _skin_option


func _make_accessory_check() -> CheckBox:
	_accessory_check = CheckBox.new()
	_accessory_check.text = "antena"
	_accessory_check.toggled.connect(func(_on: bool) -> void: _apply_loadout())
	return _accessory_check


func _make_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	return button


# ------------------------------------------------------------------ actions

func _apply_loadout() -> void:
	var cfg := LoadoutConfig.new()
	var edited := _name_edit.text.strip_edges()
	cfg.display_name = edited if not edited.is_empty() else "ET"
	cfg.skin_id = _skin_option.selected
	cfg.accent_color = Consts.SKIN_PRESETS[cfg.skin_id]["rim"]
	var accessories := PackedStringArray()
	if _accessory_check.button_pressed:
		accessories.append("antenna")
	cfg.accessory_ids = accessories
	cfg.starting_weapon_id = &"pulse_rifle"
	NetworkManager.local_display_name = cfg.display_name
	NetworkManager.set_local_loadout(cfg)


func _on_host_pressed() -> void:
	_local_ready = false
	var err := NetworkManager.host_game()
	if err != OK:
		_on_error("Falha ao hospedar: %s" % error_string(err))
		return
	_status_label.text = "Hospedando na porta %d - aguardando ETs" % Consts.DEFAULT_PORT
	_apply_loadout()
	_refresh_roster()


func _on_join_pressed() -> void:
	_local_ready = false
	var ip := _ip_edit.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	var err := NetworkManager.join_game(ip)
	if err != OK:
		_on_error("Falha ao conectar: %s" % error_string(err))
		return
	_status_label.text = "Conectando em %s:%d..." % [ip, Consts.DEFAULT_PORT]
	_refresh_controls()


func _on_ready_pressed() -> void:
	_local_ready = not _local_ready
	NetworkManager.set_ready(_local_ready)
	_refresh_controls()


func _on_start_pressed() -> void:
	NetworkManager.request_start_match()


func _on_connected_to_host() -> void:
	_status_label.text = "Conectado. Marque PRONTO."
	_refresh_controls()


func _on_error(reason: String) -> void:
	_status_label.text = reason
	_refresh_controls()


func _on_connection_lost() -> void:
	_status_label.text = "Conexao perdida."
	_local_ready = false
	_refresh_controls()


# ------------------------------------------------------------------ roster view

func _refresh_roster() -> void:
	var lines := PackedStringArray()
	var roster := NetworkManager.roster
	for e in roster.entries:
		lines.append("  [%d] %-16s %s" % [e.slot + 1, e.display_name, "PRONTO" if e.ready else "....."])
	_roster_label.text = "SALA (%d/5)\n%s" % [roster.size(), "\n".join(lines)]
	_refresh_controls()


func _refresh_controls() -> void:
	var online := NetworkManager.is_online()
	var host := online and NetworkManager.is_host()
	_host_button.disabled = online
	_join_button.disabled = online
	_ready_button.disabled = not online
	_start_button.disabled = not (host and NetworkManager.roster.all_ready())
	_ready_button.text = "CANCELAR PRONTO" if _local_ready else "PRONTO"