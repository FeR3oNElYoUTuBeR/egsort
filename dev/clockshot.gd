extends SceneTree

# Checks the two things the clock change has to get right: a phone whose date is
# wrong must not move the day key, and the season line and the pool on the home
# screen must come from config rather than from the code.
func _init() -> void:
	_run()


func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame

	App.lang = "ar"
	# a phone three days slow, then the corrected clock
	App.sync_clock(Time.get_unix_time_from_system() - 3.0 * 86400.0)
	print("device_day=%s corrected_day=%s offset=%.0fs" % [
		Time.get_date_string_from_system(), App.today_key(), App.clock_offset])

	# the config document as it sits in config/firestore_app.json
	var raw := FileAccess.get_file_as_string("res://config/firestore_app.json")
	var doc: Dictionary = JSON.parse_string(raw)
	# a season ending in three days and change, so the pill has something to say
	var end_unix := int(App.now_unix()) + 3 * 86400 + 5 * 3600
	doc["season_end_at"] = end_unix
	m._on_config_loaded(JSON.stringify(doc))
	print("season=%s end=%d pool=%.0f left=%s" % [
		App.season_id, int(App.season_end), App.prize_pool(), App.season_left_text()])

	m._apply_direction()
	m.show_screen("home")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/home_season.png")

	# a table that does not add up to the pool must not be paid out of
	var bad := doc.duplicate(true)
	bad["prize_table"] = [1000, 1000, 1000, 95]
	m._on_config_loaded(JSON.stringify(bad))
	print("bad table ok=%s pool=%.0f prize1=%.0f" % [str(App.prize_table_ok()), App.prize_pool(), App.prize_for(1)])
	m._on_config_loaded(JSON.stringify(doc))
	print("good table ok=%s pool=%.0f prize4=%.0f prize100=%.0f" % [
		str(App.prize_table_ok()), App.prize_pool(), App.prize_for(4), App.prize_for(100)])

	# an ISO timestamp and a Firestore-shaped array must land the same way
	var alt := {"season_end_at": "2026-12-21T20:00:00Z",
		"prize_table": {"arrayValue": {"values": [{"integerValue": "1000"}, {"integerValue": "500"}]}}}
	m._on_config_loaded(JSON.stringify(alt))
	print("alt end=%d table=%s" % [int(App.season_end), str(App.prize_table)])
	quit()
