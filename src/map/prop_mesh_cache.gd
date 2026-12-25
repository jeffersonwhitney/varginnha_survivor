class_name PropMeshCache
extends RefCounted

## Extracts and normalizes the visual data of a nature prop scene (FBX from the
## Ultimate Nature Pack). The FBX importer wraps the geometry in a single
## MeshInstance3D whose transform carries the unit-conversion scale, so the basis
## is kept verbatim and only the height is normalized: callers scale by
## `target_height / data.height`.
##
## The mesh is NOT merged: MultiMesh supports multi-surface meshes natively, and
## merging with SurfaceTool would drop the per-surface materials (wood / leaves).

static var _cache: Dictionary = {}


static func get_prop_data(scene: PackedScene) -> Dictionary:
	if scene == null:
		return {}
	var key := scene.resource_path
	if _cache.has(key):
		return _cache[key]
	var data := _build(scene)
	_cache[key] = data
	return data


static func clear_cache() -> void:
	_cache.clear()


static func _build(scene: PackedScene) -> Dictionary:
	var root := scene.instantiate()
	var mi := _find_mesh_instance(root)
	if mi == null:
		root.free()
		return {}

	var rel := Transform3D.IDENTITY
	var node: Node = mi
	while node != null and node != root:
		if node is Node3D:
			rel = (node as Node3D).transform * rel
		node = node.get_parent()

	var local_aabb: AABB = mi.mesh.get_aabb()
	var root_aabb: AABB = rel * local_aabb
	var data := {
		"mesh": mi.mesh,
		"basis": rel.basis,
		"y_offset": -root_aabb.position.y,
		"height": maxf(root_aabb.size.y, 0.001),
		"radius": maxf(maxf(root_aabb.size.x, root_aabb.size.z) * 0.5, 0.001),
	}
	root.free()
	return data


static func _find_mesh_instance(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n
	for child in n.get_children():
		var found := _find_mesh_instance(child)
		if found != null:
			return found
	return null
