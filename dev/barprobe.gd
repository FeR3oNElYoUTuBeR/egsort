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
	while t < 9.5:
		run._step(STEP)
		t += STEP
	for b in run.barricades:
		var ui: Node3D = b["ui"]
		print("fence d=%.1f alive=%s ui_visible=%s ui_pos=%s scale=%s" % [float(b["d"]), str(b["alive"]), str(ui.visible), str(ui.global_position), str(ui.scale)])
		var fill: MeshInstance3D = ui.get_meta("fill", null)
		if fill != null:
			print("  fill visible=%s pos=%s scale=%s col=%s" % [str(fill.visible), str(fill.position), str(fill.scale), str((fill.material_override as StandardMaterial3D).albedo_color)])
	quit()
