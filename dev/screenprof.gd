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
	App.cloud_email = "foron57@gmail.com"
	m._apply_direction()
	var keys := ["home", "tasks", "board", "gems", "coins", "referrals", "levels", "settings", "history_gems", "history_coins", "roster", "signin"]
	for round in [1, 2]:
		for k in keys:
			var t0 := Time.get_ticks_usec()
			m.show_screen(k)
			var t1 := Time.get_ticks_usec()
			await process_frame
			var t2 := Time.get_ticks_usec()
			print("PROF r%d %-14s total=%6.1f add=%6.1f frame=%6.1f" % [round, k, (t2 - t0) / 1000.0, m._add_us / 1000.0, (t2 - t1) / 1000.0])
	quit()
