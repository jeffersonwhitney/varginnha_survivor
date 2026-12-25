class_name Consts
extends RefCounted

## Central tuning table for Slice 0. Values that must match on every peer live
## here so host and clients never disagree.

# ---------------------------------------------------------------- network
const CH_CONTROL := 0          # reliable: lobby, match start, critical events
const CH_INPUT := 1            # client -> host, unreliable_ordered
const CH_STATE := 2            # host -> clients, unreliable (snapshots, fx)
const CH_EVENT := 3            # host -> clients, reliable (spawn/despawn/level-up)

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 5         # 1 host + 4 friends
const MAX_CLIENTS := 4         # ENet does not count the host: 4 clients + host = 5 players
const INPUT_SEND_HZ := 20.0
const PLAYER_SYNC_INTERVAL := 0.033
const HORDE_SIM_HZ := 15.0
const HORDE_SNAPSHOT_HZ := 10.0
const CRYSTAL_SIM_HZ := 15.0
const CRYSTAL_SNAPSHOT_HZ := 5.0

# ---------------------------------------------------------------- world
const ARENA_HALF_EXTENT := 64.0
const CHUNK_SIZE := 16.0
const STREAM_RADIUS_CHUNKS := 2
const OBSTACLE_CELL_SIZE := 4.0
const SPAWN_CLEARING_RADIUS := 7.0

# ---------------------------------------------------------------- player
const PLAYER_SPEED := 5.0
const PLAYER_MAX_HP := 100.0
const PLAYER_SPAWN_RADIUS := 3.5
const PLAYER_PICKUP_RADIUS := 2.5
const PLAYER_MAGNET_SPEED := 11.0
const PLAYER_VISUAL_SMOOTH_SPEED := 16.0
const PLAYER_ANIM_IDLE := 0
const PLAYER_ANIM_RUN := 1
const PLAYER_DOWN_TIME := 3.0
const PLAYER_DOWN_REVIVE_RATIO := 0.5
const PLAYER_HURT_FLASH_TIME := 0.22

# ---------------------------------------------------------------- horde
const HORDE_MAX_ALIVE := 250
const HORDE_CAPACITY := 384
const GRID_CELL_SIZE := 2.5
const SEPARATION_RADIUS := 0.9
const SEPARATION_WEIGHT := 0.55
const SEPARATION_MAX_NEIGHBORS := 8
const HORDE_LOD_DISTANCE := 50.0
const HORDE_SPAWN_RING_MIN := 16.0
const HORDE_SPAWN_RING_MAX := 23.0
# Enemy projectiles (host simulates travel; clients render the bolt cosmetically).
const ENEMY_PROJ_SPEED := 13.0
const ENEMY_PROJ_HIT_RADIUS := 0.65
const ENEMY_RANGED_MIN_RANGE := 2.5
const HIT_FLASH_TIME := 0.15

# ---------------------------------------------------------------- crystals
const CRYSTAL_CAPACITY := 256
const CRYSTAL_PICKUP_DISTANCE := 0.7
const CRYSTAL_KIND_GREEN := 0
const CRYSTAL_KIND_BLUE := 1
const CRYSTAL_GREEN_XP := 3
const CRYSTAL_BLUE_XP := 10

# ---------------------------------------------------------------- tables
const DATA_ENEMIES_DIR := "res://data/enemies/"
const DATA_UPGRADES_DIR := "res://data/upgrades/"
const DATA_WEAPONS_DIR := "res://data/weapons/"

const WEAPON_IDS := [&"pulse_rifle", &"arc_emitter", &"plasma_orb"]
# Index = wire value (0 = none). Only append: existing indices must never move.
const ACCESSORY_IDS := [
	&"", &"antenna", &"backpack", &"visor", &"hat", &"glasses", &"cape", &"armor",
]

# Skin presets selected by LoadoutConfig.skin_id.
const SKIN_PRESETS := [
	{"tint": Color(1.00, 1.00, 1.00), "rim": Color(0.25, 0.95, 0.55), "rim_strength": 0.9},
	{"tint": Color(0.78, 0.80, 0.88), "rim": Color(0.55, 0.70, 1.00), "rim_strength": 0.9},
	{"tint": Color(0.85, 1.00, 0.72), "rim": Color(0.70, 1.00, 0.25), "rim_strength": 1.1},
	{"tint": Color(1.00, 0.82, 0.72), "rim": Color(1.00, 0.55, 0.20), "rim_strength": 1.1},
]
