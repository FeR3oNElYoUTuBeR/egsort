extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	get_root().size = Vector2i(720, 1280)
	var holder := Control.new()
	get_root().add_child(holder)
	await process_frame
	for kind in ["colorrect", "label", "cargo_label", "panel"]:
		var t0 := Time.get_ticks_usec()
		for i in range(30):
			var n: Control
			match kind:
				"colorrect": n = ColorRect.new()
				"label": n = Label.new()
				"cargo_label": n = CargoUI.label("نص", 16, Color("222222"), true)
				"panel": n = CargoUI.panel(Color("ffffff"), 18, 10, Color("e2d8ef"), 2)
			holder.add_child(n)
		var t1 := Time.get_ticks_usec()
		print("BENCH %-12s 30 nodes = %6.1f ms" % [kind, (t1 - t0) / 1000.0])
		for c in holder.get_children():
			holder.remove_child(c)
			c.queue_free()
		await process_frame
	quit()
