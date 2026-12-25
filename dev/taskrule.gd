extends SceneTree
func _count_label(n: Node, needle: String) -> int:
	var c := 0
	if n is Label and needle in (n as Label).text:
		c += 1
	for ch in n.get_children():
		c += _count_label(ch, needle)
	return c
func _init() -> void:
	_run()
func _run() -> void:
	App.task_day = ""
	App.task_done = {}
	App.task_retired = []
	App.ads_watched = 3
	App.ads_task_paid = false
	App.lang = "en"
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	await process_frame
	m.show_screen("tasks")
	await process_frame
	await process_frame
	print("day=%s pct_label_done=%d start_buttons=%d" % [App.task_day, _count_label(m, "Done"), _count_label(m, "Start")])
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/tasks_rule_open.png")
	# complete the ad task the way the game does
	App.ads_watched = 10
	App.ads_task_paid = true
	App.task_finish("ads")
	m.show_screen("tasks")
	await process_frame
	await process_frame
	print("after finish: done_labels=%d start_buttons=%d state=%s" % [_count_label(m, "Done"), _count_label(m, "Start"), App.task_state("ads")])
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/tasks_rule_done.png")
	# next day: it must be gone entirely
	App.task_day = "2000-01-01"
	m.show_screen("tasks")
	await process_frame
	await process_frame
	print("next day: ads_state=%s ads_card_present=%s retired=%s" % [App.task_state("ads"), str(_count_label(m, "Watch 10 ads") > 0), str(App.task_retired)])
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/tasks_rule_retired.png")
	quit()
