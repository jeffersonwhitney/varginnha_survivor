extends SceneTree

## Exports the rigged main ET (armature + skinned mesh) out of player.tscn into a
## GLB that Blender can read for the weight-transfer retargeting step. Also prints
## the measured in-game height so the new characters can be normalized to match.

func _init() -> void:
	var scene := load("res://src/entities/player/player.tscn") as PackedScene
	var inst := scene.instantiate()

	var skeleton: Skeleton3D = null
	for c in inst.find_children("*", "Skeleton3D", true, false):
		skeleton = c as Skeleton3D
		break
	if skeleton == null:
		push_error("no Skeleton3D found")
		quit(1)
		return

	var model_root := skeleton.get_parent() as Node3D
	var mi := _find_mesh(skeleton)

	var scale := model_root.transform.basis.get_scale().x
	var aabb := mi.get_aabb()
	print("MESH local aabb=", aabb, " (size=", aabb.size, ")")
	print("MODEL scale=", scale, "  in-game height=", aabb.size.y * scale, "  feet_y=", aabb.position.y * scale)
	print("BONES=", skeleton.get_bone_count())

	# Detach the model subtree (Skeleton3D + skinned mesh) and export it standalone.
	model_root.get_parent().remove_child(model_root)
	var root := Node3D.new()
	root.name = "ET_Rig"
	root.add_child(model_root)

	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err := gltf.append_from_scene(root, state)
	if err != OK:
		push_error("append_from_scene failed: " + str(err))
		quit(1)
		return
	var buf := gltf.generate_buffer(state)
	var out := "res://assets/characters/et/rig/et_main.glb"
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		push_error("cannot write " + out)
		quit(1)
		return
	f.store_buffer(buf)
	f.close()
	print("WROTE ", out, " bytes=", buf.size())
	quit()


func _find_mesh(skeleton: Skeleton3D) -> MeshInstance3D:
	for c in skeleton.get_children():
		if c is MeshInstance3D:
			return c as MeshInstance3D
	return null
