extends Node

## Headless solo-flow smoke test (no network).
##   godot --headless --path . res://tests/solo_smoke.tscn
## The reporter is attached to the tree root so it survives the scene changes
## between the menu and the arena (same trick as tests/net_smoke.gd).


func _ready() -> void:
	var reporter := SoloReporter.new()
	reporter.name = "SoloReporter"
	get_tree().root.add_child.call_deferred(reporter)
	# The test scene replaced the real main scene: load the menu like a player.
	get_tree().change_scene_to_file.call_deferred(Game.MENU_SCENE)
