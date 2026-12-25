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
	while t < 70.0:
		run._step(STEP)
		t += STEP
		if t > 40.0 and int(t * 60.0) % 60 == 0:
			print("t=%.1f travel=%.1f state=%s boss=%s d=%s hp=%s" % [t, run.conv.travel, run.state, str(run.boss.is_empty()), str(run.boss.get("d", -1)), str(run.boss.get("hp", -1))])
	quit()
