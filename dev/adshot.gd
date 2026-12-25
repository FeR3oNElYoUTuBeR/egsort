extends SceneTree
const STEP := 1.0 / 60.0
func _init() -> void:
	_run()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := "home"
	var out := "/downloads/ad_home.png"
	for a in args:
		if a.begins_with("mode="): mode = a.substr(5)
		elif a.begins_with("out="): out = a.substr(4)
	Ads.load_config()
	print("ads enabled=%s url=%s placement=%s blocked=%s" % [str(Ads.enabled), Ads.url, mode, Ads.blocked_reason(mode)])
	if mode == "home":
		var scn: PackedScene = load("res://main.tscn")
		var m: Node = scn.instantiate()
		get_root().add_child(m)
		await process_frame
		m.show_screen("home")
	else:
		var rscn: PackedScene = load("res://run/run.tscn")
		var run: Node = rscn.instantiate()
		get_root().add_child(run)
		await process_frame
		run.set_process(false)
		var t := 0.0
		while t < 12.0:
			run._step(STEP)
			t += STEP
		run._layout_squad(0.0)
		run._place_camera()
		if mode == "lose":
			run._end(false)
		else:
			Ads.maybe_show("back")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	quit()
