class_name AccessoryCatalog
extends RefCounted

## Character items offered in the menu customization tab. `id` must exist in
## Consts.ACCESSORY_IDS (that index is what travels over the network). Meshes are
## built from primitives in Player._build_accessory_node(): hats, glasses, capes
## and armour plates are placeholders until real models are dropped in assets/.

const ITEMS := [
	{"id": &"antenna", "title": "Antena", "icon": &"item_antenna", "bone": &"mixamorig_Head"},
	{"id": &"backpack", "title": "Mochila", "icon": &"item_backpack", "bone": &"mixamorig_Spine2"},
	{"id": &"visor", "title": "Visor", "icon": &"item_visor", "bone": &"mixamorig_Head"},
	{"id": &"hat", "title": "Chapéu", "icon": &"item_hat", "bone": &"mixamorig_Head"},
	{"id": &"glasses", "title": "Óculos", "icon": &"item_glasses", "bone": &"mixamorig_Head"},
	{"id": &"cape", "title": "Capa", "icon": &"item_cape", "bone": &"mixamorig_Spine2"},
	{"id": &"armor", "title": "Armadura", "icon": &"item_armor", "bone": &"mixamorig_Spine2"},
]


static func bone_for(id: StringName) -> StringName:
	for item in ITEMS:
		if item["id"] == id:
			return item["bone"]
	return &""


static func icon_for(id: StringName) -> StringName:
	for item in ITEMS:
		if item["id"] == id:
			return item["icon"]
	return &""


static func title_for(id: StringName) -> String:
	for item in ITEMS:
		if item["id"] == id:
			return item["title"]
	return String(id)
