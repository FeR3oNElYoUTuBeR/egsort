extends SceneTree
const STEP := 1.0 / 60.0
func _init() -> void:
	_run()
func _span(run, b) -> String:
	var n: Node3D = b["node"]
	var xmin := 1e9
	var xmax := -1e9
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var p: Vector3 = (mi as Node3D).global_position
		xmin = minf(xmin, p.x)
		xmax = maxf(xmax, p.x)
	var ui: Node3D = b["ui"]
	var ux := 0.0
	var uw := 0.0
	var bg: MeshInstance3D = ui.get_meta("bg", null)
	if bg != null:
		var s: Vector3 = bg.global_transform.basis.get_scale()
		var q: QuadMesh = bg.mesh
		ux = ui.global_position.x
		uw = q.size.x * s.x
	var lo := ux - uw * 0.5
	var hi := ux + uw * 0.5
	return "fence d=%.2f  planks world x %.2f..%.2f   bar world x %.2f..%.2f   bar inside planks: %s" % [float(b["d"]), xmin, xmax, lo, hi, str(lo >= xmin - 0.05 and hi <= xmax + 0.05)]
func _run() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	var t := 0.0
	while t < 12.0:
		run._step(STEP)
		t += STEP
	for b in run.barricades:
		if not bool(b["alive"]):
			continue
		print(_span(run, b))
		for nd in [6.5, 14.0, 20.0]:
			b["d"] = nd
			run._place_barricade(b)
			print(_span(run, b))
	quit()
