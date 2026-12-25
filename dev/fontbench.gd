extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	get_root().size = Vector2i(720, 1280)
	var holder := Control.new()
	get_root().add_child(holder)
	await process_frame
	var fb := UI.font_bold()
	print("BENCH font_bold first call cached=", fb != null)
	var t0 := Time.get_ticks_usec()
	for i in range(30):
		var l := Label.new()
		l.text = "نص"
		l.add_theme_font_override("font", fb)
		holder.add_child(l)
	print("BENCH label+font_override 30 = %6.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for c in holder.get_children():
		holder.remove_child(c)
		c.queue_free()
	await process_frame
	t0 = Time.get_ticks_usec()
	for i in range(30):
		var l := Label.new()
		l.text = "نص"
		l.add_theme_font_size_override("font_size", 16)
		holder.add_child(l)
	print("BENCH label+size_only    30 = %6.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for c in holder.get_children():
		holder.remove_child(c)
		c.queue_free()
	await process_frame
	t0 = Time.get_ticks_usec()
	for i in range(30):
		var l := CargoUI.label("نص", 16, Color("222222"), false)
		holder.add_child(l)
	print("BENCH cargo_nobold       30 = %6.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	quit()
