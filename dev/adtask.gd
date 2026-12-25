extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	await process_frame
	m.show_screen("tasks")
	await process_frame
	print("before: watched=%d gems=%d" % [App.ads_watched, App.gems])
	var opened: bool = Ads.show_task_ad(m._ad_task_closed)
	var s: Node = Ads.surface()
	print("opened=%s surface_visible=%s" % [str(opened), str(s.visible)])
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/ad_task_open.png")
	# closing is the only thing that credits
	s._close()
	await process_frame
	print("after close: watched=%d gems=%d paid=%s" % [App.ads_watched, App.gems, str(App.ads_task_paid)])
	# a second close must not credit again
	s._close()
	await process_frame
	print("after second close: watched=%d gems=%d" % [App.ads_watched, App.gems])
	# drive it to the end and check the task pays once
	for i in range(10):
		Ads.show_task_ad(m._ad_task_closed)
		s._close()
		await process_frame
	print("at the end: watched=%d gems=%d paid=%s" % [App.ads_watched, App.gems, str(App.ads_task_paid)])
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/ad_task_done.png")
	quit()
