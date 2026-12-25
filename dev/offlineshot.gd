extends SceneTree

# The two screens that are not the game, with their icons frozen mid-loop so the
# still shows the animation at a state a player would actually catch.
func _init() -> void:
	_run()


func _snap(path: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(path)


func _find_anim(n: Node, has_turn: bool) -> Node:
	for c in n.get_children():
		if c is Control and c.has_method("_draw"):
			if has_turn and c.get("turn_secs") != null:
				return c
			if not has_turn and c.get("cycle") != null:
				return c
		var r := _find_anim(c, has_turn)
		if r != null:
			return r
	return null


func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.net = false
	App.pending = [
		{"rid": "u1_ad3", "gems": 0, "coins": 6.0, "gold": 0, "label": "ad3", "waited": true},
		{"rid": "u1_chest50", "gems": 100, "coins": 0.0, "gold": 0, "label": "chest50", "waited": true},
		{"rid": "u1_2026-12-18_run120", "gems": 0, "coins": 0.0, "gold": 12, "label": "run120", "waited": true},
	]
	m._apply_direction()
	m.show_screen("offline")
	await process_frame
	var sig := _find_anim(m._holder, false)
	if sig != null:
		sig.t = 0.74
	await _snap("/downloads/offline_ar.png")
	print("screen=%s pending=%d" % [m._current, App.pending.size()])

	App.lang = "en"
	m._apply_direction()
	m.show_screen("offline")
	await process_frame
	var sig2 := _find_anim(m._holder, false)
	if sig2 != null:
		sig2.t = 0.30
	await _snap("/downloads/offline_en.png")

	# the home screen carries the same state as a strip
	App.lang = "ar"
	m._apply_direction()
	m.show_screen("home")
	await _snap("/downloads/home_offline_strip.png")

	# maintenance, with the cog caught mid-turn
	App.net = true
	App.pending = []
	App.maintenance = true
	m.show_screen("home")
	await process_frame
	var cog := _find_anim(m._holder, true)
	if cog != null:
		cog.t = 0.3
	await _snap("/downloads/maintenance_gear.png")
	print("current_screen=%s" % m._current)
	quit()
