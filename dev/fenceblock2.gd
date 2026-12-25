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
	var crossings := 0
	var inside_spawn := 0
	var prev := {}
	while t < 45.0:
		run._step(STEP)
		t += STEP
		var bd := -1.0
		for b in run.barricades:
			if b["alive"]:
				bd = float(b["d"])
		if bd <= 0.0:
			prev.clear()
			continue
		for e in run.horde:
			if not bool(e.get("alive", false)) or float(e.get("dying", 0.0)) > 0.0:
				continue
			if float(e["lat"]) >= 0.25:
				continue
			var id: int = e["node"].get_instance_id()
			var now_beyond: bool = float(e["d"]) < bd
			if prev.has(id) and bool(prev[id]) == false and now_beyond:
				crossings += 1
				print("crossing t=%.2f d=%.2f bd=%.2f lat=%.2f" % [t, float(e["d"]), bd, float(e["lat"])])
			if not prev.has(id) and now_beyond:
				inside_spawn += 1
				print("born beyond t=%.2f d=%.2f bd=%.2f lat=%.2f" % [t, float(e["d"]), bd, float(e["lat"])])
			prev[id] = now_beyond
	print("crossings=%d born_beyond=%d" % [crossings, inside_spawn])
	quit()
