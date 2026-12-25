class_name EnemyModelData
extends RefCounted

## Normalizes an enemy model scene (GLB / FBX / TSCN dropped in
## assets/characters/enemies/<archetype_id>.<ext>) for the horde MultiMesh:
## height comes from the archetype's placeholder mesh (so gameplay sizes stay
## untouched), Y offset keeps the feet on the ground, and the model keeps its
## albedo texture / vertex colours through horde_model.gdshader so the per
## instance hit flash still works. Models with several distinct materials fall
## back to their own materials (no flash).


static func build(scene: PackedScene, target_height: float, fallback_color: Color) -> Dictionary:
	if scene == null:
		return {}
	var data := PropMeshCache.get_prop_data(scene)
	if data.is_empty():
		return {}
	var mesh: Mesh = data["mesh"]
	if mesh == null:
		return {}
	var scale_f: float = clampf(target_height / float(data["height"]), 0.0001, 1000.0)
	var basis: Basis = (data["basis"] as Basis).scaled(Vector3.ONE * scale_f)
	var y_offset: float = float(data["y_offset"]) * scale_f
	var out := {"mesh": mesh, "basis": basis, "y_offset": y_offset, "material": null}

	var shared: Material = null
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m == null:
			continue
		if shared == null:
			shared = m
		elif m != shared:
			# Several materials: keep the model's own look, no flash override.
			return out
	if shared == null:
		return out

	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/horde_model.gdshader") as Shader
	var use_texture := false
	var use_vertex_color := false
	var tint := fallback_color
	if shared is StandardMaterial3D:
		var standard := shared as StandardMaterial3D
		if standard.albedo_texture != null:
			mat.set_shader_parameter("albedo_tex", standard.albedo_texture)
			use_texture = true
		if standard.vertex_color_use_as_albedo:
			use_vertex_color = true
	if use_texture or use_vertex_color:
		tint = standard_tint(shared)
	mat.set_shader_parameter("use_texture", use_texture)
	mat.set_shader_parameter("use_vertex_color", use_vertex_color)
	mat.set_shader_parameter("base_color", tint)
	out["material"] = mat
	return out


## Albedo colour of a StandardMaterial3D (white when it only carries a texture).
static func standard_tint(material: Material) -> Color:
	if material is StandardMaterial3D:
		var standard := material as StandardMaterial3D
		var c := standard.albedo_color
		if standard.albedo_texture != null and c == Color.WHITE:
			return Color.WHITE
		return c
	return Color.WHITE
