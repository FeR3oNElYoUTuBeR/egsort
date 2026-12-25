extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var want := 200
	for a in args:
		if a.begins_with("n="): want = int(a.substr(2))
	var root := Node3D.new()
	get_root().add_child(root)
	var scn: PackedScene = load("res://assets/new/Character_Soldier.gltf")
	var tris := 0
	var t0 := Time.get_ticks_usec()
	for i in range(want):
		var n: Node3D = scn.instantiate()
		root.add_child(n)
		n.position = Vector3(randf_range(-4.5, 4.5), 0, -randf_range(1.0, 60.0))
		if i == 0:
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var m: MeshInstance3D = mi
				if m.mesh != null:
					for si in range(m.mesh.get_surface_count()):
						tris += m.mesh.surface_get_array_len(si) / 3
	print("spawned %d in %.0f ms, tris per figure ~%d" % [want, (Time.get_ticks_usec() - t0) / 1000.0, tris])
	await process_frame
	await RenderingServer.frame_post_draw
	var acc := 0.0
	for k in range(40):
		var a := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		acc += float(Time.get_ticks_usec() - a) / 1000.0
	print("avg frame %.1f ms at %d figures" % [acc / 40.0, want])
	quit()
