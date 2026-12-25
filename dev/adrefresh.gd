extends SceneTree
func _find_label(n: Node, needle: String) -> bool:
	if n is Label and needle in (n as Label).text:
		return true
	for c in n.get_children():
		if _find_label(c, needle):
			return true
	return false
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	await process_frame
	App.gems = 8450
	App.ads_watched = 9
	App.ads_task_paid = false
	m.show_screen("tasks")
	await process_frame
	Ads.show_task_ad(m._ad_task_closed)
	await process_frame
	# the player leaves the tasks screen while the ad is still open
	m.show_screen("home")
	await process_frame
	print("home shows 8,450 before close: ", _find_label(m, "8,450"))
	Ads.surface()._close()
	await process_frame
	await process_frame
	print("home shows 8,460 after close:  ", _find_label(m, "8,460"))
	print("watched=%d current=%s" % [App.ads_watched, m._current])
	quit()
