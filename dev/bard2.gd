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
	var nextp := 0.0
	while t < 20.0:
		run._step(STEP)
		t += STEP
		if t >= nextp and run.barricades.size() > 0:
			nextp += 2.0
			var b = run.barricades[0]
			var ui = b["ui"]
			var fill = ui.get_meta("fill", null)
			var col = "none"
			if fill != null and fill.material_override != null:
				col = str(fill.material_override.albedo_color)
			print("t=%.1f hp=%.0f/%.0f alive=%s fill_col=%s scale=%s" % [t, float(b["hp"]), float(b["max"]), str(b["alive"]), col, str(fill.scale) if fill != null else "?"])
	quit()
