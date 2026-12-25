extends Node3D

## Crystal drops (green = XP, blue = XP + energy). Host simulates the magnet and
## the pickup and streams compact snapshots at 5 Hz; every peer renders through
## two pooled MultiMeshes (one per colour).

const CAPACITY := Consts.CRYSTAL_CAPACITY
const SMOOTH_SPEED := 20.0

var _players: Array[Node] = []
var _running: bool = false
var _accum: float = 0.0
var _snap_accum: float = 0.0

# host-side simulation (dense, swap-remove)
var _count: int = 0
var _next_id: int = 1
var _id: PackedInt32Array = PackedInt32Array()
var _kind: PackedInt32Array = PackedInt32Array()
var _pos: PackedVector3Array = PackedVector3Array()
var _row_of: PackedInt32Array = PackedInt32Array()

# render rows (both host and clients)
var _row_high: int = 0
var _row_free: PackedInt32Array = PackedInt32Array()
var _row_by_id: Dictionary = {}
var _row_id: PackedInt32Array = PackedInt32Array()
var _row_kind: PackedInt32Array = PackedInt32Array()
var _tx: PackedFloat32Array = PackedFloat32Array()
var _tz: PackedFloat32Array = PackedFloat32Array()
var _cx: PackedFloat32Array = PackedFloat32Array()
var _cz: PackedFloat32Array = PackedFloat32Array()
var _phase: PackedFloat32Array = PackedFloat32Array()
var _mm: Array[MultiMesh] = []


func _ready() -> void:
	_id.resize(CAPACITY)
	_kind.resize(CAPACITY)
	_pos.resize(CAPACITY)
	_row_of.resize(CAPACITY)

	_row_id.resize(CAPACITY)
	_row_kind.resize(CAPACITY)
	_tx.resize(CAPACITY)
	_tz.resize(CAPACITY)
	_cx.resize(CAPACITY)
	_cz.resize(CAPACITY)
	_phase.resize(CAPACITY)

	var shader := load("res://assets/shaders/crystal_instanced.gdshader") as Shader
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for r in CAPACITY:
		_phase[r] = rng.randf()

	var colors := [Color(0.20, 1.00, 0.50), Color(0.25, 0.65, 1.00)]
	for kind in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var gem := SphereMesh.new()
		gem.radius = 0.16
		gem.height = 0.42
		gem.radial_segments = 4
		gem.rings = 2
		mm.mesh = gem
		mm.instance_count = CAPACITY
		mm.visible_instance_count = 0
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("crystal_color", colors[kind])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Mm_Crystal_%s" % ("Green" if kind == 0 else "Blue")
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_mm.append(mm)

	# Every slot starts collapsed (zero scale) so unused instances are invisible.
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0))
	for kind in 2:
		for r in CAPACITY:
			_mm[kind].set_instance_transform(r, hidden)


func add_player(player: Node) -> void:
	_players.append(player)


func start_run() -> void:
	_running = true


# ------------------------------------------------------------------ host: drops and magnet

func drop(pos: Vector3, archetype: EnemyArchetype) -> void:
	if not NetworkManager.is_host() or archetype == null:
		return
	var roll := Game.run_rng.randf()
	if roll < archetype.blue_crystal_chance:
		_add_crystal(pos, Consts.CRYSTAL_KIND_BLUE)
	elif roll < archetype.blue_crystal_chance + archetype.green_crystal_chance:
		_add_crystal(pos, Consts.CRYSTAL_KIND_GREEN)


func _add_crystal(origin: Vector3, kind: int) -> void:
	if _count >= CAPACITY:
		return
	var angle := Game.run_rng.randf() * TAU
	var radius := Game.run_rng.randf_range(0.2, 0.9)
	var pos := Vector3(origin.x + cos(angle) * radius, 0.0, origin.z + sin(angle) * radius)

	var enemy_id := _next_id
	_next_id = (_next_id + 1) & 0xFFFF
	if _next_id == 0:
		_next_id = 1

	var i := _count
	_count += 1
	_id[i] = enemy_id
	_kind[i] = kind
	_pos[i] = pos
	var row := _render_upsert(enemy_id, kind, pos.x, pos.z)
	_row_of[i] = row


func _sim_step(dt: float) -> void:
	if _players.is_empty():
		return
	var i := _count - 1
	while i >= 0:
		var p := _pos[i]
		var best := -1
		var best_d2 := 1e30
		for k in _players.size():
			var pl: Node3D = _players[k]
			if pl.has_method("is_downed") and pl.is_downed():
				continue
			var pp := pl.global_position
			var dxk := pp.x - p.x
			var dzk := pp.z - p.z
			var d2k := dxk * dxk + dzk * dzk
			if d2k < best_d2:
				best_d2 = d2k
				best = k
		if best >= 0:
			var pl: Node3D = _players[best]
			var dist := sqrt(best_d2)
			if dist <= Consts.CRYSTAL_PICKUP_DISTANCE:
				pl.add_xp(xp_for_kind(_kind[i]))
				var sfx: StringName = &"crystal_blue" if _kind[i] == Consts.CRYSTAL_KIND_BLUE else &"crystal"
				AudioManager.play(sfx, -9.0, 0.12)
				NetworkManager.broadcast_crystal_taken(_id[i], pl.peer_id)
				_free_render_row(_row_of[i])
				_remove_at(i)
			elif dist <= pl.stats.pickup_radius() and dist > 0.0001:
				var pp := pl.global_position
				var step_len := minf(Consts.PLAYER_MAGNET_SPEED * dt, dist)
				p.x += (pp.x - p.x) / dist * step_len
				p.z += (pp.z - p.z) / dist * step_len
				_pos[i] = p
		i -= 1


func _remove_at(i: int) -> void:
	var last := _count - 1
	if i != last:
		_id[i] = _id[last]
		_kind[i] = _kind[last]
		_pos[i] = _pos[last]
		_row_of[i] = _row_of[last]
	_count = last


static func xp_for_kind(kind: int) -> int:
	return Consts.CRYSTAL_BLUE_XP if kind == Consts.CRYSTAL_KIND_BLUE else Consts.CRYSTAL_GREEN_XP


func _physics_process(delta: float) -> void:
	if not _running or not NetworkManager.is_host():
		return
	_accum += delta
	var step := 1.0 / Consts.CRYSTAL_SIM_HZ
	while _accum >= step:
		_accum -= step
		_sim_step(step)

	_snap_accum += delta
	if _snap_accum >= 1.0 / Consts.CRYSTAL_SNAPSHOT_HZ:
		_snap_accum = 0.0
		NetworkManager.broadcast_crystal_snapshot(_build_snapshot())


func _build_snapshot() -> PackedByteArray:
	var n := _count
	var buf := PackedByteArray()
	buf.resize(2 + n * 7)
	buf.encode_u16(0, n)
	var offset := 2
	for i in n:
		buf.encode_u16(offset, _id[i] & 0xFFFF)
		buf.encode_u16(offset + 2, NetProtocol.world_to_q(_pos[i].x, Consts.ARENA_HALF_EXTENT))
		buf.encode_u16(offset + 4, NetProtocol.world_to_q(_pos[i].z, Consts.ARENA_HALF_EXTENT))
		buf.encode_u8(offset + 6, _kind[i])
		offset += 7
	return buf


# ------------------------------------------------------------------ client callbacks

func on_net_snapshot(bytes: PackedByteArray) -> void:
	if bytes.size() < 2:
		return
	var n := bytes.decode_u16(0)
	var offset := 2
	var half := Consts.ARENA_HALF_EXTENT
	for i in n:
		if offset + 7 > bytes.size():
			break
		var crystal_id := bytes.decode_u16(offset)
		var x := NetProtocol.q_to_world(bytes.decode_u16(offset + 2), half)
		var z := NetProtocol.q_to_world(bytes.decode_u16(offset + 4), half)
		_render_upsert(crystal_id, bytes.decode_u8(offset + 6), x, z)
		offset += 7


func on_net_taken(crystal_id: int, _by_peer: int) -> void:
	var row: int = _row_by_id.get(crystal_id, -1)
	if row >= 0:
		_free_render_row(row)
	AudioManager.play(&"crystal", -14.0, 0.15)


# ------------------------------------------------------------------ render rows (all peers)

func _render_upsert(crystal_id: int, kind: int, x: float, z: float) -> int:
	var row: int = _row_by_id.get(crystal_id, -1)
	if row >= 0:
		_tx[row] = x
		_tz[row] = z
		return row

	if not _row_free.is_empty():
		row = _row_free[_row_free.size() - 1]
		_row_free.remove_at(_row_free.size() - 1)
	elif _row_high < CAPACITY:
		row = _row_high
		_row_high += 1
		for mm in _mm:
			mm.visible_instance_count = _row_high
	else:
		return -1

	_row_id[row] = crystal_id
	_row_kind[row] = kind
	_row_by_id[crystal_id] = row
	_tx[row] = x
	_tz[row] = z
	_cx[row] = x
	_cz[row] = z
	return row


func _free_render_row(row: int) -> void:
	if row < 0 or row >= _row_high:
		return
	var crystal_id := _row_id[row]
	if _row_by_id.get(crystal_id, -1) == row:
		_row_by_id.erase(crystal_id)
	_row_id[row] = -1
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0))
	_mm[_row_kind[row]].set_instance_transform(row, hidden)
	_row_free.append(row)


func _process(delta: float) -> void:
	if _row_high == 0:
		return
	var t := 1.0 - exp(-SMOOTH_SPEED * delta)
	for row in _row_high:
		if _row_id[row] < 0:
			continue
		_cx[row] = lerpf(_cx[row], _tx[row], t)
		_cz[row] = lerpf(_cz[row], _tz[row], t)
		var mm := _mm[_row_kind[row]]
		mm.set_instance_transform(row, Transform3D(Basis.IDENTITY, Vector3(_cx[row], 0.35, _cz[row])))
		mm.set_instance_custom_data(row, Color(_phase[row], 0.0, 0.0, 0.0))


func debug_count() -> int:
	if NetworkManager.is_host():
		return _count
	var total := 0
	for row in _row_high:
		if _row_id[row] >= 0:
			total += 1
	return total


func get_display_positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	for row in _row_high:
		if _row_id[row] >= 0:
			out.append(Vector3(_cx[row], 0.0, _cz[row]))
	return out