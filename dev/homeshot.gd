extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	Ads.enabled = false
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	m._apply_direction()
	m.show_screen("home")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	img.save_png("/downloads/home_now.png")
	print("gems=%d coins=%.2f signed_in=%s" % [App.gems, App.coins, App.cloud_email])
	quit()
