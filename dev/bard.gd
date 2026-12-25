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
	var born := -1.0
	var died := -1.0
	var nextp := 0.0
	while t < 30.0:
		run._step(STEP)
		t += STEP
		if run.barricades.size() > 0:
			var b = run.barricades[0]
			if born < 0.0:
				born = t
			if t >= nextp:
				nextp += 0.5
				print("t=%.2f hp=%.0f alive=%s" % [t, float(b["hp"]), str(b["alive"])])
			if not bool(b["alive"]) and died < 0.0:
				died = t
				print("BARRICADE broke at t=%.2f survived=%.2f s" % [t, t - born])
				break
	print("BARD end t=%.2f born=%.2f died=%.2f" % [t, born, died])
	quit()
