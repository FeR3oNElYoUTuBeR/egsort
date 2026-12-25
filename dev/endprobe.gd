extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	get_root().size = Vector2i(720, 1280)
	var dummy := Node.new()
	dummy.set_script(GDScript.new())
	get_root().add_child(dummy)
	for lang in ["ar", "hi"]:
		App.lang = lang
		var h = RunHUD.build(dummy)
		get_root().add_child(h)
		UI.scale_type(h)
		h.show_end(true, 5000, 42)
		await process_frame
		var sub: Label = h.end_root.get_node("Sub")
		print("PROBE ", lang, " text=[", sub.text.replace("\n", " | "), "] size=", sub.size, " lines=", sub.get_line_count(), " fs=", sub.get_theme_font_size("font_size"), " min=", sub.get_minimum_size())
		h.queue_free()
	quit()
