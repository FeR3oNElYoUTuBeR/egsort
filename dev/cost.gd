extends SceneTree
const STEP := 1.0 / 60.0
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	var t := 0.0
	while t < 12.0:
		run._step(STEP)
		t += STEP
	await RenderingServer.frame_post_draw
	var acc := 0.0
	for k in range(40):
		var a := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		acc += float(Time.get_ticks_usec() - a) / 1000.0
	print("scene: squad=%d horde=%d  avg frame %.1f ms  draw calls=%d  primitives=%d" % [
		run.soldiers.size(), run.horde.size(), acc / 40.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
	var e: Node3D = run.horde[0]["node"]
	var tris := 0
	for mi in e.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.mesh != null:
			for si in range(m.mesh.get_surface_count()):
				tris += m.mesh.surface_get_array_len(si) / 3
	print("one enemy figure: %d tris, surfaces=%d, has_skeleton=%s" % [tris, 1, str(run._skeleton(e) != null)])
	quit()
