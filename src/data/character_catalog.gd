class_name CharacterCatalog
extends RefCounted

## Maps `LoadoutConfig.skin_id` (0..3) to a real 3D character. Each entry is a
## rigged GLB that shares the main ET's Mixamo skeleton, so the shared idle/run/
## jump clips in player.tscn animate all of them without retargeting. The `rim`
## colour doubles as the character accent (and, later, its ability colour).

const CHARACTERS := [
	{"id": &"classic", "title": "Classic", "model": "res://assets/characters/et/characters/et_classic.glb", "rim": Color(0.25, 0.95, 0.55)},
	{"id": &"ash", "title": "Ash", "model": "res://assets/characters/et/characters/et_ash.glb", "rim": Color(0.55, 0.70, 1.00)},
	{"id": &"toxic", "title": "Toxic", "model": "res://assets/characters/et/characters/et_toxic.glb", "rim": Color(0.70, 1.00, 0.25)},
	{"id": &"ember", "title": "Ember", "model": "res://assets/characters/et/characters/et_ember.glb", "rim": Color(1.00, 0.55, 0.20)},
]


static func by_index(i: int) -> Dictionary:
	if i < 0 or i >= CHARACTERS.size():
		return CHARACTERS[0]
	return CHARACTERS[i]


static func model_path(i: int) -> String:
	return by_index(i)["model"]


static func title(i: int) -> String:
	return by_index(i)["title"]


static func rim(i: int) -> Color:
	return by_index(i)["rim"]
