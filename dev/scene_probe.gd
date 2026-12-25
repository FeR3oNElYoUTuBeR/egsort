extends SceneTree
func _init() -> void:
	var fight: Node = load("res://scenes/fight.tscn").instantiate() if ResourceLoader.exists("res://scenes/fight.tscn") else null
	if fight == null:
		var s: Script = load("res://scripts/fight.gd")
		fight = Node3D.new()
		fight.set_script(s)
	root.add_child(fight)
	for i in 6: await process_frame
	var stack: Array = [fight]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			var m := mi.mesh
			var mat := mi.get_active_material(0)
			print("MESH ", mi.get_path(), " verts=", (m.get_faces().size() if m is ArrayMesh else -1), " mat=", (mat.resource_name if mat != null else "none"), " scale=", mi.global_transform.basis.get_scale())
		for c in n.get_children():
			stack.append(c)
	print("SPARKS p=", fight.get("_p_spark") != null, " a=", fight.get("_a_spark") != null)
	quit()
