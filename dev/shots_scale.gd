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
	App.cloud_uid = "u1"
	App.invite_attached = false
	App.pending_invite_code = ""
	m._apply_direction()
	var keys := ["signin", "home", "tasks", "board", "gems", "coins", "referrals", "levels", "settings", "history_gems", "history_coins", "roster"]
	for k in keys:
		m.show_screen(k)
		await _shot("scale_" + k)
	quit()
