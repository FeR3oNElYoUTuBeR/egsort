extends SceneTree
func _init() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/%s.png" % name)
	print("SHOT ", name)

# the referrals screen as it ships (empty, no invites yet), the same screen with
# both states present, and the sign-up screen with the code field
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
	App.referrals = []
	m._apply_direction()

	m.show_screen("referrals")
	await _shot("screen_14_referrals_empty")

	m.show_screen("signin")
	await _shot("screen_15_signin_code")

	# both states, with local sample values so the two rows can be judged. Not a
	# shipped frame: no real invite exists yet.
	var now := int(Time.get_unix_time_from_system())
	App.referrals = [
		{"uid": "sample_a", "name": "سارة", "status": "pending", "created_at": now - 7200},
		{"uid": "sample_b", "name": "أحمد", "status": "counted", "created_at": now - 86400 * 2},
	]
	m.show_screen("referrals")
	await _shot("screen_16_referrals_states")
	print("REFS ", App.invites_counted(), " counted ", App.invites_pending(), " pending")
	quit()
