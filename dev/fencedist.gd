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
	print("squad n=%d  camera z=%.2f  look z=%.2f" % [run.soldiers.size(), run.cam.position.z, run.cam.global_transform.origin.z])
	var smin := 999.0
	var smax := -999.0
	for s in run.soldiers:
		var d: float = run.conv.unwpos(s.position).x if false else 0.0
	for b in run.barricades:
		if not bool(b["alive"]):
			continue
		print("fence d=%.2f world_z=%.2f t=%.1f" % [float(b["d"]), (b["node"] as Node3D).position.z, float(b["t"])])
		var near_f := 999.0
		var near_o := 999.0
		var n_f := 0
		var n_o := 0
		for e in run.horde:
			if not bool(e.get("alive", false)):
				continue
			var d := float(e["d"])
			if float(e["lat"]) > -0.38:
				n_f += 1
				near_f = minf(near_f, d)
			else:
				n_o += 1
				near_o = minf(near_o, d)
		print("  covered half: %d alive, nearest d=%.2f (%.2f m beyond the fence)" % [n_f, near_f, near_f - float(b["d"])])
		print("  open half:    %d alive, nearest d=%.2f (%.2f m past the fence)" % [n_o, near_o, float(b["d"]) - near_o])
	quit()
