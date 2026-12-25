extends SceneTree

# Records a real playthrough. The sim is stepped in fixed 1/60 s ticks and only
# every Nth tick is rendered, so a 40 s run costs a few hundred renders instead
# of two and a half thousand.

const STEP := 1.0 / 60.0
const PER_FRAME := 8            # 7.5 fps of game time per saved frame
const MAX_FRAMES := 360

var run: Node3D
var saved := 0
var outdir := "/downloads/runframes"

func _init() -> void:
	_run()

func _run() -> void:
	App.lang = "ar"
	Ads._loaded = true
	Ads.enabled = false
	get_root().size = Vector2i(720, 1280)
	DirAccess.make_dir_recursive_absolute(outdir)
	for f in DirAccess.get_files_at(outdir):
		DirAccess.remove_absolute(outdir + "/" + f)
	var scn: PackedScene = load("res://run/run.tscn")
	run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	while saved < MAX_FRAMES:
		for i in range(PER_FRAME):
			if run.state == "run" or run.state == "win" or run.state == "lose":
				run._step(STEP)
		run._place_camera()
		_drive()
		await process_frame
		var img := get_root().get_texture().get_image()
		img.save_jpg("%s/f%04d.jpg" % [outdir, saved], 0.85)
		saved += 1
		if saved % 60 == 0:
			print("frame %d travel=%.1f sold=%d kills=%d state=%s" % [saved, run.conv.travel, run.soldiers.size(), run.kills, run.state])
		if run.state == "win" or run.state == "lose":
			# keep the camera rolling so the end panel is in the video
			for k in range(18):
				await process_frame
				get_root().get_texture().get_image().save_jpg("%s/f%04d.jpg" % [outdir, saved], 0.85)
				saved += 1
			break
	print("VIDEO_DONE frames=", saved, " state=", run.state, " kills=", run.kills, " coins=", run.coins)
	quit()

func _drive() -> void:
	var want := _want_lat()
	if absf(want - run.lat) < 0.4:
		return
	var ev := InputEventScreenDrag.new()
	ev.relative = Vector2(signf(want - run.lat) * 60.0, 0.0)
	Input.parse_input_event(ev)

func _want_lat() -> float:
	# the row the squad steps through next is the nearest one still standing
	var near: Dictionary = {}
	var nd := 1.0e9
	for g in run.gates:
		if g["done"]:
			continue
		var d: float = g["d"]
		if d < 1.0:
			continue
		if d < nd:
			nd = d
			near = g
	if near.is_empty():
		return run.lat
	var best: float = run.lat
	var bs: float = -1e9
	for i in range(2):
		var lane: Dictionary = near["lanes"][i]
		var sc := 0.0
		if lane["kind"] == "mul":
			sc = 400.0 * float(lane["val"])
		elif lane["kind"] == "add":
			sc = 40.0 + float(lane["val"]) * 3.0
		else:
			sc = -float(lane["val"]) * 4.0
		if sc > bs:
			bs = sc
			best = -2.5 if i == 0 else 2.5
	return best
