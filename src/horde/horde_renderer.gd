class_name HordeRenderer
extends Node3D

## Draws the common horde with one MultiMesh per archetype.
## Host: targets are pulled from HordeSim every frame (sync_from_sim).
## Clients: targets arrive from snapshots (update_target).
## Instance slots are dense (swap-remove) so visible_instance_count == alive.

const SMOOTH_SPEED := 18.0

var _archetypes: Array[EnemyArchetype] = []
var _mesh_offset: PackedFloat32Array = PackedFloat32Array()
var _mm: Array[MultiMesh] = []
var _mmi: Array[MultiMeshInstance3D] = []
var _slot_row: Array[PackedInt32Array] = []
var _arch_count: PackedInt32Array = PackedInt32Array()

var _row_capacity: int = Consts.HORDE_CAPACITY
var _row_high: int = 0
var _row_free: PackedInt32Array = PackedInt32Array()
var _row_by_id: Dictionary = {}
var _row_id: PackedInt32Array = PackedInt32Array()
var _row_arch: PackedInt32Array = PackedInt32Array()
var _row_slot: PackedInt32Array = PackedInt32Array()
var _tx: PackedFloat32Array = PackedFloat32Array()
var _tz: PackedFloat32Array = PackedFloat32Array()
var _tyaw: PackedFloat32Array = PackedFloat32Array()
var _cx: PackedFloat32Array = PackedFloat32Array()
var _cz: PackedFloat32Array = PackedFloat32Array()
var _cyaw: PackedFloat32Array = PackedFloat32Array()
var _phase: PackedFloat32Array = PackedFloat32Array()
var _variant: PackedFloat32Array = PackedFloat32Array()
var _tflash: PackedFloat32Array = PackedFloat32Array()
var _tstate: PackedFloat32Array = PackedFloat32Array()


func setup(archetypes: Array[EnemyArchetype]) -> void:
	_archetypes = archetypes
	_row_arch.resize(_row_capacity)
	_row_slot.resize(_row_capacity)
	_row_id.resize(_row_capacity)
	_tx.resize(_row_capacity)
	_tz.resize(_row_capacity)
	_tyaw.resize(_row_capacity)
	_cx.resize(_row_capacity)
	_cz.resize(_row_capacity)
	_cyaw.resize(_row_capacity)
	_phase.resize(_row_capacity)
	_variant.resize(_row_capacity)
	_tflash.resize(_row_capacity)
	_tstate.resize(_row_capacity)

	var shader := load("res://assets/shaders/horde_instanced.gdshader") as Shader
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337

	for i in archetypes.size():
		var a := archetypes[i]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = a.mesh if a.mesh != null else CapsuleMesh.new()
		mm.instance_count = maxi(a.max_instances, 1)
		mm.visible_instance_count = 0
		# Keep the mesh standing on the ground plane (capsules/boxes are centred).
		_mesh_offset.append(-mm.mesh.get_aabb().position.y)

		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("base_color", a.color)
		mat.set_shader_parameter("bob_amplitude", a.bob_amplitude)
		mat.set_shader_parameter("bob_speed", a.bob_speed)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Mm_%s" % String(a.id)
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

		_mm.append(mm)
		_mmi.append(mmi)
		var slots := PackedInt32Array()
		slots.resize(maxi(a.max_instances, 1))
		_slot_row.append(slots)
		_arch_count.append(0)

	for r in _row_capacity:
		_phase[r] = rng.randf()
		_variant[r] = rng.randf()


# ------------------------------------------------------------------ row management

func _alloc_row() -> int:
	var reused := _take_free()
	if reused >= 0:
		return reused
	if _row_high >= _row_capacity:
		return -1
	var row := _row_high
	_row_high += 1
	return row


func _take_free() -> int:
	if _row_free.is_empty():
		return -1
	var row := _row_free[_row_free.size() - 1]
	_row_free.remove_at(_row_free.size() - 1)
	return row


func _free_row(row: int) -> void:
	_row_free.append(row)


func add_enemy(enemy_id: int, arch_index: int) -> void:
	if _row_by_id.has(enemy_id):
		return
	if arch_index < 0 or arch_index >= _mm.size():
		return
	if _arch_count[arch_index] >= _slot_row[arch_index].size():
		return
	var row := _alloc_row()
	if row < 0:
		return
	var slot := _arch_count[arch_index]
	_row_id[row] = enemy_id
	_row_arch[row] = arch_index
	_row_slot[row] = slot
	_row_by_id[enemy_id] = row
	_slot_row[arch_index][slot] = row
	_arch_count[arch_index] = slot + 1
	_tx[row] = 0.0
	_tz[row] = 0.0
	_tyaw[row] = 0.0
	_cx[row] = 0.0
	_cz[row] = 0.0
	_cyaw[row] = 0.0
	_tflash[row] = 0.0
	_tstate[row] = 1.0
	_mm[arch_index].visible_instance_count = _arch_count[arch_index]
	_mmi[arch_index].visible = true


func remove_enemy(enemy_id: int) -> void:
	var row: int = _row_by_id.get(enemy_id, -1)
	if row < 0:
		return
	var arch := _row_arch[row]
	var slot := _row_slot[row]
	var last_slot := _arch_count[arch] - 1
	if slot != last_slot:
		var moved_row := _slot_row[arch][last_slot]
		_copy_row(row, moved_row)
		_slot_row[arch][slot] = moved_row
		_row_by_id[_row_id[moved_row]] = row
	_arch_count[arch] = last_slot
	_mm[arch].visible_instance_count = last_slot
	_row_by_id.erase(enemy_id)
	_free_row(row)


func _copy_row(dst: int, src: int) -> void:
	_row_id[dst] = _row_id[src]
	_row_arch[dst] = _row_arch[src]
	_row_slot[dst] = _row_slot[src]
	_tx[dst] = _tx[src]
	_tz[dst] = _tz[src]
	_tyaw[dst] = _tyaw[src]
	_cx[dst] = _cx[src]
	_cz[dst] = _cz[src]
	_cyaw[dst] = _cyaw[src]
	_tflash[dst] = _tflash[src]
	_tstate[dst] = _tstate[src]
	_phase[dst] = _phase[src]
	_variant[dst] = _variant[src]


# ------------------------------------------------------------------ target updates

## Client path: one enemy from a snapshot.
func update_target(enemy_id: int, x: float, z: float, yaw: float, flags: int) -> void:
	var row: int = _row_by_id.get(enemy_id, -1)
	if row < 0:
		return
	_tx[row] = x
	_tz[row] = z
	_tyaw[row] = yaw
	_tflash[row] = 1.0 if (flags & 1) != 0 else 0.0
	_tstate[row] = 0.0 if (flags & 2) != 0 else 1.0


## Host path: pull every live enemy straight from the simulation arrays.
func sync_from_sim(sim: HordeSim) -> void:
	var n := sim.count
	for i in n:
		var row: int = _row_by_id.get(sim.id_at(i), -1)
		if row < 0:
			continue
		var p := sim.pos_at(i)
		_tx[row] = p.x
		_tz[row] = p.z
		_tyaw[row] = sim.yaw_at(i)
		_tflash[row] = clampf(sim.flash_at(i) / Consts.HIT_FLASH_TIME, 0.0, 1.0)
		_tstate[row] = 0.0 if (sim.flags_at(i) & 2) != 0 else 1.0


func _process(delta: float) -> void:
	var t := 1.0 - exp(-SMOOTH_SPEED * delta)
	for arch in _mm.size():
		var used := _arch_count[arch]
		if used == 0:
			continue
		var mm := _mm[arch]
		var slots := _slot_row[arch]
		for s in used:
			var row := slots[s]
			_cx[row] = lerpf(_cx[row], _tx[row], t)
			_cz[row] = lerpf(_cz[row], _tz[row], t)
			_cyaw[row] = lerp_angle(_cyaw[row], _tyaw[row], t)
			mm.set_instance_transform(s, Transform3D(Basis(Vector3.UP, _cyaw[row]), Vector3(_cx[row], _mesh_offset[arch], _cz[row])))
			mm.set_instance_custom_data(s, Color(_tflash[row], _phase[row], _variant[row], _tstate[row]))


# ------------------------------------------------------------------ queries (HUD / tests)

func alive_count() -> int:
	var total := 0
	for c in _arch_count:
		total += c
	return total


func debug_counts() -> Dictionary:
	var out := {}
	for i in _arch_count.size():
		out[String(_archetypes[i].id)] = _arch_count[i]
	return out


func get_display_positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	for arch in _mm.size():
		var slots := _slot_row[arch]
		for s in _arch_count[arch]:
			var row := slots[s]
			out.append(Vector3(_cx[row], 0.0, _cz[row]))
	return out
