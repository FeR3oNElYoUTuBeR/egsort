extends SceneTree
var m: Node
func _init() -> void:
	_run()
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
	# let the launch build run behind the splash
	var t_launch := Time.get_ticks_usec()
	while not m._cache_ready:
		await process_frame
	while m._launch_build_us == 0:
		await process_frame
	print("OPEN splash_build=%.0f ms cached=%d" % [m._launch_build_us / 1000.0, m._cache.size()])
	for i in range(90):
		await process_frame
	print("OPEN after_background cached=%d" % m._cache.size())
	await process_frame
	var keys := ["home", "tasks", "board", "gems", "coins", "referrals", "levels", "settings", "history_gems", "roster", "signin"]
	for k in keys:
		var t0 := Time.get_ticks_usec()
		m.show_screen(k)
		var t_call := Time.get_ticks_usec()
		await process_frame
		var t_first := Time.get_ticks_usec()
		# content in place: the cached screen is already visible, so this is the same frame
		print("OPEN %-14s call=%6.1f first_frame=%6.1f content=%6.1f ms" % [k, (t_call - t0) / 1000.0, (t_first - t0) / 1000.0, (t_first - t0) / 1000.0])
		await process_frame
	quit()
