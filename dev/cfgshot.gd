extends SceneTree
func _init() -> void:
	_run()

# the config parser against the shapes the document might arrive in: a real JSON
# object with typed numbers, and the old stringified form where every value came
# through as text. Both must produce the same board and the same season pill.
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	var table := []
	for i in range(100):
		table.append(1000 if i < 3 else (95 if i < 5 else max(50, 95 - (i - 4))))
	# make it add up to exactly 10000 the way the real table does
	var sum := 0
	for v in table:
		sum += v
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/firestore_app.json"))
	var good: Array = real["prize_table"]

	var typed := JSON.stringify({
		"season_id": "s1", "prize_pool": 10000, "prize_table": good,
		"season_end_at": 1767000000, "maintenance": false,
		"channel_url": "", "download_url": "", "maintenance_message": "",
	})
	var stringy := JSON.stringify({
		"season_id": "s1", "prize_pool": "10000", "prize_table": JSON.stringify(good),
		"season_end_at": "1767000000", "maintenance": "false",
		"channel_url": "", "download_url": "", "maintenance_message": "",
	})
	for label in [["typed", typed], ["stringy", stringy]]:
		App.prize_table = []
		App.prize_pool_declared = 0.0
		App.season_end = 0.0
		m._on_config_loaded(String(label[1]))
		print("SHAPE %s -> table=%d pool=%.0f ok=%s end=%.0f" % [label[0], App.prize_table.size(),
			App.prize_pool_declared, str(App.prize_table_ok()), App.season_end])
	App.lang = "ar"
	m._apply_direction()
	m.show_screen("board")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/board_config_parsed.png")
	print("SHOT board")
	quit()
