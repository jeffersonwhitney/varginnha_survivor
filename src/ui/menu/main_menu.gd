class_name MainMenu
extends CanvasLayer

## Lobby / quick-start menu with the splash-art background.
## Tabs: JOGAR (solo offline + online lobby) and PERSONAGEM (name, colour and
## accessory items). The loadout is sent to the host when it changes.

const SPLASH_PATH := "res://assets/ui/menu/splash_art.jpeg"
const SKIN_NAMES := ["Classic", "Ash", "Toxic", "Ember"]

var _name_edit: LineEdit = null
var _ip_edit: LineEdit = null
var _status_label: Label = null
var _roster_label: Label = null
var _host_button: Button = null
var _join_button: Button = null
var _ready_button: Button = null
var _start_button: Button = null
var _play_button: Button = null
var _tab_buttons: Array[Button] = []
var _tab_panels: Array[Control] = []
var _color_buttons: Array[Button] = []
var _item_buttons: Dictionary = {}
var _selected_accessories: Array[StringName] = []
var _skin_index: int = 0
var _local_ready: bool = false
var _preview_panel: PanelContainer = null
var _preview: CharacterPreview = null


func _ready() -> void:
	layer = 20
	_restore_loadout()
	_build()
	NetworkManager.roster_changed.connect(_refresh_roster)
	NetworkManager.connection_failed.connect(_on_error)
	NetworkManager.connection_lost.connect(_on_connection_lost)
	NetworkManager.connected_to_host.connect(_on_connected_to_host)
	_name_edit.text = NetworkManager.local_display_name
	_apply_loadout()
	_refresh_roster()
	_refresh_controls()
	AudioManager.stop_ambience()


func _restore_loadout() -> void:
	var loadout := NetworkManager.local_loadout
	_skin_index = clampi(loadout.skin_id, 0, Consts.SKIN_PRESETS.size() - 1)
	_selected_accessories.clear()
	for raw in loadout.accessory_ids:
		var id := StringName(raw)
		if Consts.ACCESSORY_IDS.has(id):
			_selected_accessories.append(id)


# ------------------------------------------------------------------ build

func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var splash := TextureRect.new()
	splash.name = "Splash"
	if ResourceLoader.exists(SPLASH_PATH):
		splash.texture = load(SPLASH_PATH) as Texture2D
	splash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	splash.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(splash)

	var veil := ColorRect.new()
	veil.color = Color(0.01, 0.02, 0.03, 0.22)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(veil)

	var fade := TextureRect.new()
	fade.texture = _left_fade_texture()
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)

	_build_left_column(root)
	_build_roster_panel(root)
	_build_preview_panel(root)

	var hint := UiStyle.label("WASD mover  ·  ESPAÇO dash  ·  E interagir  ·  ESC pausa  ·  1/2/3 escolher carta", 11, Color(0.70, 0.80, 0.78))
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 52.0
	hint.offset_top = -30.0
	hint.offset_right = 760.0
	hint.offset_bottom = -10.0
	hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	hint.add_theme_constant_override("outline_size", 6)
	root.add_child(hint)


func _build_left_column(root: Control) -> void:
	var column := VBoxContainer.new()
	column.name = "LeftColumn"
	column.anchor_bottom = 1.0
	column.offset_left = 52.0
	column.offset_top = 44.0
	column.offset_right = 552.0
	column.offset_bottom = -44.0
	column.add_theme_constant_override("separation", 10)
	root.add_child(column)

	var title := UiStyle.label("VARGINHA SURVIVOR", 44, UiStyle.ACCENT_BRIGHT)
	title.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	title.add_theme_constant_override("outline_size", 10)
	column.add_child(title)
	column.add_child(UiStyle.label("SLICE 0  ·  SOBREVIVÊNCIA EM CO-OP  ·  ATÉ 5 ETs", 12, Color(0.80, 0.90, 0.86)))

	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	_add_tab(tabs, "JOGAR", &"ui_play")
	_add_tab(tabs, "PERSONAGEM", &"ui_char")

	var body := PanelContainer.new()
	body.name = "TabBody"
	body.add_theme_stylebox_override("panel", UiStyle.glass(UiStyle.ACCENT, 0.88, 18.0, 16.0, 10))
	column.add_child(body)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	body.add_child(stack)
	var play_panel := _build_play_panel()
	stack.add_child(play_panel)
	var custom_panel := _build_customize_panel()
	stack.add_child(custom_panel)
	_tab_panels = [play_panel, custom_panel]
	_select_tab(0)


func _build_roster_panel(root: Control) -> void:
	var roster_panel := PanelContainer.new()
	roster_panel.name = "RosterPanel"
	roster_panel.anchor_left = 1.0
	roster_panel.anchor_right = 1.0
	roster_panel.offset_left = -336.0
	roster_panel.offset_right = -24.0
	roster_panel.offset_top = 44.0
	roster_panel.add_theme_stylebox_override("panel", UiStyle.glass(UiStyle.ACCENT, 0.84, 16.0, 12.0, 10))
	roster_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(roster_panel)
	_roster_label = UiStyle.label("", 12, UiStyle.TEXT)
	roster_panel.add_child(_roster_label)


func _build_preview_panel(root: Control) -> void:
	_preview_panel = PanelContainer.new()
	_preview_panel.name = "PreviewPanel"
	_preview_panel.anchor_left = 1.0
	_preview_panel.anchor_right = 1.0
	_preview_panel.offset_left = -336.0
	_preview_panel.offset_right = -24.0
	_preview_panel.offset_top = 200.0
	_preview_panel.offset_bottom = 620.0
	_preview_panel.add_theme_stylebox_override("panel", UiStyle.glass(UiStyle.ACCENT, 0.86, 12.0, 10.0, 10))
	_preview_panel.visible = false
	root.add_child(_preview_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_preview_panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	column.add_child(header)
	header.add_child(UiStyle.icon_rect(UiStyle.icon(&"ui_char"), 16.0, UiStyle.ACCENT))
	var title := UiStyle.label("PRÉVIA — arraste para girar", 11, UiStyle.TEXT_DIM)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_preview = CharacterPreview.new()
	_preview.name = "CharacterPreview"
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_preview)


func _left_fade_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.34, 0.66])
	grad.colors = PackedColorArray([
		Color(0.012, 0.02, 0.03, 0.94),
		Color(0.012, 0.02, 0.03, 0.72),
		Color(0.012, 0.02, 0.03, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 8
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(1.0, 0.0)
	return tex


# ------------------------------------------------------------------ tabs

func _add_tab(parent: Control, text: String, icon_id: StringName) -> void:
	var button := Button.new()
	button.text = text
	button.icon = UiStyle.icon(icon_id)
	button.custom_minimum_size = Vector2(176.0, 46.0)
	UiStyle.style_button(button, &"secondary", UiStyle.ACCENT, 15, 20)
	button.pressed.connect(_on_tab_pressed.bind(_tab_buttons.size()))
	parent.add_child(button)
	_tab_buttons.append(button)


func _on_tab_pressed(index: int) -> void:
	_select_tab(index)


func _select_tab(index: int) -> void:
	for i in _tab_buttons.size():
		UiStyle.style_button(_tab_buttons[i], &"primary" if i == index else &"secondary", UiStyle.ACCENT, 15, 20)
	for i in _tab_panels.size():
		_tab_panels[i].visible = i == index
	var custom := index == 1
	if _preview_panel != null:
		_preview_panel.visible = custom
	if custom and _preview != null:
		_preview.set_loadout(_current_loadout())


# ------------------------------------------------------------------ tab: JOGAR

func _build_play_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.name = "PlayPanel"
	panel.add_theme_constant_override("separation", 10)

	_play_button = Button.new()
	_play_button.text = "JOGAR"
	_play_button.icon = UiStyle.icon(&"ui_play")
	_play_button.custom_minimum_size = Vector2(0.0, 68.0)
	UiStyle.style_button(_play_button, &"primary", UiStyle.ACCENT, 24, 30)
	_play_button.pressed.connect(_on_play_pressed)
	panel.add_child(_play_button)
	var sub := UiStyle.label("Solo offline — começa na hora, sem rede", 11, UiStyle.TEXT_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(sub)

	var sep := UiStyle.label("—  MULTIPLAYER (ENET)  —", 11, UiStyle.TEXT_DIM)
	sep.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(sep)

	_ip_edit = LineEdit.new()
	_ip_edit.text = "127.0.0.1"
	_ip_edit.placeholder_text = "IP do host"
	UiStyle.style_line_edit(_ip_edit, 14)
	panel.add_child(_row("HOST IP", _ip_edit))

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	panel.add_child(row1)
	_host_button = _make_button("HOSPEDAR", &"ui_host", &"secondary", _on_host_pressed)
	row1.add_child(_host_button)
	_join_button = _make_button("ENTRAR", &"ui_join", &"secondary", _on_join_pressed)
	row1.add_child(_join_button)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	panel.add_child(row2)
	_ready_button = _make_button("PRONTO", &"ui_ready", &"secondary", _on_ready_pressed)
	row2.add_child(_ready_button)
	_start_button = _make_button("INICIAR PARTIDA", &"ui_play", &"primary", _on_start_pressed)
	row2.add_child(_start_button)

	_status_label = UiStyle.label("", 12, UiStyle.WARN)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_status_label)
	return panel


# ------------------------------------------------------------------ tab: PERSONAGEM

func _build_customize_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.name = "CustomizePanel"
	panel.add_theme_constant_override("separation", 10)

	_name_edit = LineEdit.new()
	_name_edit.max_length = 16
	_name_edit.placeholder_text = "ET"
	_name_edit.text_changed.connect(func(_t: String) -> void: _apply_loadout())
	UiStyle.style_line_edit(_name_edit, 15)
	panel.add_child(_row("NOME", _name_edit))

	var color_title := HBoxContainer.new()
	color_title.add_theme_constant_override("separation", 6)
	panel.add_child(color_title)
	color_title.add_child(UiStyle.icon_rect(UiStyle.icon(&"ui_palette"), 16.0, UiStyle.ACCENT))
	color_title.add_child(UiStyle.label("PERSONAGEM", 12, UiStyle.TEXT_DIM))

	var swatches := HBoxContainer.new()
	swatches.add_theme_constant_override("separation", 8)
	panel.add_child(swatches)
	_color_buttons.clear()
	for i in Consts.SKIN_PRESETS.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(0.0, 46.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text = SKIN_NAMES[i] if i < SKIN_NAMES.size() else str(i)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_color_pressed.bind(i))
		swatches.add_child(button)
		_color_buttons.append(button)
	_style_color_buttons()

	var items_title := HBoxContainer.new()
	items_title.add_theme_constant_override("separation", 6)
	panel.add_child(items_title)
	items_title.add_child(UiStyle.icon_rect(UiStyle.icon(&"ui_char"), 16.0, UiStyle.ACCENT))
	items_title.add_child(UiStyle.label("ITENS — toque para equipar / remover", 12, UiStyle.TEXT_DIM))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)
	for item in AccessoryCatalog.ITEMS:
		var id: StringName = item["id"]
		var button := Button.new()
		button.toggle_mode = true
		button.text = String(item["title"])
		button.icon = UiStyle.icon(item["icon"])
		button.custom_minimum_size = Vector2(148.0, 48.0)
		button.button_pressed = _selected_accessories.has(id)
		button.toggled.connect(_on_item_toggled.bind(id))
		grid.add_child(button)
		_item_buttons[id] = button
		_style_item_button(id, _selected_accessories.has(id))

	var note := UiStyle.label("Chapéu, óculos, capa e armadura usam modelos provisórios (primitivas) até os assets finais chegarem.", 10, UiStyle.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(note)
	return panel


func _style_color_buttons() -> void:
	for i in _color_buttons.size():
		var color: Color = Consts.SKIN_PRESETS[i]["rim"]
		var selected := i == _skin_index
		var button := _color_buttons[i]
		button.add_theme_stylebox_override("normal", UiStyle.box(Color(color.r * 0.30, color.g * 0.30, color.b * 0.30, 0.92), Color(color.r, color.g, color.b, 0.80 if selected else 0.40), 3 if selected else 1, 8, 8.0, 4.0))
		button.add_theme_stylebox_override("hover", UiStyle.box(Color(color.r * 0.45, color.g * 0.45, color.b * 0.45, 0.98), color, 3, 8, 8.0, 4.0))
		button.add_theme_stylebox_override("pressed", UiStyle.box(Color(color.r * 0.35, color.g * 0.35, color.b * 0.35, 1.0), color, 3, 8, 8.0, 4.0))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.35 if selected else 0.0))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_font_size_override("font_size", 12)
		UiStyle.wire_sfx(button)


func _style_item_button(id: StringName, selected: bool) -> void:
	var button: Button = _item_buttons.get(id, null)
	if button == null:
		return
	UiStyle.style_button(button, &"primary" if selected else &"secondary", UiStyle.ACCENT, 13, 20)


func _row(label_text: String, control: Control) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := UiStyle.label(label_text, 12, UiStyle.TEXT_DIM)
	label.custom_minimum_size = Vector2(84.0, 0.0)
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _make_button(text: String, icon_id: StringName, kind: StringName, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = UiStyle.icon(icon_id)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, 46.0)
	UiStyle.style_button(button, kind, UiStyle.ACCENT, 14, 20)
	button.pressed.connect(callback)
	return button


# ------------------------------------------------------------------ actions

func _current_loadout() -> LoadoutConfig:
	var cfg := LoadoutConfig.new()
	var edited := _name_edit.text.strip_edges() if _name_edit != null else ""
	cfg.display_name = edited if not edited.is_empty() else "ET"
	cfg.skin_id = _skin_index
	cfg.accent_color = Consts.SKIN_PRESETS[_skin_index]["rim"]
	var accessories := PackedStringArray()
	for id in _selected_accessories:
		accessories.append(String(id))
	cfg.accessory_ids = accessories
	cfg.starting_weapon_id = &"pulse_rifle"
	return cfg


func _apply_loadout(refresh_preview: bool = false) -> void:
	var cfg := _current_loadout()
	NetworkManager.local_display_name = cfg.display_name
	NetworkManager.set_local_loadout(cfg)
	if refresh_preview and _preview != null and _preview_panel != null and _preview_panel.visible:
		_preview.set_loadout(cfg)


func _on_play_pressed() -> void:
	_apply_loadout()
	NetworkManager.start_solo()


func _on_color_pressed(index: int) -> void:
	_skin_index = clampi(index, 0, Consts.SKIN_PRESETS.size() - 1)
	_style_color_buttons()
	_apply_loadout(true)


func _on_item_toggled(toggled_on: bool, id: StringName) -> void:
	if toggled_on:
		if not _selected_accessories.has(id):
			_selected_accessories.append(id)
	else:
		_selected_accessories.erase(id)
	_style_item_button(id, toggled_on)
	_apply_loadout(true)


func _on_host_pressed() -> void:
	_local_ready = false
	_apply_loadout()
	var err := NetworkManager.host_game()
	if err != OK:
		_on_error("Falha ao hospedar: %s" % error_string(err))
		return
	_status_label.text = "Hospedando na porta %d — aguardando ETs" % Consts.DEFAULT_PORT
	_refresh_roster()


func _on_join_pressed() -> void:
	_local_ready = false
	_apply_loadout()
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
	_status_label.text = "Conexão perdida."
	_local_ready = false
	_refresh_controls()


# ------------------------------------------------------------------ roster view

func _refresh_roster() -> void:
	var lines := PackedStringArray()
	var roster := NetworkManager.roster
	for e in roster.entries:
		lines.append("  [%d]  %-16s  %s" % [e.slot + 1, e.display_name, "PRONTO" if e.ready else "....."])
	if lines.is_empty():
		lines.append("  (vazio — hospede ou entre)")
	_roster_label.text = "SALA  %d/5\n\n%s" % [roster.size(), "\n".join(lines)]
	_refresh_controls()


func _refresh_controls() -> void:
	var online := NetworkManager.is_online()
	var host := online and NetworkManager.is_host()
	_host_button.disabled = online
	_join_button.disabled = online
	_ready_button.disabled = not online
	_start_button.disabled = not (host and NetworkManager.roster.all_ready())
	_ready_button.text = "CANCELAR PRONTO" if _local_ready else "PRONTO"
