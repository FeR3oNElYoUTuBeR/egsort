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
	var nextp := 4.0
	while t < 30.0:
		run._step(STEP)
		t += STEP
		if t >= nextp:
			nextp += 4.0
			var st := {"L":0,"R":0}
			var dy := {"L":0,"R":0}
			var dmin := {"L":999.0,"R":999.0}
			for e in run.horde:
				var d := float(e["d"])
				if d < 4.0 or d > 30.0:
					continue
				var k := "R" if float(e["lat"]) >= 0.25 else "L"
				if not bool(e.get("alive", false)):
					continue
				if float(e.get("dying", 0.0)) > 0.0:
					dy[k] += 1
				else:
					st[k] += 1
					dmin[k] = minf(dmin[k], d)
			print("t=%.0f standing L=%d R=%d | dying L=%d R=%d | nearest L=%.1f R=%.1f | kills=%d" % [t, st["L"], st["R"], dy["L"], dy["R"], dmin["L"], dmin["R"], run.kills])
	quit()
