extends SceneTree

# Drives the lane run headlessly for verification: picks a deck for the next gate
# row through the same input path a thumb uses, and either saves stills or just
# lets the sim run.

var run: Node3D
var frames := 0

func _init() -> void:
	_run()

func _run() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	var stills := OS.get_cmdline_user_args().has("--stills")
	var max_frames := 9500
	if stills:
		max_frames = 60
	var shots := {10: "run_a", 40: "run_b"}
	while frames < max_frames:
		_drive()
		await process_frame
		frames += 1
		if stills and shots.has(frames):
			var img := get_root().get_texture().get_image()
			img.save_png("/downloads/%s.png" % shots[frames])
			print("still ", shots[frames], " travel=", run.conv.travel, " soldiers=", run.soldiers.size(), " state=", run.state)
		if frames % 300 == 0:
			print("f=%d t=%.1f travel=%.1f sold=%d kills=%d contacts=%d coins=%d" % [frames, run.run_time, run.conv.travel, run.soldiers.size(), run.kills, run.contacts, run.coins])
		if run.state == "win" or run.state == "lose":
			print("END state=", run.state, " travel=%.1f" % run.conv.travel, " soldiers=", run.soldiers.size(), " kills=", run.kills, " coins=", run.coins, " t=%.1f" % run.run_time)
			if stills:
				await process_frame
				get_root().get_texture().get_image().save_png("/downloads/run_end.png")
			break
	print("done frames=", frames, " travel=%.1f" % run.conv.travel, " state=", run.state)
	quit()

func _drive() -> void:
	var want := _want_lat()
	if absf(want - run.lat) < 0.4:
		return
	var ev := InputEventScreenDrag.new()
	ev.relative = Vector2(signf(want - run.lat) * 60.0, 0.0)
	Input.parse_input_event(ev)

func _want_lat() -> float:
	var best: float = run.lat
	var best_score := -1e9
	for g in run.gates:
		if g["done"]:
			continue
		var d: float = g["d"]
		if d < 2.0:
			continue
		if d > 34.0:
			break
		for i in range(2):
			var lane: Dictionary = g["lanes"][i]
			var lat := -3.0 if i == 0 else 3.0
			var score := 0.0
			if lane["kind"] == "mul":
				score = 400.0 * float(lane["val"])
			elif lane["kind"] == "add":
				score = 40.0 + float(lane["val"]) * 3.0
			else:
				score = -float(lane["val"]) * 4.0
			if score > best_score:
				best_score = score
				best = lat
		break
	return best
