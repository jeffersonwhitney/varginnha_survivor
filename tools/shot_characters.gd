extends Node3D

## Renders the four rigged characters side by side (using the real player.tscn
## + CharacterCatalog) and saves a screenshot to user://characters.png, then quits.
## Run windowed (NOT headless): godot --path . res://tools/shot_characters.tscn

const PLAYER_SCENE := "res://src/entities/player/player.tscn"

var _frames := 0


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.12, 0.14)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.55, 0.6)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45.0, -28.0, 0.0)
	key.light_color = Color(1.0, 0.97, 0.92)
	key.light_energy = 1.6
	key.shadow_enabled = false
	add_child(key)

	var rim := OmniLight3D.new()
	rim.position = Vector3(0.0, 1.8, -2.5)
	rim.light_color = Color(0.55, 1.0, 0.75)
	rim.light_energy = 1.6
	rim.omni_range = 8.0
	rim.shadow_enabled = false
	add_child(rim)

	# Dark ground so the feet-at-y=0 placement is visible.
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(24.0, 24.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.09, 0.11, 0.12)
	floor_mat.roughness = 0.9
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	floor.material_override = floor_mat
	add_child(floor)

	var cam := Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.5, 8.5), Vector3(0.0, 1.0, 0.0), Vector3.UP)
	cam.current = true

	for i in 4:
		var cfg := LoadoutConfig.new()
		cfg.skin_id = i
		cfg.display_name = "P%d" % i
		var p: Node3D = load(PLAYER_SCENE).instantiate() as Node3D
		p.call("configure", 1, i, cfg)
		p.position = Vector3((i - 1.5) * 2.1, 0.0, 0.0)
		add_child(p)
		# Preview-style: no movement/gravity/combat.
		p.set_physics_process(false)


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == 20:
		var img := get_viewport().get_texture().get_image()
		var path := ProjectSettings.globalize_path("user://characters.png")
		img.save_png(path)
		print("SCREENSHOT_SAVED=", path)

		# Data-driven sanity check: the four characters must actually render as a
		# large, screen-filling blob of non-background pixels (not 2 cm dots, not
		# 7 km off-screen). Background and floor are both dark, so any pixel that
		# differs strongly from the clear colour is character/skin/glow.
		var bg := Color(0.10, 0.12, 0.14)
		var w := img.get_width()
		var h := img.get_height()
		var colored := 0
		var minx := w
		var miny := h
		var maxx := 0
		var maxy := 0
		for y in range(0, h, 3):
			for x in range(0, w, 3):
				var c := img.get_pixel(x, y)
				if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.18:
					colored += 1
					minx = mini(minx, x)
					maxx = maxi(maxx, x)
					miny = mini(miny, y)
					maxy = maxi(maxy, y)
		var bw := maxx - minx
		var bh := maxy - miny
		var ok := colored > 400 and bw > w * 0.2 and bh > h * 0.2
		print("CHAR_PIXELS=%d BBOX=%dx%d (screen %dx%d) ok=%s" % [colored, bw, bh, w, h, str(ok)])
		get_tree().quit(0 if ok else 1)
