class_name UpgradeSelect
extends CanvasLayer

## Quick level-up card picker. Only the owner of the level-up sees it; the host
## rolls the cards and validates the pick.

var _root: ColorRect = null
var _card_box: HBoxContainer = null
var _queue: Array[PackedInt32Array] = []
var _open: bool = false


func _ready() -> void:
	layer = 10
	_root = ColorRect.new()
	_root.color = Color(0.02, 0.03, 0.04, 0.62)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	center.add_child(column)

	var title := Label.new()
	title.text = "EVOLUCAO DISPONIVEL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.75, 0.90, 0.80))
	column.add_child(title)

	_card_box = HBoxContainer.new()
	_card_box.add_theme_constant_override("separation", 12)
	_card_box.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_card_box)

	EventBus.level_up_offered.connect(_on_level_up_offered)


func _on_level_up_offered(player_peer: int, upgrade_indices: PackedInt32Array) -> void:
	if player_peer != NetworkManager.local_id() or upgrade_indices.is_empty():
		return
	_queue.append(upgrade_indices)
	if not _open:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_open = false
		_root.visible = false
		return
	_open = true
	_root.visible = true
	for child in _card_box.get_children():
		child.queue_free()
	var indices: PackedInt32Array = _queue[0]
	for index in indices:
		var def := UpgradePool.def_by_index(index)
		if def == null:
			continue
		_card_box.add_child(_build_card(def, index))


func _build_card(def: UpgradeDef, index: int) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.10, 0.96)
	style.border_color = def.rarity_color()
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(220.0, 150.0)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var header := Label.new()
	header.text = def.title
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", def.rarity_color())
	box.add_child(header)

	var desc := Label.new()
	desc.text = def.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.72, 0.78, 0.84))
	desc.custom_minimum_size = Vector2(190.0, 62.0)
	box.add_child(desc)

	var button := Button.new()
	button.text = "SELECIONAR"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_card_pressed.bind(index))
	box.add_child(button)
	return panel


func _on_card_pressed(index: int) -> void:
	NetworkManager.pick_upgrade(index)
	if not _queue.is_empty():
		_queue.remove_at(0)
	_show_next()
