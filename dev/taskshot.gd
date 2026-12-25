extends SceneTree
func _init() -> void:
	_run()

# the task list with the online task finished: it must show 30 of 30 and be
# claimable, not a card that says done and pays nothing
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.online_day = App.today_key()
	App.online_seconds = 1800.0
	# the prefs file survives between harness runs, so the task state is cleared
	# here to make the claim test repeatable
	App.task_done = {}
	App.task_retired = []
	m._apply_direction()
	m.show_screen("tasks")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/tasks_online.png")
	print("SHOT online_minutes=", App.online_minutes())
	# and the claim path itself, off-account
	App.gems = 0
	m._claim_online()
	print("CLAIM state=%s gems=%d" % [App.task_state("online"), App.gems])
	m._claim_online()
	print("CLAIM twice state=%s gems=%d" % [App.task_state("online"), App.gems])
	quit()
