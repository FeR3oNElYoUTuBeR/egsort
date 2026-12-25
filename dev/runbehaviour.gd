extends SceneTree
# A real run, driven through its own code paths: the lose path when the last
# soldier falls, the win path when the boss's timer runs out, and the payout that
# follows each. This is the check that cannot be made from a still frame.

func _init() -> void:
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	App.cloud_uid = ""
	App.coins = 0.0
	App.gold = 0

	# ---- a run played to death
	var r = load("res://run/run.tscn").instantiate()
	get_root().add_child(r)
	await _frames(8)
	r.coins = 40
	r.kills = 7
	var squad: int = r.soldiers.size()
	r.soldiers.clear()
	r._drop_soldier()
	await _frames(2)
	print("PROBE lose: squad_at_start=", squad, " state=", r.state,
		" end_visible=", r.hud.end_root.visible,
		" title=", r.hud.end_root.get_node("Title").text)
	var c0 := App.coins
	var g0 := App.gold
	r.collect()
	print("PROBE lose payout: coins+=", App.coins - c0, " gold+=", App.gold - g0,
		" (run said coins=40 kills=7, gold_for_kills=", App.gold_for_kills(7), ")")
	await _frames(2)

	# ---- a run played to a win
	App.coins = 0.0
	App.gold = 0
	var w = load("res://run/run.tscn").instantiate()
	get_root().add_child(w)
	await _frames(8)
	w.coins = 90
	w.kills = 25
	w.boss_die = 0.01
	await _frames(4)
	print("PROBE win: state=", w.state, " end_visible=", w.hud.end_root.visible,
		" title=", w.hud.end_root.get_node("Title").text)
	var c1 := App.coins
	var g1 := App.gold
	w.collect()
	print("PROBE win payout: coins+=", App.coins - c1, " gold+=", App.gold - g1,
		" (run said coins=90 kills=25, gold_for_kills=", App.gold_for_kills(25), ")")
	quit()
