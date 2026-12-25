extends SceneTree
var m: Node
func _init() -> void:
	_run()
func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/%s.png" % name)
	print("SHOT ", name)
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	m = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.maintenance = false
	App.cloud_uid = "uid-1234567890abcdef"
	m._apply_direction()
	m.show_screen("splash")
	for i in range(40):
		await process_frame
	print("DBG cache=", m._cache.keys())
	for k in ["home", "settings", "board"]:
		m.show_screen(k)
		await process_frame
		await process_frame
		var c: Control = m._cache.get(k, null)
		print("DBG ", k, " cached=", c != null, " vis=", c.visible if c else "-", " size=", c.size if c else "-", " kids=", c.get_child_count() if c else "-")
		await _shot("cached_" + k)
	quit()
