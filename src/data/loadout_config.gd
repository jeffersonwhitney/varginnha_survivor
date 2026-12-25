class_name LoadoutConfig
extends Resource

## Per-player ET customization. Sent once when the player joins the lobby
## (encoded as bytes) and never again during the run.

@export var display_name: String = "ET"
@export var skin_id: int = 0
@export var accent_color: Color = Color(0.35, 0.95, 0.55)
@export var accessory_ids: PackedStringArray = PackedStringArray()
@export var starting_weapon_id: StringName = &"pulse_rifle"


func encode() -> PackedByteArray:
	var buf := PackedByteArray()
	NetProtocol.put_u8(buf, skin_id)
	NetProtocol.put_u8(buf, roundi(accent_color.r * 255.0))
	NetProtocol.put_u8(buf, roundi(accent_color.g * 255.0))
	NetProtocol.put_u8(buf, roundi(accent_color.b * 255.0))
	NetProtocol.put_u8(buf, accessory_ids.size())
	for id in accessory_ids:
		NetProtocol.put_u8(buf, _accessory_index(StringName(id)))
	NetProtocol.put_u8(buf, _weapon_index(starting_weapon_id))
	NetProtocol.put_string(buf, display_name)
	return buf


static func decode(bytes: PackedByteArray) -> LoadoutConfig:
	var cfg := LoadoutConfig.new()
	var r := NetProtocol.Reader.new(bytes)
	if bytes.size() < 7:
		return cfg
	cfg.skin_id = r.u8()
	var cr := r.u8()
	var cg := r.u8()
	var cb := r.u8()
	cfg.accent_color = Color(cr / 255.0, cg / 255.0, cb / 255.0)
	var count := r.u8()
	for i in count:
		var idx := r.u8()
		if idx > 0 and idx < Consts.ACCESSORY_IDS.size():
			cfg.accessory_ids.append(String(Consts.ACCESSORY_IDS[idx]))
	if r.remaining() > 0:
		var widx := r.u8()
		if widx < Consts.WEAPON_IDS.size():
			cfg.starting_weapon_id = Consts.WEAPON_IDS[widx]
	if r.remaining() > 0:
		cfg.display_name = r.string()
	return cfg


static func _accessory_index(id: StringName) -> int:
	var idx := Consts.ACCESSORY_IDS.find(id)
	return maxi(idx, 0)


static func _weapon_index(id: StringName) -> int:
	var idx := Consts.WEAPON_IDS.find(id)
	return maxi(idx, 0)
