extends SceneTree
func _init() -> void:
	_run()

# the HUD in all five languages, on a still frame: the pill and the end panel are
# what the vertical metrics are being judged on, and Arabic, Devanagari, Chinese,
# Turkish and English each need different room for a descender
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	get_root().size = Vector2i(720, 1280)
	var dummy := Node.new()
	dummy.set_script(GDScript.new())
	get_root().add_child(dummy)
	for lang in ["ar", "en", "tr", "hi", "zh"]:
		App.lang = lang
		var h = RunHUD.build(dummy)
		get_root().add_child(h)
		UI.scale_type(h)
		await process_frame
		for k in ["fire", "dmg", "rev"]:
			if h.cards.has(k):
				h.cards[k]["price"].text = "250"
		h.show_end(true, 5000, 42)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png("/downloads/hud_%s.png" % lang)
		print("SHOT hud_", lang, " pill=", App.t("hud_upgrade"), " collect=", App.t("hud_collect"))
		get_root().remove_child(h)
		h.queue_free()
		await process_frame
	quit()
