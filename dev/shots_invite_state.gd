extends SceneTree
func _init() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/%s.png" % name)
	print("SHOT ", name)

# the sign-up card with an invite typed and not yet attached, and with one that
# has landed: the line has to say which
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
	App.cloud_uid = ""
	m._apply_direction()

	App.pending_invite_code = "VORTX-HUQ2"
	App.invite_code_at = Time.get_unix_time_from_system()
	App.invite_attached = false
	m.show_screen("signin")
	await _shot("screen_17_invite_waiting")

	App.invite_attached = true
	m.show_screen("signin")
	await _shot("screen_18_invite_attached")
	print("RETRY due=", App.invite_retry_due())
	quit()
