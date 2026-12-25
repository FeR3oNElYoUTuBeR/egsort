extends SceneTree
func _init() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/screen_%s.png" % name)
	print("SHOT ", name)

# ten screens as a player sees them: plausible balances, a day part-way through,
# nothing that needs explaining
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.maintenance = false
	App.season_end = 0.0
	App.gems = 24600
	App.coins = 9400.0
	App.gold = 260
	App.ads_watched = 3
	App.online_seconds = 780.0
	App.online_day = App.today_key()
	App.task_day = App.today_key()
	App.task_done = {}
	m._apply_direction()

	# a fresh install: no account yet, so this is the first screen
	App.cloud_uid = ""
	m.show_screen("signin")
	await _shot("01_signin")

	m.show_screen("home")
	await _shot("02_home")
	m.show_screen("tasks")
	await _shot("04_tasks")
	m.show_screen("levels")
	await _shot("05_upgrades")
	m.show_screen("board")
	await _shot("06_board")
	m.show_screen("gems")
	await _shot("07_gems")
	m.show_screen("coins")
	await _shot("08_coins")
	m.show_screen("settings")
	await _shot("09_settings")
	App.maintenance = true
	m.show_screen("maintenance")
	await _shot("10_maintenance")
	App.maintenance = false

	quit()
