class_name Nameplates
extends Control

## World-anchored name + HP bar above every ET (as in the reference render).
## Drawn in 2D from the camera projection so the text stays crisp at any zoom.
## Redraws at 20 Hz; purely visual, works on host and clients (positions and HP
## are already replicated).

const REDRAW_HZ := 20.0
const NAME_SIZE := 14
const BAR_WIDTH := 68.0
const BAR_HEIGHT := 6.0
const BAR_GAP := 5.0
const HEAD_OFFSET := 2.25

var _arena: Node = null
var _accum: float = 0.0


func setup(arena: Node) -> void:
	_arena = arena
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_accum += delta
	if _accum < 1.0 / REDRAW_HZ:
		return
	_accum = 0.0
	queue_redraw()


func _draw() -> void:
	if _arena == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var font := ThemeDB.fallback_font
	var players: Dictionary = _arena.get_players()
	for peer_id in players:
		var p: Node3D = players[peer_id]
		if p == null or not is_instance_valid(p):
			continue
		var world: Vector3 = p.get_visual_position() + Vector3(0.0, HEAD_OFFSET, 0.0)
		if cam.is_position_behind(world):
			continue
		var screen: Vector2 = cam.unproject_position(world)

		var accent := Color(0.35, 0.95, 0.55)
		var loadout: LoadoutConfig = p.loadout
		if loadout != null:
			accent = loadout.accent_color
		var text := String(p.display_name).to_upper()
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE)
		var text_pos := screen - Vector2(text_size.x * 0.5, 0.0)
		draw_string_outline(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, 4, Color(0.0, 0.0, 0.0, 0.85))
		draw_string(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, accent)

		var ratio := clampf(float(p.hp) / maxf(float(p.max_hp), 1.0), 0.0, 1.0)
		var bar_pos := screen + Vector2(-BAR_WIDTH * 0.5, text_size.y * 0.35 + BAR_GAP)
		draw_rect(Rect2(bar_pos - Vector2(1.5, 1.5), Vector2(BAR_WIDTH + 3.0, BAR_HEIGHT + 3.0)), Color(0.0, 0.0, 0.0, 0.78), true)
		draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(0.10, 0.12, 0.14, 0.92), true)
		if ratio > 0.0:
			draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH * ratio, BAR_HEIGHT)), accent, true)
