extends SceneTree
const STEP := 1.0 / 60.0
func _init() -> void:
	_run()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var target := 3.0
	var want := -1
	var out := "/downloads/still.png"
	for a in args:
		if a.begins_with("t="): target = float(a.substr(2))
		elif a.begins_with("n="): want = int(a.substr(2))
		elif a.begins_with("out="): out = a.substr(4)
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	var t := 0.0
	while t < target:
		run._step(STEP)
		t += STEP
	if args.has("gate=x10"):
		var guard2 := 0
		while guard2 < 6000:
			run._step(STEP)
			guard2 += 1
			var found := false
			for g in run.gates:
				var lane: Dictionary = g["lanes"][run.deck]
				if String(lane.get("label", "")) == "x10" and float(g["d"]) < 15.0 and float(g["d"]) > 8.0 and not bool(g.get("done", false)):
					found = true
			if found:
				break
	if want > 0:
		var guard := 0
		while run.soldiers.size() < want and guard < 4000:
			run._step(STEP)
			guard += 1
	run._layout_squad(0.0)
	if args.has("nohud") and run.hud != null:
		run.hud.visible = false
	run._place_camera()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	img.save_png(out)
	print("saved %s soldiers=%d" % [out, run.soldiers.size()])
	quit()
