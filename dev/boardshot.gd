extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.season_end = App.now_unix() + 3 * 86400 + 5 * 3600
	App.cloud_uid = "test-uid-harness"   # so the no-account caveat is not shown
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/firestore_app.json"))
	App.prize_table = cfg["prize_table"]
	App.prize_pool_declared = float(cfg["prize_pool"])
	App.prize_pool_declared = 10000.0
	m._apply_direction()
	m.show_screen("board")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/board_empty.png")
	# and with rows as the database would return them
	App.board_rows = [
		{"rank": 1, "uid": "u1", "name": "TEST ROW 1", "stars": 9},
		{"rank": 2, "uid": "u2", "name": "TEST ROW 2", "stars": 7},
		{"rank": 3, "uid": "u3", "name": "TEST ROW 3", "stars": 6},
	]
	m.show_screen("board")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/board_rows.png")
	print("ok rows=%d" % App.board_rows.size())
	quit()
