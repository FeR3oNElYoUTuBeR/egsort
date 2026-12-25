extends SceneTree
func _init() -> void:
	var scn: PackedScene = load("res://assets/new/soldier_v22.glb")
	var n: Node3D = scn.instantiate()
	get_root().add_child(n)
	var names: Array = []
	var tris := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var t := 0
		if m.mesh != null:
			for si in range(m.mesh.get_surface_count()):
				t += int(m.mesh.surface_get_array_len(si) / 3)
		tris += t
		names.append("%s(%d tris, surfaces=%d, skel=%s)" % [String(m.name), t, m.mesh.get_surface_count() if m.mesh else 0, str(m.skeleton != NodePath())])
	var ap: AnimationPlayer = null
	for c in n.find_children("*", "AnimationPlayer", true, false):
		ap = c
	print("meshes: ", ", ".join(names))
	print("total tris: ", tris)
	print("animations: ", str(ap.get_animation_list()) if ap != null else "none")

	quit()
