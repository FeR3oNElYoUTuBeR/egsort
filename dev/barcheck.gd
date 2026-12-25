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
	while t < 9.5:
		run._step(STEP)
		t += STEP
	while run.soldiers.size() < 40 and t < 40.0:
		run._step(STEP)
		t += STEP
	print("sim t=%.1f soldiers=%d" % [t, run.soldiers.size()])
	for b in run.barricades:
		if not b["alive"]:
			continue
		var f: float = float(b["t"]) / float(b["max"])
		var ui: Node3D = b["ui"]
		var fill: MeshInstance3D = ui.get_meta("fill", null)
		print("fence d=%.1f t=%.1f f=%.2f ui_y=%.2f fill_scale=%.2f fill_x=%.2f" % [float(b["d"]), float(b["t"]), f, ui.position.y, fill.scale.x, fill.position.x])
		var bd := float(b["d"])
		var front := 0
		var near := 999.0
		for e in run.horde:
			if not bool(e.get("alive", false)):
				continue
			if float(e["lat"]) < 0.25 and float(e["d"]) < bd - 0.05:
				front += 1
				near = minf(near, float(e["d"]))
		print("enemies on the squad side of the fence, fenced half: %d  nearest d=%.2f (fence at %.2f)" % [front, near, bd])
		var open_side := 0
		for e in run.horde:
			if bool(e.get("alive", false)) and float(e["lat"]) >= 0.25 and float(e["d"]) < bd:
				open_side += 1
		print("enemies past the fence on the open half: %d" % open_side)
	quit()
