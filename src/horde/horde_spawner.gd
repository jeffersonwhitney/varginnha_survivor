class_name HordeSpawner
extends Node

## Host-only wave director. Escalates the archetype mix over time:
## wave 1 soldiers + white-coat scientists, wave 2 adds yellow HAZMAT,
## wave 3 adds patrol drones, wave 4 adds the armoured APC.
## The whole table (cap + rate) scales with the squad size so a solo ET is not
## buried under a 5-player wave.

const WAVE_DURATION := 60.0

const WAVES := [
	{"max_alive": 45, "rate": 2.5, "weights": {&"soldier": 0.68, &"scientist": 0.32}},
	{"max_alive": 80, "rate": 4.0, "weights": {&"soldier": 0.55, &"scientist": 0.25, &"hazmat": 0.20}},
	{"max_alive": 130, "rate": 6.0, "weights": {&"soldier": 0.45, &"scientist": 0.20, &"hazmat": 0.23, &"drone": 0.12}},
	{"max_alive": 190, "rate": 8.0, "weights": {&"soldier": 0.42, &"scientist": 0.18, &"hazmat": 0.22, &"drone": 0.16, &"apc": 0.02}},
]

var wave: int = 1
var time_left: float = WAVE_DURATION
var progress: float = 0.0

var _elapsed: float = 0.0
var _spawn_accum: float = 0.0
var _rng: RandomNumberGenerator = null
var _archetypes: Array[EnemyArchetype] = []
var _arch_index: Dictionary = {}


func setup(archetypes: Array[EnemyArchetype], rng: RandomNumberGenerator) -> void:
	_archetypes = archetypes
	_rng = rng
	_arch_index.clear()
	for i in archetypes.size():
		_arch_index[archetypes[i].id] = i


func tick(dt: float, alive: int, players: PackedVector3Array, spawn_cb: Callable) -> void:
	if _rng == null:
		return
	_elapsed += dt
	wave = clampi(int(_elapsed / WAVE_DURATION) + 1, 1, WAVES.size())
	var w: Dictionary = WAVES[wave - 1]
	time_left = WAVE_DURATION - fmod(_elapsed, WAVE_DURATION)
	progress = clampf(1.0 - time_left / WAVE_DURATION, 0.0, 1.0)

	if players.is_empty():
		return
	var squad := clampf(0.55 + 0.15 * float(players.size()), 0.55, 1.35)
	var max_alive: int = int(round(float(w["max_alive"]) * squad))
	if alive >= max_alive:
		_spawn_accum = minf(_spawn_accum, 1.0)
		return

	_spawn_accum += dt * float(w["rate"]) * squad
	while _spawn_accum >= 1.0 and alive < max_alive:
		_spawn_accum -= 1.0
		var arch := _pick_archetype(w["weights"])
		if arch < 0:
			continue
		spawn_cb.call(arch, _spawn_position(players))
		alive += 1


func _pick_archetype(weights: Dictionary) -> int:
	var total := 0.0
	for id in weights:
		var idx := _eligible_index(id)
		if idx >= 0:
			total += float(weights[id])
	if total <= 0.0:
		return -1
	var r := _rng.randf() * total
	for id in weights:
		var idx := _eligible_index(id)
		if idx < 0:
			continue
		r -= float(weights[id])
		if r <= 0.0:
			return idx
	return -1


func _eligible_index(id: Variant) -> int:
	var key := StringName(id)
	if not _arch_index.has(key):
		return -1
	var idx: int = _arch_index[key]
	if _archetypes[idx].wave_min > wave:
		return -1
	return idx


func _spawn_position(players: PackedVector3Array) -> Vector3:
	var base: Vector3 = players[_rng.randi_range(0, players.size() - 1)]
	var angle := _rng.randf() * TAU
	var radius := _rng.randf_range(Consts.HORDE_SPAWN_RING_MIN, Consts.HORDE_SPAWN_RING_MAX)
	var limit := Consts.ARENA_HALF_EXTENT - 2.0
	return Vector3(
		clampf(base.x + cos(angle) * radius, -limit, limit),
		0.0,
		clampf(base.z + sin(angle) * radius, -limit, limit))
