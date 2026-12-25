extends Node

## Headless horde benchmark: steps HordeSim with 250 enemies for 600 ticks.
## Usage:
##   godot --headless --path . res://tests/bench_horde.tscn
## Slice 0 target: < 2 ms per step (15 Hz sim -> ~0.5 ms per 60 fps frame).

const TICKS := 600
const ENEMIES := 250
const PLAYERS := 5


func _ready() -> void:
	var archetypes := _load_archetypes()
	if archetypes.is_empty():
		print("[bench] FAIL: no archetypes in ", Consts.DATA_ENEMIES_DIR)
		get_tree().quit(1)
		return

	var sim := HordeSim.new()
	add_child(sim)
	sim.setup(archetypes)

	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in ENEMIES:
		sim.add(i % archetypes.size(), Vector3(rng.randf_range(-40.0, 40.0), 0.0, rng.randf_range(-40.0, 40.0)))

	var players := PackedVector3Array()
	for i in PLAYERS:
		players.append(Vector3(rng.randf_range(-12.0, 12.0), 0.0, rng.randf_range(-12.0, 12.0)))

	var step := 1.0 / Consts.HORDE_SIM_HZ
	for i in 10:
		sim.step(step, players)

	var start := Time.get_ticks_usec()
	for i in TICKS:
		sim.step(step, players)
	var span_us := Time.get_ticks_usec() - start
	var ms_per_step := float(span_us) / float(TICKS) / 1000.0

	print("[bench] archetypes=%d enemies=%d ticks=%d" % [archetypes.size(), ENEMIES, TICKS])
	print("[bench] sim step: %.3f ms (budget 2.000 ms) -> frame cost at 15 Hz / 60 fps: %.3f ms" % [ms_per_step, ms_per_step / 4.0])
	print("[bench] survivors=%d" % sim.count)

	# Snapshot size check (8 bytes per enemy + 6 byte header).
	var snapshot_bytes := 6 + sim.count * 8
	print("[bench] snapshot size: %d bytes -> %.1f KB/s at %d Hz" % [snapshot_bytes, float(snapshot_bytes) * Consts.HORDE_SNAPSHOT_HZ / 1024.0, int(Consts.HORDE_SNAPSHOT_HZ)])

	if ms_per_step <= 2.0:
		print("[bench] RESULT: PASS")
	else:
		print("[bench] RESULT: FAIL (over budget)")
	get_tree().quit(0 if ms_per_step <= 2.0 else 1)


func _load_archetypes() -> Array[EnemyArchetype]:
	var out: Array[EnemyArchetype] = []
	var seen: Dictionary = {}
	for f in DirAccess.get_files_at(Consts.DATA_ENEMIES_DIR):
		var file_name := String(f)
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var res: Resource = load(Consts.DATA_ENEMIES_DIR + file_name)
		if res is EnemyArchetype and not seen.has(res.id):
			seen[res.id] = true
			out.append(res)
	out.sort_custom(_sort_by_id)
	return out


func _sort_by_id(a: EnemyArchetype, b: EnemyArchetype) -> bool:
	return String(a.id) < String(b.id)
