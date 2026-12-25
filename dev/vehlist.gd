extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	var v: Node3D = load("res://run/vehicle.gd").new()
	get_root().add_child(v)
	await process_frame
	await process_frame
	var rows: Array = []
	var stack: Array = [v]
	while stack.size() > 0:
		var node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		if node is MeshInstance3D:
			var b: AABB = (node as MeshInstance3D).global_transform * (node as MeshInstance3D).mesh.get_aabb()
			rows.append([b.position.y, b.end.y, String(v.get_path_to(node))])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	for r in rows.slice(0, 8):
		print("LOW ", r[0], " top=", r[1], " ", r[2])
	quit()
