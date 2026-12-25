extends Node

## Two-process headless smoke test for the Slice 0 network flow.
##   host:   godot --headless --path . res://tests/net_smoke.tscn -- --role=host
##   client: godot --headless --path . res://tests/net_smoke.tscn -- --role=client
##
## The reporter node is attached to the tree root so it survives the scene
## change into the arena.

const REPORT_TIME := 12.0


func _ready() -> void:
	var role := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.substr(7)
	if role != "host" and role != "client":
		print("[smoke] missing --role=host|client")
		get_tree().quit(1)
		return

	var reporter := SmokeReporter.new()
	reporter.name = "SmokeReporter"
	reporter.role = role
	reporter.report_time = REPORT_TIME
	get_tree().root.add_child.call_deferred(reporter)
