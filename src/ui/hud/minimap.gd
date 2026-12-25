class_name Minimap
extends Control

## Bottom-left minimap: ETs (green), crystals (blue) and the horde (red).
## Drawn directly from the renderer positions at ~10 Hz.

const REDRAW_INTERVAL := 0.1

var _arena: Node = null
var _accum: float = 0.0


func setup(arena: Node) -> void:
	_arena = arena
	custom_minimum_size = Vector2(172.0, 172.0)
	size = Vector2(172.0, 172.0)
	clip_contents = true


func _process(delta: float) -> void:
	_accum += delta
	if _accum >= REDRAW_INTERVAL:
		_accum = 0.0
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.03, 0.045, 0.06, 0.88), true)
	draw_rect(rect, Color(0.42, 0.95, 0.62, 0.30), false, 1.0)
	draw_rect(rect.grow(-1.0), Color(0.10, 0.14, 0.18, 0.9), false, 1.0)
	if _arena == null:
		return

	var half := Consts.ARENA_HALF_EXTENT
	var s := size.x / (half * 2.0)

	var horde: Node = _arena.get_horde()
	if horde != null and horde.renderer != null:
		for p in horde.renderer.get_display_positions():
			draw_circle(_to_map(p, half, s), 1.5, Color(0.92, 0.36, 0.30, 0.85))

	var pickups: Node = _arena.get_pickups()
	if pickups != null:
		for p in pickups.get_display_positions():
			draw_circle(_to_map(p, half, s), 1.2, Color(0.30, 1.00, 0.55, 0.90))

	var players: Dictionary = _arena.get_players()
	for peer_id in players:
		var pl: Node3D = players[peer_id]
		if pl == null:
			continue
		var pos: Vector3 = pl.get_visual_position()
		var color := Color(0.35, 0.95, 0.55)
		if pl.loadout != null:
			color = pl.loadout.accent_color
		if peer_id == NetworkManager.local_id():
			color = color.lerp(Color.WHITE, 0.55)
		draw_circle(_to_map(pos, half, s), 3.4, color)


func _to_map(p: Vector3, half: float, s: float) -> Vector2:
	return Vector2((p.x + half) * s, (p.z + half) * s)
