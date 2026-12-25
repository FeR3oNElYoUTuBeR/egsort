extends SceneTree
func _init() -> void:
	_run()

# the new peg, on the three screens where a player sees it: the gem withdrawal
# tiers, the coin withdrawal tiers, and the home coin pill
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
	App.hold_id = ""
	App.hold_amount = 0.0
	App.gems = 60000
	App.coins = 12000.0
	m._apply_direction()
	for pair in [["gems", "peg_gems"], ["coins", "peg_coins"], ["home", "peg_home"]]:
		m.show_screen(String(pair[0]))
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png("/downloads/%s.png" % String(pair[1]))
		print("SHOT ", pair[1])
	print("RATES gems_egp(60000)=%.2f coins_egp(12000)=%.2f" % [App.gems_egp(), App.coins_egp()])
	quit()
