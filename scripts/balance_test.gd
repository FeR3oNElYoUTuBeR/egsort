extends SceneTree

# ==============================================================
#  Balance harness: plays thousands of matches headless with
#  different input policies and prints the numbers we tune on.
#  godot --headless --path . --script res://scripts/balance_test.gd
# ==============================================================

const Sim = preload("res://scripts/fight_sim.gd")

const DT := 1.0 / 60.0
const MAX_STEPS := 3800          # a hair past the 60s round timer

var _hist: Array = []


func _initialize() -> void:
	var n := 120
	print("== VORTX balance: ", n, " matches per policy ==")
	for pol in ["mash_light", "mash_heavy", "mash_all", "random", "turtle", "expert"]:
		_run(pol, n)
	print("")
	print("== matchup spread (expert vs AI), 60 matches each ==")
	var roster: Array = Sim.ROSTER
	for i in range(roster.size()):
		var j: int = (i + 1) % roster.size()
		_run_pair(roster[i], roster[j], 30)
	quit()


func _run(policy: String, n: int) -> void:
	var durs: Array = []
	var wins := 0
	var kos := 0
	var hits := 0
	var whiffs := 0
	var blocks := 0
	var p_hp_left := 0.0
	for i in range(n):
		var s := Sim.new(Sim.ROSTER[0], Sim.ROSTER[1 + (i % 4)], 1000 + i)
		var steps := _play(s, policy)
		durs.append(float(steps) * DT)
		if s.won:
			wins += 1
		if s.end_reason == "ko":
			kos += 1
		hits += s.p.hits
		whiffs += s.p.whiffs
		blocks += s.a.blocked
		p_hp_left += s.p.frac()
	var d: Array = durs.duplicate()
	d.sort()
	var med: float = d[int(d.size() / 2.0)]
	print("%-11s win %5.1f%%  ko %5.1f%%  dur med %5.1fs  p10 %5.1fs  p90 %5.1fs  hp_left %4.0f%%  hits/m %4.1f  whiff/m %4.1f  ai_blocks/m %4.1f" % [
		policy, 100.0 * float(wins) / n, 100.0 * float(kos) / n, med, d[int(d.size() * 0.1)],
		d[int(d.size() * 0.9)], 100.0 * p_hp_left / n, float(hits) / n, float(whiffs) / n,
		float(blocks) / n,
	])


func _run_pair(pdef: Dictionary, adef: Dictionary, n: int) -> void:
	var durs: Array = []
	var wins := 0
	for i in range(n):
		var s := Sim.new(pdef, adef, 5000 + i)
		var steps := _play(s, "expert")
		durs.append(float(steps) * DT)
		if s.won:
			wins += 1
	durs.sort()
	print("%-12s vs %-12s  win %5.1f%%  dur med %5.1fs" % [
		pdef["id"], adef["id"], 100.0 * float(wins) / n, durs[int(durs.size() / 2.0)],
	])


func _play(s, policy: String) -> int:
	var steps := 0
	_hist.clear()
	while not s.over and steps < MAX_STEPS:
		var inp: Dictionary
		match policy:
			"mash_light":
				inp = _mash(s, "light")
			"mash_heavy":
				inp = _mash(s, "heavy")
			"mash_all":
				inp = _mash_all(s)
			"random":
				inp = _rand_in(s)
			"turtle":
				inp = _turtle(s)
			_:
				inp = _expert(s)
		s.step(DT, inp)
		steps += 1
	return steps


func _gap(s) -> float:
	return absf(s.a.x - s.p.x)


func _mash(s, kind: String) -> Dictionary:
	var d := _gap(s)
	var inp := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}
	if d > 1.02:
		inp["move"] = signf(s.a.x - s.p.x)
	else:
		inp[kind] = true
	return inp


func _mash_all(s) -> Dictionary:
	var d := _gap(s)
	var inp := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}
	if d > 1.02:
		inp["move"] = signf(s.a.x - s.p.x)
	else:
		inp["light"] = true
		inp["heavy"] = true
		inp["kick"] = true
	return inp


func _rand_in(s) -> Dictionary:
	var d := _gap(s)
	var inp := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}
	if s.rng.randf() < 0.15:
		inp["move"] = 1.0 if s.rng.randf() < 0.5 else -1.0
	if d < 1.3:
		var r: float = s.rng.randf()
		if r < 0.45:
			inp["light"] = true
		elif r < 0.62:
			inp["heavy"] = true
		elif r < 0.72:
			inp["kick"] = true
	elif s.rng.randf() < 0.7:
		inp["move"] = signf(s.a.x - s.p.x)
	if s.rng.randf() < 0.25:
		inp["block"] = true
	return inp


func _turtle(s) -> Dictionary:
	var d := _gap(s)
	var inp := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}
	if s.a.state == "attack" and d <= 1.5:
		inp["block"] = true
		return inp
	if d > 1.02:
		inp["move"] = signf(s.a.x - s.p.x)
	elif s.p.cd <= 0.0:
		inp["light"] = true
	return inp


# a decent human: reads the opponent with a 0.16s reaction, blocks or
# steps out of swings, punishes recovery with the heavy, keeps spacing.
func _expert(s) -> Dictionary:
	_hist.push_back({"t": s.sim_t, "state": s.a.state, "t_into": s.a.t, "kind": s.a.kind})
	while _hist.size() > 120:
		_hist.pop_front()
	var cut: float = s.sim_t - 0.16
	var seen := {"state": "idle", "t_into": 0.0}
	for i in range(_hist.size() - 1, -1, -1):
		if float(_hist[i]["t"]) <= cut:
			seen = _hist[i]
			break
	var d := _gap(s)
	var inp := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}

	# incoming swing: block if it will reach, otherwise hold spacing
	if str(seen["state"]) == "attack" and float(seen["t_into"]) < 0.30 and d <= 1.45:
		if s.p.stam > 20.0:
			inp["block"] = true
			return inp
		inp["move"] = -1.0
		return inp
	# punish window: opponent recovering from a swing
	var opening: bool = (str(seen["state"]) == "attack" and float(seen["t_into"]) > 0.42) \
		or s.a.state == "hit" or s.a.state == "guardbreak"
	if opening:
		if d > float(Sim.ATK["heavy"]["range"]) - 0.05:
			inp["move"] = signf(s.a.x - s.p.x)
			return inp
		if s.p.stam >= float(Sim.ATK["heavy"]["stam"]) and s.p.cd <= 0.0:
			inp["heavy"] = true
		elif s.p.cd <= 0.0:
			inp["light"] = true
		return inp
	if d > 1.02:
		inp["move"] = signf(s.a.x - s.p.x)
	elif s.p.cd <= 0.0 and s.p.stam >= 6.0:
		if s.a.state == "block":
			if s.p.stam >= float(Sim.ATK["heavy"]["stam"]):
				inp["heavy"] = true
			else:
				inp["kick"] = true
		else:
			inp["light"] = true
	return inp
