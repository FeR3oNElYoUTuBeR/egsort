extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	get_root().size = Vector2i(720, 1280)
	var holder := Control.new()
	get_root().add_child(holder)
	await process_frame
	var fb := UI.font_bold()
	print("BENCH fallbacks=", fb.fallbacks.size())
	for n in [30]:
		var t0 := Time.get_ticks_usec()
		for i in range(n):
			var l := Label.new()
			l.text = "نص عربي"
			l.add_theme_font_override("font", fb)
			holder.add_child(l)
		print("BENCH with_fallbacks 30 = %6.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
		for c in holder.get_children():
			holder.remove_child(c)
			c.queue_free()
		await process_frame
	var saved: Array = fb.fallbacks
	fb.fallbacks = []
	var t1 := Time.get_ticks_usec()
	for i in range(30):
		var l := Label.new()
		l.text = "نص عربي"
		l.add_theme_font_override("font", fb)
		holder.add_child(l)
	print("BENCH no_fallbacks   30 = %6.1f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))
	fb.fallbacks = saved
	quit()
