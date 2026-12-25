extends SceneTree
var m: Node
func _init() -> void:
	_run()
func _texts(n: Node) -> int:
	var c := 0
	if n is Label or (n is Button and (n as Button).text != ""):
		c += 1
	for k in n.get_children():
		c += _texts(k)
	return c
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	m = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.maintenance = false
	App.cloud_uid = "uid-1234567890abcdef"
	m._apply_direction()
	var t_launch := Time.get_ticks_usec()
	while not m._cache_ready:
		await process_frame
	while m._launch_build_us == 0:
		await process_frame
	print("OPEN splash_build=%.0f ms cached=%d" % [m._launch_build_us / 1000.0, m._cache.size()])
	for i in range(90):
		await process_frame
	print("OPEN after_background cached=%d" % m._cache.size())
	var keys := ["home", "tasks", "board", "gems", "coins", "referrals", "levels", "settings", "history_gems", "history_coins", "roster", "signin"]
	for k in keys:
		var before: Control = m._cache.get(k, null)
		var t0 := Time.get_ticks_usec()
		m.show_screen(k)
		var t_call := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var t_first := Time.get_ticks_usec()
		var t_content := -1.0
		for j in range(8):
			if m._cache.get(k, null) != before:
				t_content = (Time.get_ticks_usec() - t0) / 1000.0
				break
			await process_frame
		var c: Control = m._cache.get(k, null)
		print("OPEN %-14s call=%5.2f first_frame=%6.1f content=%6.1f nodes=%d texts=%d" % [k, (t_call - t0) / 1000.0, (t_first - t0) / 1000.0, t_content, m._count_nodes(c) if c else -1, _texts(c) if c else -1])
	quit()
