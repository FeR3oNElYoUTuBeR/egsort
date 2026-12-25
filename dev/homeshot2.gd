extends SceneTree
var m: Node
func _init() -> void:
	_run()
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
	m.show_screen("home")
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/home_purple_ar.png")
	print("SHOT home_purple_ar")
	App.lang = "en"
	m.show_screen("home")
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/home_purple_en.png")
	print("SHOT home_purple_en")
	quit()
