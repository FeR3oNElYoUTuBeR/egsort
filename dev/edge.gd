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
	var cam: Camera3D = null
	for c in run.find_children("*", "Camera3D", true, false):
		cam = c
		break
	var t := 0.0
	var nextp := 6.0
	while t < 120.0:
		run._step(STEP)
		t += STEP
		if t >= nextp:
			nextp += 6.0
			var nr := 0
			var nl := 0
			var xs: Array = []
			for e in run.horde:
				if not bool(e.get("alive", false)):
					continue
				var d := float(e["d"])
				if d < 6.0 or d > 45.0:
					continue
				var lat := float(e["lat"])
				if lat > 0.4: nr += 1
				elif lat < -0.4: nl += 1
				if cam != null:
					var n: Node3D = e["node"]
					var p := cam.unproject_position(n.global_position)
					xs.append(int(p.x))
			xs.sort()
			print("t=%.0f near-field right=%d left=%d  screenx=%s" % [t, nr, nl, str(xs)])
	quit()
