class_name MatchConfig
extends RefCounted

## Sent once by the host when the match starts. Carries the synced map seed and
## the frozen roster (peer ids, slots, names, loadouts) used by every peer to
## build the exact same arena.

var map_seed: int = 0
var mode: StringName = &"waves"
var peer_ids: PackedInt32Array = PackedInt32Array()
var slots: PackedInt32Array = PackedInt32Array()
var display_names: PackedStringArray = PackedStringArray()
var loadouts: Array[LoadoutConfig] = []


func player_count() -> int:
	return peer_ids.size()


func index_of(peer_id: int) -> int:
	for i in peer_ids.size():
		if peer_ids[i] == peer_id:
			return i
	return -1


func encode() -> PackedByteArray:
	var buf := PackedByteArray()
	NetProtocol.put_u32(buf, map_seed)
	NetProtocol.put_string(buf, String(mode))
	NetProtocol.put_u8(buf, peer_ids.size())
	for i in peer_ids.size():
		NetProtocol.put_u32(buf, peer_ids[i])
		NetProtocol.put_u8(buf, slots[i])
		NetProtocol.put_string(buf, display_names[i])
		var payload: PackedByteArray = loadouts[i].encode() if loadouts[i] != null else PackedByteArray()
		NetProtocol.put_bytes(buf, payload)
	return buf


static func decode(bytes: PackedByteArray) -> MatchConfig:
	var cfg := MatchConfig.new()
	var r := NetProtocol.Reader.new(bytes)
	if bytes.size() < 5:
		return cfg
	cfg.map_seed = r.u32()
	cfg.mode = StringName(r.string())
	var count := r.u8()
	for i in count:
		cfg.peer_ids.append(r.u32())
		cfg.slots.append(r.u8())
		cfg.display_names.append(r.string())
		cfg.loadouts.append(LoadoutConfig.decode(r.bytes()))
	return cfg
