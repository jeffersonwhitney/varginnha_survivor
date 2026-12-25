class_name UpgradeSelect
extends CanvasLayer

## Level-up card picker (survivor-like). Only the owner of the level-up sees it;
## the host rolls the cards and validates the pick. Offline the tree is paused
## while the cards are on screen (online the host must keep simulating).

var _root: ColorRect = null
var _card_box: HBoxContainer = null
var _hint_label: Label = null
var _queue: Array[PackedInt32Array] = []
var _open: bool = false
var _current_indices: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = ColorRect.new()
	_root.color = Color(0.015, 0.025, 0.035, 0.72)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 8)
	column.add_child(title_row)
	title_row.add_child(UiStyle.icon_rect(UiStyle.icon(&"ui_level"), 26.0, UiStyle.ACCENT_BRIGHT))
	title_row.add_child(UiStyle.label("EVOLUÇÃO DISPONÍVEL", 24, UiStyle.ACCENT_BRIGHT))

	_card_box = HBoxContainer.new()
	_card_box.add_theme_constant_override("separation", 16)
	_card_box.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_card_box)

	_hint_label = UiStyle.label("Clique em um card ou pressione 1 / 2 / 3", 12, UiStyle.TEXT_DIM)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint_label)

	EventBus.level_up_offered.connect(_on_level_up_offered)


func _on_level_up_offered(player_peer: int, upgrade_indices: PackedInt32Array) -> void:
	if player_peer != NetworkManager.local_id() or upgrade_indices.is_empty():
		return
	_queue.append(upgrade_indices)
	if not _open:
		AudioManager.play(&"level_up", -2.0, 0.0)
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_open = false
		_current_indices = PackedInt32Array()
		_root.visible = false
		Game.set_pause_reason(&"upgrade", false)
		return
	_open = true
	_root.visible = true
	Game.set_pause_reason(&"upgrade", true)
	for child in _card_box.get_children():
		child.queue_free()
	_current_indices = _queue[0]
	var slot := 0
	for index in _current_indices:
		var def := UpgradePool.def_by_index(index)
		if def == null:
			continue
		slot += 1
		_card_box.add_child(_build_card(def, index, slot))


func _build_card(def: UpgradeDef, index: int, slot: int) -> Control:
	var color := def.rarity_color()
	var card := Button.new()
	card.custom_minimum_size = Vector2(252.0, 330.0)
	card.focus_mode = Control.FOCUS_NONE
	card.add_theme_stylebox_override("normal", UiStyle.box(Color(0.045, 0.06, 0.075, 0.97), Color(color.r, color.g, color.b, 0.75), 2, 10, 0.0, 0.0))
	card.add_theme_stylebox_override("hover", UiStyle.box(Color(0.07, 0.10, 0.11, 0.99), color, 3, 10, 0.0, 0.0))
	card.add_theme_stylebox_override("pressed", UiStyle.box(Color(0.03, 0.05, 0.05, 1.0), color, 3, 10, 0.0, 0.0))
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	UiStyle.wire_sfx(card)
	card.pressed.connect(_on_card_pressed.bind(index))

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16.0
	box.offset_right = -16.0
	box.offset_top = 14.0
	box.offset_bottom = -14.0
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	top.add_child(_rarity_tag(def, color))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	top.add_child(UiStyle.label(str(slot), 12, UiStyle.TEXT_DIM))

	var icon_wrap := CenterContainer.new()
	icon_wrap.custom_minimum_size = Vector2(0.0, 120.0)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon_wrap)
	# Big, readable power-up icon (the SVG is authored at 64px and scales crisply).
	icon_wrap.add_child(UiStyle.icon_rect(UiStyle.icon(StringName(String(def.id))), 108.0, color))

	var header := UiStyle.label(def.title, 17, color)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(header)

	var desc := UiStyle.label(def.description, 12, UiStyle.TEXT)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(desc)

	var footer := UiStyle.label("SELECIONAR", 12, color)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(footer)
	return card


func _rarity_tag(def: UpgradeDef, color: Color) -> Control:
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UiStyle.box(Color(color.r * 0.18, color.g * 0.18, color.b * 0.18, 0.95), Color(color.r, color.g, color.b, 0.8), 1, 6, 8.0, 2.0))
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var names := ["COMUM", "RARO", "ÉPICO", "LENDÁRIO"]
	var r := clampi(int(def.rarity), 0, names.size() - 1)
	tag.add_child(UiStyle.label(names[r], 10, color))
	return tag


func _on_card_pressed(index: int) -> void:
	NetworkManager.pick_upgrade(index)
	if not _queue.is_empty():
		_queue.remove_at(0)
	_show_next()


func _unhandled_input(event: InputEvent) -> void:
	if not _open or _current_indices.is_empty():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	var slot := -1
	match key.keycode:
		KEY_1, KEY_KP_1:
			slot = 0
		KEY_2, KEY_KP_2:
			slot = 1
		KEY_3, KEY_KP_3:
			slot = 2
	if slot < 0 or slot >= _current_indices.size():
		return
	get_viewport().set_input_as_handled()
	_on_card_pressed(_current_indices[slot])
