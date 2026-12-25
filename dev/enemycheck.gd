extends SceneTree
func _init() -> void:
	var n: Node3D = load("res://assets/new/enemy_v2.glb").instantiate()
	get_root().add_child(n)
	var names: Array = []
	var tris := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		names.append(String(m.name))
		for si in range(m.mesh.get_surface_count()):
			tris += int(m.mesh.surface_get_array_index_len(si) / 3)
	var ap: AnimationPlayer = null
	for c in n.find_children("*", "AnimationPlayer", true, false):
		ap = c
	print("meshes: ", ", ".join(names), "  tris: ", tris)
	print("clips: ", str(ap.get_animation_list()) if ap != null else "none")
	print("material: ", String(n.find_children("*", "MeshInstance3D", true, false)[0].get_active_material(0).resource_name))
	quit()
