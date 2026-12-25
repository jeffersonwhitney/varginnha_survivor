class_name PlayerRoster
extends RefCounted

## Lobby roster replicated by the host. Entries are kept sorted by slot so
## every peer iterates players in the same order (spawn order, HUD order,
## horde target indices).

class Entry:
	var peer_id: int = 1
	var slot: int = 0
	var display_name: String = "ET"
	var loadout: LoadoutConfig = null
	var ready: bool = false

var entries: Array[Entry] = []


func size() -> int:
	return entries.size()


func is_full() -> bool:
	return entries.size() >= Consts.MAX_PLAYERS


func has(peer_id: int) -> bool:
	return index_of(peer_id) >= 0


func index_of(peer_id: int) -> int:
	for i in entries.size():
		if entries[i].peer_id == peer_id:
			return i
	return -1


func get_entry(peer_id: int) -> Entry:
	var i := index_of(peer_id)
	if i < 0:
		return null
	return entries[i]


func add(peer_id: int, display_name: String, loadout: LoadoutConfig) -> Entry:
	if has(peer_id):
		return get_entry(peer_id)
	var e := Entry.new()
	e.peer_id = peer_id
	e.slot = next_free_slot()
	e.display_name = display_name
	e.loadout = loadout if loadout != null else LoadoutConfig.new()
	entries.append(e)
	entries.sort_custom(_sort_by_slot)
	return e


func remove(peer_id: int) -> void:
	var i := index_of(peer_id)
	if i >= 0:
		entries.remove_at(i)


func next_free_slot() -> int:
	for slot in Consts.MAX_PLAYERS:
		var used := false
		for e in entries:
			if e.slot == slot:
				used = true
				break
		if not used:
			return slot
	return Consts.MAX_PLAYERS - 1


func all_ready() -> bool:
	if entries.is_empty():
		return false
	for e in entries:
		if not e.ready:
			return false
	return true


func _sort_by_slot(a: Entry, b: Entry) -> bool:
	return a.slot < b.slot


func encode() -> PackedByteArray:
	var buf := PackedByteArray()
	NetProtocol.put_u8(buf, entries.size())
	for e in entries:
		NetProtocol.put_u32(buf, e.peer_id)
		NetProtocol.put_u8(buf, e.slot)
		NetProtocol.put_u8(buf, 1 if e.ready else 0)
		NetProtocol.put_string(buf, e.display_name)
		var payload := e.loadout.encode() if e.loadout != null else PackedByteArray()
		NetProtocol.put_bytes(buf, payload)
	return buf


static func from_bytes(bytes: PackedByteArray) -> PlayerRoster:
	var roster := PlayerRoster.new()
	var r := NetProtocol.Reader.new(bytes)
	if bytes.size() < 1:
		return roster
	var count := r.u8()
	for i in count:
		var e := Entry.new()
		e.peer_id = r.u32()
		e.slot = r.u8()
		e.ready = r.u8() == 1
		e.display_name = r.string()
		e.loadout = LoadoutConfig.decode(r.bytes())
		roster.entries.append(e)
	roster.entries.sort_custom(roster._sort_by_slot)
	return roster
