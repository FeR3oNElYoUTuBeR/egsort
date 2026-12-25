extends SceneTree
func _init() -> void:
	_run()

# the test the parent asked for: every live task complete, bar must read exactly
# 100 and every chest must be lit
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
	App.task_done = {}
	App.task_retired = []
	App.chest_claimed = {}
	App.gems = 0
	var rows: Array = m._tasks_data()
	print("LIVE tasks: ", _live(rows))
	print("BAR at zero: ", m._tasks_progress(rows))
	App.ads_watched = 10
	print("BAR two of three: ", m._tasks_progress(m._tasks_data()))
	App.task_finish("whatsapp")
	var pct: int = m._tasks_progress(m._tasks_data())
	print("BAR three of three: ", pct)
	App.task_done = {}
	App.ads_watched = 10
	App.task_finish("online")
	App.task_finish("whatsapp")
	m._apply_direction()
	m.show_screen("tasks")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/tasks_full.png")
	print("SHOT pct=", pct, " chests at 100 claimable=", pct >= 100)
	quit()

func _live(rows: Array) -> int:
	var n := 0
	for r in rows:
		if r.get("unavailable", false):
			continue
		if int(r["reward"]) <= 0:
			continue
		if r.has("live") and not bool(r["live"]):
			continue
		n += 1
	return n
