extends SceneTree
func _init() -> void:
	_run()

# the vehicle's own height as the run draws it: measured off the meshes with the
# node's scale applied, not off the constants. The soldier stands 1.8 m.
func _run() -> void:
	var v: Node3D = load("res://run/vehicle.gd").new()
	get_root().add_child(v)
	await process_frame
	await process_frame
	var base_y: float = v.global_position.y
	var box := AABB()
	var first := true
	var n := 0
	var stack: Array = [v]
	while stack.size() > 0:
		var node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		if node is MeshInstance3D:
			var b: AABB = (node as MeshInstance3D).global_transform * (node as MeshInstance3D).mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
			n += 1
	print("VEH scale=", v.scale.x, " meshes=", n, " h=", box.size.y, " top=", box.end.y - base_y, " bottom=", box.position.y - base_y, " len=", box.size.z, " wid=", box.size.x)
	quit()
