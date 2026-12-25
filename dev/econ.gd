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
	var last := 0.0
	while run.state == "run" and t < 200.0:
		run._step(STEP)
		t += STEP
		for kind in ["rev", "dmg", "fire"]:
			if run.buy(String(kind)):
				print("BUY t=%.1f %s next_price=%d coins_left=%d" % [t, kind, run.price[kind], run.coins])
				break
		if t - last >= 2.0:
			last = t
			print("t=%.1f travel=%.1f sold=%d drops=%d kills=%d coins=%d prices=%s" % [t, run.conv.travel, run.soldiers.size(), run.drops, run.kills, run.coins, str(run.price)])
	print("ECON state=%s t=%.1f kills=%d coins_end=%d prices=%s soldiers=%d" % [run.state, t, run.kills, run.coins, str(run.price), run.soldiers.size()])
	quit()
