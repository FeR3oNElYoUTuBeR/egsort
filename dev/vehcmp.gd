extends SceneTree
func _init() -> void:
	_run()

func _box(n: Node) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [n]
	while stack.size() > 0:
		var node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		if node is MeshInstance3D and (node as MeshInstance3D).visible:
			var b: AABB = (node as MeshInstance3D).global_transform * (node as MeshInstance3D).mesh.get_aabb()
			out = b if first else out.merge(b)
			first = false
	return out

# what the run actually draws: the vehicle's height against the soldiers standing
# nearest to it, both measured in world metres
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	App.lang = "ar"
	App.upgrades["vehicles"] = true
	var r: Node = load("res://run/run.tscn").instantiate()
	get_root().add_child(r)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	for i in range(190):
		await process_frame
	var vb := _box(r.vehicle)
	print("CMP vehicle h=", vb.size.y, " top=", vb.end.y, " bottom=", vb.position.y, " at ", r.vehicle.global_position)
	var best: Node = null
	var bd := 999.0
	for s in r.soldiers:
		var d: float = absf(s.global_position.z - r.vehicle.global_position.z)
		if d < bd:
			bd = d
			best = s
	if best != null:
		var sb := _box(best)
		print("CMP soldier h=", sb.size.y, " top=", sb.end.y, " dz=", bd, " at ", best.global_position)
	# the screen-space height of each, as the camera projects them
	var cam: Camera3D = r.cam
	for pair in [["veh", vb], ["sol", _box(best)]]:
		var b: AABB = pair[1]
		var lo: Vector2 = cam.unproject_position(Vector3(b.get_center().x, b.position.y, b.get_center().z))
		var hi: Vector2 = cam.unproject_position(Vector3(b.get_center().x, b.end.y, b.get_center().z))
		print("CMP screen ", pair[0], " px=", absf(lo.y - hi.y))
	quit()
