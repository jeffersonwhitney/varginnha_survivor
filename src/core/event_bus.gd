extends Node

## Autoload `EventBus`: local-only signals between gameplay and UI.
## Never used for networking (RPCs live in NetworkManager).

signal wave_changed(wave: int, time_left: float, progress: float)
signal level_up_offered(player_peer: int, upgrade_indices: PackedInt32Array)
signal level_up_resolved(player_peer: int)
signal upgrade_applied(player_peer: int, upgrade_index: int)
signal player_hp_changed(player_peer: int, hp: float, max_hp: float)
signal player_downed(player_peer: int, downed: bool)
signal shot_fired(origin: Vector3, target: Vector3, weapon_id: StringName)
signal game_over(stats: Dictionary)
