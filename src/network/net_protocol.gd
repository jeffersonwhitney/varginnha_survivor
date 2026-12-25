class_name NetProtocol
extends RefCounted

## Binary packing helpers shared by every snapshot/event packet.
## Everything is little-endian and packed by hand with a cursor-based Reader so
## packets stay small (no per-packet Dictionary/Variant overhead).


static func put_u8(buf: PackedByteArray, value: int) -> void:
	buf.append(clampi(value, 0, 255))


static func put_u16(buf: PackedByteArray, value: int) -> void:
	var v := clampi(value, 0, 65535)
	buf.append(v & 0xFF)
	buf.append((v >> 8) & 0xFF)


static func put_u32(buf: PackedByteArray, value: int) -> void:
	buf.append(value & 0xFF)
	buf.append((value >> 8) & 0xFF)
	buf.append((value >> 16) & 0xFF)
	buf.append((value >> 24) & 0xFF)


static func put_string(buf: PackedByteArray, value: String) -> void:
	var raw := value.to_utf8_buffer()
	var n: int = mini(raw.size(), 255)
	put_u8(buf, n)
	for i in n:
		buf.append(raw[i])


static func put_bytes(buf: PackedByteArray, value: PackedByteArray) -> void:
	put_u16(buf, value.size())
	buf.append_array(value)


## World coordinate -> 16-bit quantized value over [-half_extent, +half_extent].
## With the 128 m arena the resolution is 1.3 cm.
static func world_to_q(value: float, half_extent: float) -> int:
	var t := (value + half_extent) / (half_extent * 2.0)
	return clampi(int(round(t * 65535.0)), 0, 65535)


static func q_to_world(q: int, half_extent: float) -> float:
	return (float(q) / 65535.0) * (half_extent * 2.0) - half_extent


static func yaw_to_q8(radians: float) -> int:
	return int(fposmod(radians, TAU) / TAU * 256.0) & 0xFF


static func q8_to_yaw(q: int) -> float:
	return float(q) / 256.0 * TAU


class Reader:
	var _buf: PackedByteArray
	var _offset: int = 0

	func _init(buf: PackedByteArray) -> void:
		_buf = buf

	func remaining() -> int:
		return _buf.size() - _offset

	func u8() -> int:
		var v := _buf.decode_u8(_offset)
		_offset += 1
		return v

	func u16() -> int:
		var v := _buf.decode_u16(_offset)
		_offset += 2
		return v

	func u32() -> int:
		var v := _buf.decode_u32(_offset)
		_offset += 4
		return v

	func string() -> String:
		var n := u8()
		var out := _buf.slice(_offset, _offset + n).get_string_from_utf8()
		_offset += n
		return out

	func bytes() -> PackedByteArray:
		var n := u16()
		var out := _buf.slice(_offset, _offset + n)
		_offset += n
		return out
