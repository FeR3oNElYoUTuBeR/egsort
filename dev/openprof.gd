extends SceneTree
# Time from tap (show_screen call) to the first frame drawn, and to the moment the
# screen's content is in the tree. The first number is what the player feels.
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
	await process_frame
	var keys := ["home", "tasks", "board", "gems", "coins", "referrals", "levels", "settings", "history_gems", "roster", "signin"]
	for k in keys:
		var t0 := Time.get_ticks_usec()
		m.show_screen(k)
		var t_call := Time.get_ticks_usec()
		await process_frame
		var t_first := Time.get_ticks_usec()
		await process_frame
		var t_ready := Time.get_ticks_usec()
		print("OPEN %-14s call=%6.1f first_frame=%6.1f content=%6.1f ms" % [k, (t_call - t0) / 1000.0, (t_first - t0) / 1000.0, (t_ready - t0) / 1000.0])
	quit()
