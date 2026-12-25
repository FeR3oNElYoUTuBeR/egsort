extends SceneTree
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
	var m: Node = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.maintenance = false
	App.cloud_uid = ""
	App.pending_invite_code = ""
	App.invite_attached = false
	m._apply_direction()

	m.show_screen("signin")
	await process_frame
	# a well-formed code that the database does not have: not an error, just not found
	m._invite_le.text = "VORTX-ZZZZ"
	m._invite_validate()
	await _shot("screen_19_code_not_found")

	# a code that is actually malformed: this one can be called wrong
	m._invite_le.text = "ZZ"
	m._invite_validate()
	await _shot("screen_20_code_malformed")

	# attached
	m._invite_le.text = "VORTX-HUQ2"
	App.invite_attached = true
	m._invite_validate()
	await _shot("screen_21_code_attached")
	quit()
