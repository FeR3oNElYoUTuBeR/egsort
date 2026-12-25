extends SceneTree
func _init() -> void:
	_run()

# the withdrawal condition, as he asked to see it: the page before submitting
# with nothing about it on screen, the panel after submitting at 12 of 30 days,
# and the same claim at 600 EGP where the requirement is 60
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
	App.gems = 60000
	App.coins = 12000.0
	App.season_end = 0.0
	App.act_days = 12
	App.act_day = App.today_key()
	App.act_day_ads = 7
	m._apply_direction()

	# before submitting: no hold, and nothing about a condition anywhere
	App.hold_id = ""
	App.hold_amount = 0.0
	m.show_screen("gems")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cond_before.png")
	print("SHOT cond_before hold_open=", App.hold_open())

	# after submitting at 12 EGP: 30 days needed, 12 done, 7 ads today
	App.hold_id = "uid123_1766000000000"
	App.hold_amount = 12.0
	App.hold_kind = "gems"
	m.show_screen("gems")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cond_12of30.png")
	print("SHOT cond_12of30 need=", App.act_days_needed(App.hold_amount), " left=", App.act_days_left(App.hold_amount))

	# the same player at 600 EGP: the requirement is 60 days, not 30
	App.hold_amount = 600.0
	m.show_screen("gems")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cond_600.png")
	print("SHOT cond_600 need=", App.act_days_needed(App.hold_amount), " left=", App.act_days_left(App.hold_amount))

	# coins, same rule
	App.hold_amount = 6.0
	App.hold_kind = "coins"
	m.show_screen("coins")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cond_coins.png")
	print("SHOT cond_coins need=", App.act_days_needed(App.hold_amount))

	# and the condition met
	App.act_days = 30
	App.hold_amount = 12.0
	App.hold_kind = "gems"
	m.show_screen("gems")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cond_ready.png")
	print("SHOT cond_ready ready=", App.act_ready(App.hold_amount))

	# the switch off: the panel is the claim and nothing else, and no ad surface
	App.withdraw_condition = false
	App.act_days = 12
	App.hold_amount = 12.0
	m.show_screen("gems")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cond_off.png")
	print("SHOT cond_off condition_on=", App.condition_on())

	# twenty days per band instead of thirty, on the same claim: the requirement
	# recomputes and the days already earned stay
	App.withdraw_condition = true
	App.withdraw_days_per_band = 20
	m.show_screen("gems")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cond_20.png")
	print("SHOT cond_20 need=", App.act_days_needed(12.0), " left=", App.act_days_left(12.0))
	quit()
