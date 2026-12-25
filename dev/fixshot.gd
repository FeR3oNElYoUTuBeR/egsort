extends SceneTree
func _init() -> void:
	_run()

# the six things he named on the peg frames: the season pill with no clock, the
# two top-bar pills agreeing, the home tasks figure, the hole in the gem grid,
# the submit button's border, and the missing coin minimum line
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.hold_id = ""
	App.hold_amount = 0.0
	App.gems = 60000
	App.coins = 12000.0
	App.task_done = {"ads": true}
	App.season_end = 0.0
	m._apply_direction()
	print("STATE season_left=%d" % App.season_left_secs())
	for pair in [["home", "fix_home"], ["gems", "fix_gems"], ["coins", "fix_coins"]]:
		m.show_screen(String(pair[0]))
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png("/downloads/%s.png" % String(pair[1]))
		print("SHOT ", pair[1])
	# the same home with a season really running, so the missing pill above is a
	# state and not a deleted control
	App.season_end = App.now_unix() + 4 * 86400 + 12 * 3600
	m.show_screen("home")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/fix_home_season.png")
	print("SHOT fix_home_season left=", App.season_left_text())
	quit()
