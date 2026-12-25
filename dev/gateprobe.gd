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
	var nextp := 0.0
	while t < 400.0:
		run._step(STEP)
		t += STEP
		if t >= nextp:
			nextp += 40.0
			var live := 0
			var far := 0.0
			var near := 999.0
			for g in run.gates:
				if not bool(g.get("gone", false)):
					live += 1
					far = maxf(far, float(g["d"]))
					near = minf(near, float(g["d"]))
			print("t=%.0f travel=%.0f rows=%d live=%d near=%.0f far=%.0f sold=%d" % [t, run.conv.travel, run.gates.size(), live, near, far, run.soldiers.size()])
	quit()
