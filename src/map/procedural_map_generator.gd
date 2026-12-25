extends Node3D

## Deterministic chunked map. Each chunk seeds its own RNG from
## (map_seed, chunk_x, chunk_y) only, so every peer builds the exact same
## props, colliders and horde obstacles. Chunks are generated lazily around the
## players and never unloaded (the Slice 0 arena is a fixed 128 m square).

@export var arena_half_extent: float = Consts.ARENA_HALF_EXTENT
@export var chunk_size: float = Consts.CHUNK_SIZE
@export var stream_radius: int = Consts.STREAM_RADIUS_CHUNKS
@export var ground_texture_path: String = "res://assets/textures/terrain/ground_diff.jpg"
@export var prop_dir: String = "res://data/props/"

var map_seed: int = 0
var player_positions: PackedVector3Array = PackedVector3Array()

var _prop_defs: Array[PropDef] = []
var _chunks: Dictionary = {}
var _obstacle_grid: Dictionary = {}
var _empty_obstacles: PackedVector4Array = PackedVector4Array()
var _trail_noise: FastNoiseLite = null
var _chunks_per_side: int = 0
var _stream_accum: float = 0.0


func setup(p_seed: int) -> void:
	map_seed = p_seed
	_chunks_per_side = int(round(arena_half_extent * 2.0 / chunk_size))
	_trail_noise = FastNoiseLite.new()
	_trail_noise.seed = int(p_seed & 0x7FFFFFFF)
	_trail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_trail_noise.frequency = 0.012
	_load_prop_defs()
	_build_ground()


func _load_prop_defs() -> void:
	_prop_defs.clear()
	var seen: Dictionary = {}
	var files := DirAccess.get_files_at(prop_dir)
	for f in files:
		var file_name := String(f)
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var res: Resource = load(prop_dir + file_name)
		if res is PropDef and not seen.has(res.id):
			seen[res.id] = true
			_prop_defs.append(res)
	_prop_defs.sort_custom(_sort_props)


func _sort_props(a: PropDef, b: PropDef) -> bool:
	return String(a.id) < String(b.id)


func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	add_child(body)

	var plane := PlaneMesh.new()
	plane.size = Vector2(arena_half_extent * 2.0, arena_half_extent * 2.0)
	var mi := MeshInstance3D.new()
	mi.name = "GroundMesh"
	mi.mesh = plane
	var mat := StandardMaterial3D.new()
	var tex := load(ground_texture_path) as Texture2D
	if tex != null:
		mat.albedo_texture = tex
		mat.uv1_scale = Vector3(arena_half_extent * 0.4, arena_half_extent * 0.4, 1.0)
	mat.albedo_color = Color(0.52, 0.55, 0.50)
	mat.roughness = 1.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)

	var shape := CollisionShape3D.new()
	shape.name = "GroundShape"
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)


# ------------------------------------------------------------------ streaming

func _process(delta: float) -> void:
	if map_seed == 0 and _chunks.is_empty():
		return
	_stream_accum += delta
	if _stream_accum < 0.25 or player_positions.is_empty():
		return
	_stream_accum = 0.0

	for p in player_positions:
		var cx := int(floor((p.x + arena_half_extent) / chunk_size))
		var cz := int(floor((p.z + arena_half_extent) / chunk_size))
		for ox in range(-stream_radius, stream_radius + 1):
			for oz in range(-stream_radius, stream_radius + 1):
				var c := Vector2i(cx + ox, cz + oz)
				if c.x < 0 or c.y < 0 or c.x >= _chunks_per_side or c.y >= _chunks_per_side:
					continue
				if not _chunks.has(c):
					_generate_chunk(c)


func chunk_seed_for(c: Vector2i) -> int:
	return ((map_seed * 73856093) ^ (c.x * 19349663) ^ (c.y * 83492791)) & 0x7FFFFFFF


func _generate_chunk(c: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed_for(c)

	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [c.x, c.y]
	add_child(root)
	_chunks[c] = root

	var body := StaticBody3D.new()
	body.name = "Colliders"
	root.add_child(body)

	var origin_x := float(c.x) * chunk_size - arena_half_extent
	var origin_z := float(c.y) * chunk_size - arena_half_extent

	for def in _prop_defs:
		var data := PropMeshCache.get_prop_data(def.scene)
		if data.is_empty():
			continue
		var target_count: int = clampi(int(round(def.density)) + rng.randi_range(-1, 1), 0, def.max_per_chunk)
		var transforms: Array[Transform3D] = []
		var positions: Array[Vector2] = []
		var jitters: Array[float] = []
		for a in target_count * 3:
			if transforms.size() >= target_count:
				break
			var x := origin_x + rng.randf() * chunk_size
			var z := origin_z + rng.randf() * chunk_size
			var yaw := rng.randf() * TAU
			var jitter := rng.randf_range(maxf(def.scale_jitter.x, 0.1), maxf(def.scale_jitter.y, def.scale_jitter.x))
			if not _prop_allowed(x, z, def, positions):
				continue
			var f: float = def.target_height / float(data["height"]) * jitter
			var basis: Basis = Basis(Vector3.UP, yaw) * (data["basis"] as Basis) * f
			var y_off: float = float(data["y_offset"]) * f
			transforms.append(Transform3D(basis, Vector3(x, y_off, z)))
			positions.append(Vector2(x, z))
			jitters.append(jitter)
		if transforms.is_empty():
			continue

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = data["mesh"]
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Mm_%s" % String(def.id)
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if def.cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)

		if def.blocking:
			for i in positions.size():
				_add_obstacle(body, positions[i].x, positions[i].y, def, jitters[i])


func _prop_allowed(x: float, z: float, def: PropDef, placed: Array[Vector2]) -> bool:
	# Keep the spawn clearing open.
	if x * x + z * z < Consts.SPAWN_CLEARING_RADIUS * Consts.SPAWN_CLEARING_RADIUS:
		return false
	# Dirt trails stay walkable: blocking props avoid the trail mask.
	var trail := absf(_trail_noise.get_noise_2d(x, z)) if _trail_noise != null else 1.0
	if def.blocking and trail < 0.12:
		return false
	if def.is_grass and trail >= 0.12:
		return false
	# No overlapping props inside the same chunk.
	var min_dist := 2.2 if def.blocking else 0.8
	var min_d2 := min_dist * min_dist
	for p in placed:
		var dx := p.x - x
		var dz := p.y - z
		if dx * dx + dz * dz < min_d2:
			return false
	return true


func _add_obstacle(body: StaticBody3D, x: float, z: float, def: PropDef, jitter: float) -> void:
	var radius := maxf(def.collision_radius * jitter, 0.05)
	var height := maxf(def.target_height * jitter * 0.6, 0.2)

	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	var shape := CollisionShape3D.new()
	shape.shape = cylinder
	shape.position = Vector3(x, height * 0.5, z)
	body.add_child(shape)

	# Circular obstacle shared with HordeSim (no physics query in the horde loop).
	var key := Vector2i(
		int(floor((x + arena_half_extent) / Consts.OBSTACLE_CELL_SIZE)),
		int(floor((z + arena_half_extent) / Consts.OBSTACLE_CELL_SIZE)))
	var list: PackedVector4Array = _obstacle_grid.get(key, PackedVector4Array())
	list.append(Vector4(x, z, radius, height))
	_obstacle_grid[key] = list


func get_obstacle_cell(key: Vector2i) -> PackedVector4Array:
	return _obstacle_grid.get(key, _empty_obstacles)


func chunk_count() -> int:
	return _chunks.size()