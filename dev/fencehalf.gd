extends SceneTree
const STEP := 1.0 / 60.0
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	var t := 0.0
	while t < 12.0:
		run._step(STEP)
		t += STEP
	run._layout_squad(0.0)
	run._place_camera()
	await process_frame
	var cam: Camera3D = run.cam
	for b in run.barricades:
		if not bool(b["alive"]):
			continue
		var n: Node3D = b["node"]
		var xmin := 1e9
		var xmax := -1e9
		var smin := 1e9
		var smax := -1e9
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var p: Vector3 = (mi as Node3D).global_position
			xmin = minf(xmin, p.x)
			xmax = maxf(xmax, p.x)
			var s: Vector2 = cam.unproject_position(p)
			smin = minf(smin, s.x)
			smax = maxf(smax, s.x)
		print("fence d=%.2f  planks world x %.2f .. %.2f  screen x %.0f .. %.0f (of 720)" % [float(b["d"]), xmin, xmax, smin, smax])
		var in_front := 0
		var left_front := 0
		var right_front := 0
		var nearest := 999.0
		for e in run.horde:
			if not bool(e.get("alive", false)):
				continue
			var d := float(e["d"])
			var lat := float(e["lat"])
			if d < float(b["d"]):
				in_front += 1
				if lat < 0.25: left_front += 1
				else: right_front += 1
				nearest = minf(nearest, d)
		print("  enemies in front of the fence line: %d  (left half %d, right half %d)  nearest d=%.2f" % [in_front, left_front, right_front, nearest])
		var xl := 1e9
		var xr := -1e9
		for e in run.horde:
			if not bool(e.get("alive", false)):
				continue
			if float(e["d"]) < float(b["d"]) + 1.0:
				var s2: Vector2 = cam.unproject_position((e["node"] as Node3D).global_position)
				xl = minf(xl, s2.x)
				xr = maxf(xr, s2.x)
		print("  enemies within 1 m of the line: screen x %.0f .. %.0f" % [xl, xr])
	quit()
