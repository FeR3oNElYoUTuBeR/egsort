extends SceneTree
func _init() -> void:
	_run()
func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/screen_%s.png" % name)
	print("SHOT ", name)
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var m: Node = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.maintenance = false
	App.season_end = 0.0
	App.gems = 24600
	App.coins = 9400.0
	App.gold = 260
	App.cloud_uid = ""
	m._apply_direction()
	m.show_screen("upgrades" if false else "levels")
	await _shot("05_upgrades")
	m.show_screen("board")
	await _shot("06_board")
	print("COUNTDOWN '", m._countdown_text(), "'")
	quit()
