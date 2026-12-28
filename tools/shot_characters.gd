extends Node3D

## Renders the four rigged characters side by side (using the real player.tscn
## + CharacterCatalog) and saves a screenshot to user://characters.png, then quits.
## Run windowed (NOT headless): godot --path . res://tools/shot_characters.tscn

const PLAYER_SCENE := "res://src/entities/player/player.tscn"
const CAM_POS := Vector3(0.0, 1.6, 13.5)
const CAM_TARGET := Vector3(0.0, 1.25, 0.0)
const CAM_FOV := 38.0

var _frames := 0
var _cam: Camera3D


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

	# Dark ground so the feet-at-y=0 placement is visible. Kept near-black and
	# non-specular on purpose: a bright floor used to pollute the silhouette test
	# below (its lit pixels plus the omni bounce merged the four characters).
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(24.0, 24.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.035, 0.04, 0.045)
	floor_mat.roughness = 1.0
	floor_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	floor.material_override = floor_mat
	add_child(floor)

	var cam := Camera3D.new()
	cam.fov = CAM_FOV
	add_child(cam)
	# 3.4 m apart and 13.5 m away: the idle pose still has the arms out, so at
	# the old 2.1 m / 8.5 m framing the four silhouettes touched each other and
	# the "four separate figures" check could not tell them apart.
	cam.look_at_from_position(CAM_POS, CAM_TARGET, Vector3.UP)
	cam.current = true
	_cam = cam

	for i in 4:
		var cfg := LoadoutConfig.new()
		cfg.skin_id = i
		cfg.display_name = "P%d" % i
		var p: Node3D = load(PLAYER_SCENE).instantiate() as Node3D
		p.call("configure", 1, i, cfg)
		p.position = Vector3((i - 1.5) * 3.4, 0.0, 0.0)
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

		# Data-driven sanity check, calibrated on the real render:
		#   background luminance 0.12, floor ~0.05 (near-black, no specular),
		#   character skin 0.66..0.91 -> luminance separates them cleanly.
		# Regression for slice-0.5: a smashed skinned mesh drew ONE giant slanted
		# sheet that filled the screen edge to edge with a broad top edge, so the
		# checks below (4 separate silhouettes, bbox aspect, coverage, plain top
		# band) all reject it.
		var w := img.get_width()
		var h := img.get_height()
		var step := 3
		var cols := int(ceil(float(w) / float(step)))
		var rows := int(ceil(float(h) / float(step)))
		var col_fg: Array[bool] = []
		col_fg.resize(cols)
		col_fg.fill(false)
		var colored := 0
		var samples := 0
		var minx := w
		var miny := h
		var maxx := -1
		var maxy := -1
		for ry in rows:
			for rx in cols:
				samples += 1
				if _is_character(img, rx * step, ry * step):
					colored += 1
					col_fg[rx] = true
					minx = mini(minx, rx * step)
					maxx = maxi(maxx, rx * step)
					miny = mini(miny, ry * step)
					maxy = maxi(maxy, ry * step)
		var bw := maxi(maxx - minx, 0)
		var bh := maxi(maxy - miny, 0)

		# Four separate silhouettes: a gap of more than 2 empty samples (> 6 px)
		# starts a new figure.
		var figures := 0
		var gap := 0
		for rx in cols:
			if col_fg[rx]:
				if gap > 2 or figures == 0:
					figures += 1
				gap = 0
			else:
				gap += 1

		# Heads are narrow: in the top 10% of the characters' bbox only a small part
		# of the width may be filled (the sheet filled nearly all of it).
		var top_cols := 0
		var band_cols := maxi(bw / step, 1)
		var band_end := mini(miny + maxi(bh / 10, step), h)
		for rx in cols:
			if not col_fg[rx]:
				continue
			for y in range(miny, band_end, step):
				if _is_character(img, rx * step, y):
					top_cols += 1
					break

		var frac := float(colored) / float(maxi(samples, 1))
		# Size regression in metres, not pixels: the four rigged GLBs must draw at
		# their real ~2.04 m height. Broken inverse-bind matrices used to stretch
		# them to ~3.5 m (BH was 249 px instead of ~132 px), which is what this
		# check is here to catch.
		var cam_dist: float = _cam.global_position.distance_to(CAM_TARGET)
		var px_per_m: float = float(h) / (2.0 * cam_dist * tan(deg_to_rad(CAM_FOV) * 0.5))
		var height_m: float = float(bh) / px_per_m
		var ok := figures == 4 \
			and bw > w * 0.4 and bw < w * 0.95 \
			and height_m > 1.5 and height_m < 2.6 \
			and miny > int(h * 0.12) \
			and frac < 0.25 \
			and top_cols * 100 <= band_cols * 35
		print("CHAR_PIXELS=%d (%.1f%%) BBOX=%dx%d height=%.2fm top_y=%d figures=%d top_cols=%d/%d (screen %dx%d) ok=%s" % [
			colored, frac * 100.0, bw, bh, height_m, miny, figures, top_cols, band_cols, w, h, str(ok)])
		get_tree().quit(0 if ok else 1)


func _is_character(img: Image, x: int, y: int) -> bool:
	var c := img.get_pixel(x, y)
	var lum := (c.r + c.g + c.b) / 3.0
	var dist := absf(c.r - 0.10) + absf(c.g - 0.12) + absf(c.b - 0.14)
	return lum > 0.45 or dist > 0.9
