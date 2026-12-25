extends SceneTree
func _init() -> void:
	_run()

# the gems screen while a claim is open: the balance is locked, the request
# button is dead, and the one live control is taking the request back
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
	App.gems = 8450
	App.coins = 1240.0
	App.hold_id = "uid123_1766000000000"
	App.hold_amount = 30.0
	# twelve qualifying days behind him, eighteen still to go
	App.act_days = 12
	m._apply_direction()
	m.show_screen("gems")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/withdraw_hold_ar.png")
	print("SHOT gems hold_open=", App.hold_open())
	App.lang = "en"
	App.currency = "USD"
	m._apply_direction()
	m.show_screen("coins")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/withdraw_hold_en.png")
	print("SHOT coins")
	quit()
