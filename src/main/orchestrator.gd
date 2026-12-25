extends Node

## Main scene: shows the lobby menu and keeps the global state clean when a
## match ends or the connection drops. The arena itself is loaded by
## Game.begin_match() via change_scene_to_file().

var _menu: MainMenu = null


func _ready() -> void:
	Game.end_match()
	_menu = MainMenu.new()
	_menu.name = "MainMenu"
	add_child(_menu)
