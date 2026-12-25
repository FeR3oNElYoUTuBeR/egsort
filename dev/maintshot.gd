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
	App.maintenance = true
	m._apply_direction()
	m.show_screen("home")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/maintenance.png")
	print("current_screen=%s" % m._current)
	quit()
