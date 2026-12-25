extends SceneTree
func _init() -> void:
	var n: Node3D = load("res://assets/new/soldier_v22.glb").instantiate()
	get_root().add_child(n)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		for si in range(m.mesh.get_surface_count()):
			print("%s surface %d: %d indices = %d tris, mat=%s" % [String(m.name), si, m.mesh.surface_get_array_index_len(si), int(m.mesh.surface_get_array_index_len(si)/3), str(m.get_active_material(si).resource_name if m.get_active_material(si) else "none")])
	quit()
