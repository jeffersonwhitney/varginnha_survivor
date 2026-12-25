extends SceneTree

## Headless inspection tool (run: godot --headless --script res://tools/inspect_models.gd -- <paths...>)
## Prints the node/skeleton/mesh structure of GLB files and, for the player
## scene, the bone rest orientations and the animation clip tracks.

func _init() -> void:
	for path in OS.get_cmdline_user_args():
		var p: String = path
		if p.ends_with(".glb") or p.ends_with(".gltf"):
			_inspect_glb(p)
		elif p.ends_with(".tscn"):
			_inspect_scene(p)
		elif p.ends_with(".res"):
			_inspect_anim(p)
	quit()


func _inspect_glb(path: String) -> void:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err := gltf.append_from_file(path, state)
	if err != OK:
		print("FAIL glb err=", err, " ", path)
		return
	var scene := gltf.generate_scene(state)
	print("=== GLB ", path, " root=", state.get_scene_name() if state.get_scene_name() else "(?)")
	_dump(scene, 1)


func _dump(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var info := n.get_class() + " '" + n.name + "'"
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		var names: Array[String] = []
		for i in sk.get_bone_count():
			names.append(sk.get_bone_name(i))
		info += "  BONES(%d): " % sk.get_bone_count() + ", ".join(names)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var m := mi.mesh
		if m is ArrayMesh:
			var am := m as ArrayMesh
			var total := 0
			for s in am.get_surface_count():
				total += am.surface_get_array_len(s)
			info += "  ArrayMesh surfaces=%d verts=%d" % [am.get_surface_count(), total]
			for s in am.get_surface_count():
				var mat := am.surface_get_material(s)
				if mat != null:
					info += "\n" + pad + "      surface[%d] mat=%s" % [s, _mat_info(mat)]
		elif m is PrimitiveMesh:
			info += "  PrimitiveMesh " + m.get_class()
		elif m != null:
			info += "  mesh=" + m.get_class()
		var mats := 0
		for s in mi.get_surface_override_material_count():
			if mi.get_surface_override_material(s) != null:
				mats += 1
		info += " overrides=%d" % mats
	if n is Node3D:
		var n3 := n as Node3D
		info += "  t=%s" % str(n3.transform)
	print(pad + info)
	for c in n.get_children():
		_dump(c, depth + 1)


func _inspect_scene(path: String) -> void:
	var scene := load(path) as PackedScene
	var inst := scene.instantiate()
	print("=== SCENE ", path)
	_dump(inst, 1)
	# Bone global rest orientations (to fix accessory placement).
	for sk in inst.find_children("*", "Skeleton3D", true, false):
		var s := sk as Skeleton3D
		print("  --- rest orientations for ", s.name)
		for i in s.get_bone_count():
			var n := s.get_bone_name(i)
			if n.begins_with("mixamorig_"):
				var g := s.get_bone_global_rest(i)
				var fwd := -g.basis.z  # basis.z is "back" in Godot convention
				print("    %-22s pos=%s  fwd(-Z)=%s" % [n, _v3(g.origin), _v3(fwd.normalized())])
	inst.free()


func _inspect_anim(path: String) -> void:
	var anim := load(path) as Animation
	if anim == null:
		print("FAIL anim ", path)
		return
	print("=== ANIM ", path, "  length=", anim.length, " loop=", anim.loop_mode, " tracks=", anim.get_track_count())
	for i in anim.get_track_count():
		var tp := anim.track_get_path(i)
		var kc := anim.track_get_key_count(i)
		print("    [%d] %s  keys=%d  type=%s" % [i, tp, kc, _track_type(anim.track_get_type(i))])


func _track_type(t: int) -> String:
	match t:
		Animation.TYPE_POSITION_3D:
			return "pos3d"
		Animation.TYPE_ROTATION_3D:
			return "rot3d"
		Animation.TYPE_SCALE_3D:
			return "scale3d"
		Animation.TYPE_VALUE:
			return "value"
		Animation.TYPE_METHOD:
			return "method"
		_:
			return "?" + str(t)


func _v3(v: Vector3) -> String:
	return "(" + "%.3f" % v.x + ", " + "%.3f" % v.y + ", " + "%.3f" % v.z + ")"


func _mat_info(mat: Material) -> String:
	var out := mat.get_class()
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		var tex := sm.albedo_texture
		if tex != null:
			var img := tex.get_image()
			if img != null:
				out += " albedo=" + str(img.get_width()) + "x" + str(img.get_height())
			else:
				out += " albedo=" + str(tex)
	return out
