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
	while t < 8.0:
		run._step(STEP)
		t += STEP
		if int(t * 60.0) % 60 == 0:
			var bd := -1.0
			for b in run.barricades:
				if b["alive"]:
					bd = float(b["d"])
					break
			var in_front := 0
			var near := 999.0
			for e in run.horde:
				if not bool(e.get("alive", false)) or float(e.get("dying", 0.0)) > 0.0:
					continue
				if bd > 0.0 and float(e["d"]) < bd - 0.05:
					in_front += 1
					near = minf(near, float(e["d"]))
			print("t=%.0f fence_d=%.1f standing_in_front_of_fence=%d nearest=%.1f" % [t, bd, in_front, near])
	quit()
