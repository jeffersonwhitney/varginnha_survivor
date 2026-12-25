class_name DamageIndicator
extends Control

## Screen-space damage feedback for the local ET: a red screen-edge pulse plus an
## arc + arrow around the screen centre pointing towards whoever hit the player
## ("where did this damage come from?"). Fed by EventBus.player_damaged.

const LIFETIME := 1.1
const ARC_RADIUS := 150.0
const ARC_HALF_ANGLE := 0.30
const ARC_WIDTH := 9.0
const ARROW_SIZE := 11.0
const PULSE_ALPHA := 0.16
const PULSE_BANDS := 6
const PULSE_BAND_WIDTH := 18.0

var _arena: Node = null
var _hits: Array = []


func setup(arena: Node) -> void:
	_arena = arena
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Registers a hit. `from_pos` is the attacker position (Vector3.ZERO = unknown,
## shows only the pulse).
func add_hit(from_pos: Vector3) -> void:
	if _arena == null:
		return
	var entry := {"t": LIFETIME, "has_dir": false, "angle": 0.0}
	var local: Node3D = _arena.get_local_player()
	var cam := get_viewport().get_camera_3d()
	if local != null and cam != null and from_pos.length_squared() > 0.01:
		var world := Vector3(from_pos.x, local.global_position.y + 1.0, from_pos.z)
		var dir2d: Vector2 = cam.unproject_position(world) - cam.unproject_position(local.global_position + Vector3(0.0, 1.0, 0.0))
		if dir2d.length_squared() > 0.5:
			entry["has_dir"] = true
			entry["angle"] = dir2d.angle()
	_hits.append(entry)
	visible = true


func _process(delta: float) -> void:
	if _hits.is_empty():
		return
	var i := _hits.size() - 1
	while i >= 0:
		var hit: Dictionary = _hits[i]
		hit["t"] = float(hit["t"]) - delta
		if float(hit["t"]) <= 0.0:
			_hits.remove_at(i)
		i -= 1
	queue_redraw()
	if _hits.is_empty():
		visible = false


func _draw() -> void:
	if _hits.is_empty():
		return
	var strongest := 0.0
	for hit in _hits:
		strongest = maxf(strongest, float(hit["t"]) / LIFETIME)
	# Draw against the viewport rect, never the control rect: the Control is
	# full-rect anchored but was resolving to a 0x0 rect on some layouts, which
	# pinned the whole indicator to the top-left corner.
	var vp := get_viewport_rect().size
	_draw_pulse(strongest, vp)
	var center := vp * 0.5
	for hit in _hits:
		if not bool(hit["has_dir"]):
			continue
		var k: float = clampf(float(hit["t"]) / LIFETIME * 1.4, 0.0, 1.0)
		var angle: float = float(hit["angle"])
		var points := PackedVector2Array()
		var steps := 12
		for s in steps + 1:
			var a: float = angle - ARC_HALF_ANGLE + (2.0 * ARC_HALF_ANGLE) * float(s) / float(steps)
			points.append(center + Vector2(cos(a), sin(a)) * ARC_RADIUS)
		draw_polyline(points, Color(1.0, 0.22, 0.16, 0.85 * k), ARC_WIDTH, true)
		var tip_dir := Vector2(cos(angle), sin(angle))
		var side := Vector2(-tip_dir.y, tip_dir.x)
		var base := center + tip_dir * ARC_RADIUS
		var tip := base + tip_dir * ARROW_SIZE * 1.8
		draw_colored_polygon(PackedVector2Array([
			tip, base + side * ARROW_SIZE, base - side * ARROW_SIZE,
		]), Color(1.0, 0.34, 0.24, 0.95 * k))


func _draw_pulse(strength: float, vp: Vector2) -> void:
	for b in PULSE_BANDS:
		var alpha: float = PULSE_ALPHA * strength * (1.0 - float(b) / float(PULSE_BANDS))
		var inset := float(b) * PULSE_BAND_WIDTH
		var rect := Rect2(Vector2(inset, inset), vp - Vector2(inset, inset) * 2.0)
		if rect.size.x <= PULSE_BAND_WIDTH or rect.size.y <= PULSE_BAND_WIDTH:
			break
		draw_rect(rect, Color(1.0, 0.12, 0.08, alpha), false, PULSE_BAND_WIDTH)
