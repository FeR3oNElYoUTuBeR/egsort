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
	while t < 22.0:
		run._step(STEP)
		t += STEP
		if int(t * 60.0) % 120 == 0:
			var bt := -1.0
			for b in run.barricades:
				if b["alive"]:
					bt = float(b["t"])
			print("t=%.0f fence_t=%.1f mult=%.0f badge=%s kills=%d" % [t, bt, run._mult(), str(run.mult_badge.visible), run.kills])
	quit()
