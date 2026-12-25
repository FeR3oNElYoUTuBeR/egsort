extends SceneTree
var m: Node
func _init() -> void:
	_run()
func _shot(name: String) -> void:
	await process_frame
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
	App.cloud_uid = ""
	App.cloud_email = ""
	App.pending_invite_code = ""
	App.invite_attached = false
	m._apply_direction()
	m.show_screen("signin")
	await process_frame
	m._invite_le.text = ""
	m._invite_validate()
	await _shot("final_signin_empty")
	App.cloud_uid = "uid-1234567890abcdef"
	for k in ["tasks", "board", "gems", "referrals", "settings", "levels"]:
		m.show_screen(k)
		await _shot("final_" + k)
	quit()
