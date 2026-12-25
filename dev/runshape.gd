extends SceneTree
# Runs the lane end to end headlessly and prints the shape of the run: squad size
# over time, when the first soldier was lost, and how it ended.
#   --passive  never steer toward a gate (a player who does not grow the squad)
#   --greedy   steer to the best gate in reach (a player who chases the multipliers)

const STEP := 1.0 / 60.0
const PER_FRAME := 24

var run: Node3D
var t := 0.0
var first_loss := -1.0
var last_squad := 0
var greedy := true
var row := ""

func _init() -> void:
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _run() -> void:
	greedy = not OS.get_cmdline_user_args().has("passive")
	var argv := OS.get_cmdline_user_args()
	if argv.size() > 1:
		seed(int(argv[1]))
	row = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ("greedy" if greedy else "passive")
	Ads._loaded = true
	Ads.enabled = false
	App.lang = "ar"
	var scn: PackedScene = load("res://run/run.tscn")
	run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	last_squad = run.soldiers.size()
	var marks := [0.0, 5.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0, 75.0, 90.0]
	var next_mark := 0
	while t < 260.0:
		for i in range(PER_FRAME):
			if run.state == "run":
				run._step(STEP)
				t += STEP
		if greedy:
			_drive()
		if run.soldiers.size() < last_squad and first_loss < 0.0:
			first_loss = t
		last_squad = run.soldiers.size()
		while next_mark < marks.size() and t >= marks[next_mark]:
			print("SHAPE %s t=%5.1f squad=%3d kills=%4d travel=%5.1f state=%s" % [row, t, run.soldiers.size(), run.kills, run.conv.travel, run.state])
			next_mark += 1
		if run.state != "run":
			break
		await process_frame
	print("SHAPE %s END t=%.1f state=%s squad=%d kills=%d coins=%d first_loss=%.1f travel=%.1f" % [row, t, run.state, run.soldiers.size(), run.kills, run.coins, first_loss, run.conv.travel])
	quit()

func _drive() -> void:
	var want := _want_lat()
	if absf(want - run.lat) < 0.4:
		return
	var ev := InputEventScreenDrag.new()
	ev.relative = Vector2(signf(want - run.lat) * 60.0, 0.0)
	Input.parse_input_event(ev)

func _want_lat() -> float:
	# wave mode: the row the squad will step through next is the nearest one that is
	# not taken. Steer to its better lane and stay there until it is taken.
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
	var best_lane := 0
	var best_score := -1e9
	for i in range(2):
		var lane: Dictionary = near["lanes"][i]
		var score := 0.0
		if lane["kind"] == "mul":
			score = 400.0 * float(lane["val"])
		elif lane["kind"] == "add":
			score = 40.0 + float(lane["val"]) * 3.0
		else:
			score = -float(lane["val"]) * 4.0
		if score > best_score:
			best_score = score
			best_lane = i
	return -2.5 if best_lane == 0 else 2.5
