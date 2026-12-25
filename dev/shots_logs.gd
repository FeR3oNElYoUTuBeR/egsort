extends SceneTree
func _init() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingFrame()
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/%s.png" % name)
	print("SHOT ", name)

func RenderingFrame() -> void:
	await process_frame

# settings with the two history rows, and each log. No plugin in this harness, so
# there is no account to read claims from: the logs show the state a new player
# sees, which is the honest one to shoot.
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
	App.claims = []
	m._apply_direction()
	m.show_screen("settings")
	await _shot("screen_09_settings")
	m.show_screen("history_gems")
	await _shot("screen_11_log_gems")
	m.show_screen("history_coins")
	await _shot("screen_12_log_coins")

	# layout only: local sample values, so the row drawing is checked on pixels.
	# Not a shipped frame and not a claim that anyone asked for a withdrawal.
	var now := int(Time.get_unix_time_from_system())
	App.claims = [
		{"id": "sample_a", "kind": "gems", "amount": 24000.0, "currency": "EGP", "method": "Vodafone Cash",
		 "status": "pending", "requested_at": now - 3600, "receipt": ""},
		{"id": "sample_b", "kind": "gems", "amount": 12000.0, "currency": "EGP", "method": "InstaPay",
		 "status": "paid", "requested_at": now - 86400 * 3, "receipt": "VF-8874123"},
		{"id": "sample_c", "kind": "coins", "amount": 5000.0, "currency": "EGP", "method": "Vodafone Cash",
		 "status": "pending", "requested_at": now - 600, "receipt": ""},
	]
	m.show_screen("history_gems")
	await _shot("sample_log_gems")
	m.show_screen("history_coins")
	await _shot("sample_log_coins")
	print("CLAIMS ", App.claims.size())
	quit()
