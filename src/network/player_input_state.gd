class_name PlayerInputState
extends RefCounted

## Compact client -> host input packet (5 bytes on the wire).
## `move_dir` is already in world XZ space (x = world X, y = world Z), computed
## client-side from the local isometric camera so the host does not need to know
## the client's camera basis.

var move_dir: Vector2 = Vector2.ZERO
var dash: bool = false
var interact: bool = false
var sequence: int = 0


func encode() -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(5)
	buf.encode_s8(0, clampi(roundi(move_dir.x * 127.0), -127, 127))
	buf.encode_s8(1, clampi(roundi(move_dir.y * 127.0), -127, 127))
	buf.encode_u8(2, (1 if dash else 0) | (2 if interact else 0))
	buf.encode_u16(3, sequence & 0xFFFF)
	return buf


static func decode(bytes: PackedByteArray) -> PlayerInputState:
	var s := PlayerInputState.new()
	if bytes.size() < 5:
		return s
	s.move_dir = Vector2(bytes.decode_s8(0), bytes.decode_s8(1)) / 127.0
	var flags := bytes.decode_u8(2)
	s.dash = (flags & 1) != 0
	s.interact = (flags & 2) != 0
	s.sequence = bytes.decode_u16(3)
	return s
