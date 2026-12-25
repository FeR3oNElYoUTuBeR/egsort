extends SceneTree
func _init() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/%s.png" % name)
	print("SHOT ", name)

# the end-of-level panel in Arabic: the two lines that used to be English
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	var r: Node = load("res://run/run.tscn").instantiate()
	get_root().add_child(r)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	for i in range(20):
		await process_frame
	r.hud.show_end(true, 5000, 42)
	await _shot("screen_13_end")
	var t: Label = r.hud.end_root.get_node("Title")
	var s: Label = r.hud.end_root.get_node("Sub")
	print("END title=", t.text, " | sub=", s.text)
	quit()
