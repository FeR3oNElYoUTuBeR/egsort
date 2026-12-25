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
	var worst := 0
	var t := 0.0
	var samples := 0
	var leak_frames := 0
	while t < 40.0:
		run._step(STEP)
		t += STEP
		var bd := -1.0
		for b in run.barricades:
			if b["alive"]:
				bd = float(b["d"])
		if bd > 0.0:
			samples += 1
			var bad := 0
			for e in run.horde:
				if not bool(e.get("alive", false)):
					continue
				if float(e["lat"]) < 0.25 and float(e["d"]) < bd - 0.05:
					bad += 1
			worst = maxi(worst, bad)
			if bad > 0:
				leak_frames += 1
	print("fence samples=%d  worst_leak=%d  frames_with_leak=%d" % [samples, worst, leak_frames])
	quit()
