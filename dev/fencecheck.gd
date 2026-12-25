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
	var frames := 0
	var violations := 0
	var frames_with_fence := 0
	var open_passed := 0
	var worst := 999.0
	var prev := {}
	var born_beyond := 0
	while t < 60.0:
		run._step(STEP)
		t += STEP
		frames += 1
		var bd := -1.0
		for b in run.barricades:
			if bool(b["alive"]) and float(b["d"]) > 1.0:
				bd = float(b["d"])
		if bd <= 0.0:
			prev.clear()
			continue
		frames_with_fence += 1
		for e in run.horde:
			if not bool(e.get("alive", false)) or float(e.get("dying", 0.0)) > 0.0:
				continue
			var lat := float(e["lat"])
			var d := float(e["d"])
			var id: int = e["node"].get_instance_id()
			var past: bool = d < bd
			if lat > -0.38:
				if past:
					violations += 1
					worst = minf(worst, bd - d)
					if not prev.has(id):
						born_beyond += 1
				prev[id] = past
			else:
				if past:
					open_passed += 1
	print("frames=%d with_fence=%d  violations=%d  born_beyond=%d  worst_depth=%.2f m  open-half enemy-frames past the line=%d" % [frames, frames_with_fence, violations, born_beyond, worst, open_passed])
	quit()
