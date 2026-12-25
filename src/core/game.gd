extends Node

## Autoload `Game`: global match state shared by every peer.

signal match_started(config: MatchConfig)

var match_state: MatchConfig = null
var run_rng := RandomNumberGenerator.new()
var run_time: float = 0.0
var run_active: bool = false

const ARENA_SCENE := "res://scenes/arena/arena.tscn"


func begin_match(config: MatchConfig) -> void:
	match_state = config
	run_rng.seed = config.map_seed ^ 0x5DEECE66D
	run_time = 0.0
	run_active = false
	match_started.emit(config)
	get_tree().change_scene_to_file(ARENA_SCENE)


func end_match() -> void:
	run_active = false
	run_time = 0.0
	match_state = null


func _physics_process(delta: float) -> void:
	if run_active:
		run_time += delta
