extends SceneTree
func _init() -> void:
	_run()

# the tamper screen twice: with the download link from config, and without it,
# where the button must be absent rather than dead
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	m._apply_direction()
	App.download_url = "https://play.google.com/store/apps/details?id=com.vortx.game"
	m.show_screen("tamper")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/tamper_ar.png")
	print("SHOT tamper with link")
	App.download_url = ""
	App.lang = "en"
	m._apply_direction()
	m.show_screen("tamper")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/tamper_en_nolink.png")
	print("SHOT tamper no link")
	quit()
