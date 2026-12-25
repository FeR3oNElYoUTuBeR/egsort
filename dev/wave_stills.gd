extends SceneTree
const STEP := 1.0 / 60.0
var run: Node3D
var t := 0.0
func _init() -> void:
	_run()
func _want_lat() -> float:
	var near: Dictionary = {}
	var nd := 1.0e9
	for g in run.gates:
		if g["done"]:
			continue
		var d: float = g["d"]
		if d < 1.0:
			continue
		if d < nd:
			nd = d
			near = g
	if near.is_empty():
		return run.lat
	var best: float = run.lat
	var bs: float = -1e9
	for i in range(2):
		var lane: Dictionary = near["lanes"][i]
		var sc := 0.0
		if lane["kind"] == "mul":
			sc = 400.0 * float(lane["val"])
		elif lane["kind"] == "add":
			sc = 40.0 + float(lane["val"]) * 3.0
		else:
			sc = -float(lane["val"]) * 4.0
		if sc > bs:
			bs = sc
			best = -2.5 if i == 0 else 2.5
	return best
func _drive() -> void:
	var want := _want_lat()
	if absf(want - run.lat) < 0.4:
		return
	var ev := InputEventScreenDrag.new()
	ev.relative = Vector2(signf(want - run.lat) * 60.0, 0.0)
	Input.parse_input_event(ev)
func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/wave_%s.png" % name)
	print("SHOT %s t=%.1f stage=%d phase=%s squad=%d" % [name, t, run.wave_i + 1, run.phase, run.soldiers.size()])
func _advance(to: float) -> void:
	while t < to:
		for i in range(12):
			if run.state == "run" or run.state == "win" or run.state == "lose":
				run._step(STEP)
				t += STEP
		run._place_camera()
		_drive()
		await process_frame
func _run() -> void:
	App.lang = "ar"
	Ads._loaded = true
	Ads.enabled = false
	get_root().size = Vector2i(720, 1280)
	var scn: PackedScene = load("res://run/run.tscn")
	run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	await _advance(3.2)
	await _shot("a_arrive")
	await _advance(6.4)
	await _shot("b_step")
	await _advance(16.0)
	await _shot("c_giant")
	await _advance(19.2)
	await _shot("d_aftergate")
	quit()
