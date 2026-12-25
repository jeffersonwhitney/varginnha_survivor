extends Node

## Autoload `Game`: global match state shared by every peer, plus the offline
## pause gate (pausing in multiplayer would freeze the host authority, so the
## tree is only ever paused when there is no ENet peer).

signal match_started(config: MatchConfig)

const ARENA_SCENE := "res://scenes/arena/arena.tscn"
const MENU_SCENE := "res://scenes/main/orchestrator.tscn"

var match_state: MatchConfig = null
var run_rng := RandomNumberGenerator.new()
var run_time: float = 0.0
var run_active: bool = false

var _pause_reasons: Dictionary = {}


func begin_match(config: MatchConfig) -> void:
	match_state = config
	run_rng.seed = config.map_seed ^ 0x5DEECE66D
	run_time = 0.0
	run_active = false
	clear_pause_reasons()
	match_started.emit(config)
	get_tree().change_scene_to_file(ARENA_SCENE)


func end_match() -> void:
	run_active = false
	run_time = 0.0
	match_state = null
	clear_pause_reasons()


## Drops the connection and goes back to the lobby (used by pause, game-over).
func leave_to_menu() -> void:
	clear_pause_reasons()
	NetworkManager.leave()
	end_match()
	AudioManager.stop_ambience()
	get_tree().change_scene_to_file(MENU_SCENE)


## New run with the same players: solo rebuilds the offline config, an online
## host asks the lobby to start again (clients follow via the match-start RPC).
func restart_match() -> void:
	clear_pause_reasons()
	AudioManager.stop_ambience()
	if NetworkManager.is_online() and NetworkManager.is_host():
		NetworkManager.request_start_match()
	elif not NetworkManager.is_online():
		NetworkManager.start_solo()


# ------------------------------------------------------------------ pause gate

func set_pause_reason(reason: StringName, active: bool) -> void:
	if active:
		_pause_reasons[reason] = true
	else:
		_pause_reasons.erase(reason)
	_apply_pause()


func clear_pause_reasons() -> void:
	_pause_reasons.clear()
	_apply_pause()


func is_paused_reason(reason: StringName) -> bool:
	return _pause_reasons.has(reason)


func _apply_pause() -> void:
	if not is_inside_tree():
		return
	get_tree().paused = (not NetworkManager.is_online()) and not _pause_reasons.is_empty()


func _physics_process(delta: float) -> void:
	if run_active:
		run_time += delta
