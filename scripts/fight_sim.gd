extends RefCounted

# ==============================================================
#  VORTX - fight simulation (pure logic, no rendering).
#  Both fighters run the same state machine; the opponent is
#  driven by an AI controller that blocks, dodges, punishes
#  whiffs and mixes light / kick / heavy attacks.
#  fight.gd renders this; balance_test.gd measures it.
# ==============================================================

const FIGHT_TIME := 60.0
const LANE := 1.70
const MIN_GAP := 0.58
const WALK := 1.55
const WALK_BACK := 1.10

# attack windows in seconds
const ATK := {
	"light": {
		"startup": 0.11, "active": 0.08, "recovery": 0.34, "whiff": 0.26,
		"dmg": 3.4, "push": 0.16, "stun": 0.24, "range": 1.10,
		"stam": 5.0, "lunge": 0.40, "stam_block": 5.0, "clip": "Unarmed_Melee_Attack_Punch_A",
	},
	"kick": {
		"startup": 0.17, "active": 0.09, "recovery": 0.34, "whiff": 0.28,
		"dmg": 5.6, "push": 0.32, "stun": 0.30, "range": 1.26,
		"stam": 10.0, "lunge": 0.55, "stam_block": 9.0, "clip": "Unarmed_Melee_Attack_Kick",
	},
	"heavy": {
		"startup": 0.30, "active": 0.10, "recovery": 0.42, "whiff": 0.38,
		"dmg": 12.0, "push": 0.44, "stun": 0.42, "range": 1.24,
		"stam": 17.0, "lunge": 0.85, "stam_block": 34.0, "clip": "2H_Melee_Attack_Slice",
	},
}

const BLOCK_CHIP := 0.30          # damage that still gets through a block
const BLOCK_DRAIN := 4.5          # stamina per second while holding block
const STAM_REGEN := 18.0          # stamina per second when free
const STAM_REGEN_DELAY := 0.15
const GUARD_BREAK_TIME := 0.85
const DODGE_TIME := 0.34
const DODGE_IFRAME := 0.26
const DODGE_SPEED := 3.1
const DODGE_CD := 0.95

# five CC0 KayKit characters. stats scale the shared move set.
const ROSTER := [
	{
		"id": "aegis", "glb": "Knight", "name_key": "fighter_p", "role_key": "role_balanced",
		"hp": 124.0, "dmg": 1.00, "speed": 1.00, "stam": 110.0, "col": "d9b45a",
	},
	{
		"id": "brakka", "glb": "Barbarian", "name_key": "fighter_a", "role_key": "role_bruiser",
		"hp": 144.0, "dmg": 1.14, "speed": 0.90, "stam": 92.0, "col": "e0642f",
	},
	{
		"id": "kessa", "glb": "Mage", "name_key": "fighter_mage", "role_key": "role_zoning",
		"hp": 122.0, "dmg": 1.10, "speed": 0.97, "stam": 96.0, "col": "8a6fe8",
	},
	{
		"id": "vex", "glb": "Rogue", "name_key": "fighter_rogue", "role_key": "role_rush",
		"hp": 130.0, "dmg": 0.90, "speed": 1.18, "stam": 118.0, "col": "3fc0a8",
	},
	{
		"id": "shade", "glb": "Rogue_Hooded", "name_key": "fighter_hooded", "role_key": "role_counter",
		"hp": 124.0, "dmg": 0.96, "speed": 1.12, "stam": 104.0, "col": "b06fe0",
	},
]


class Fighter:
	var id := ""
	var name_key := ""
	var hp := 100.0
	var hp_max := 100.0
	var x := 0.0
	var facing := 1.0
	var state := "idle"          # idle | walk | attack | hit | block | dodge | guardbreak | dead
	var t := 0.0
	var cd := 0.0
	var stam := 100.0
	var stam_max := 100.0
	var kind := ""
	var hit_done := false
	var whiffed := false
	var stun_t := 0.0
	var dead_t := 0.0
	var dodge_cd := 0.0
	var regen_delay := 0.0
	var dmg_mult := 1.0
	var speed_mult := 1.0
	var stam_mult := 1.0
	# per-fight counters
	var hits := 0
	var heavies := 0
	var blocked := 0
	var whiffs := 0
	var dodges := 0
	var dmg_dealt := 0.0

	func frac() -> float:
		return clampf(hp / hp_max, 0.0, 1.0)

	func stam_frac() -> float:
		return clampf(stam / stam_max, 0.0, 1.0)

	func reset(x0: float) -> void:
		hp = hp_max
		x = x0
		state = "idle"
		t = 0.0
		cd = 0.0
		stam = stam_max
		kind = ""
		hit_done = false
		whiffed = false
		stun_t = 0.0
		dead_t = 0.0
		dodge_cd = 0.0
		regen_delay = 0.0


var p: Fighter
var a: Fighter
var timer := FIGHT_TIME
var over := false
var won := false
var end_reason := ""
var sim_t := 0.0
var events: Array = []
var combo := 0
var combo_t := 0.0
var best_combo := 0

var rng := RandomNumberGenerator.new()

# AI tuning (set by fight.gd per difficulty)
var ai_react := 0.14
var ai_block_p := 0.55
var ai_dodge_p := 0.12
var ai_heavy_p := 0.22
var ai_kick_p := 0.20
var ai_aggr := 1.0

var _ai_think := 0.0
var _ai_guard := 0.0
var _ai_counter := 0.0
var _ai_pause := 0.0
var _ai_move := 0.0
var _ai_want := ""
var _ai_press := 0.0
var _p_atk_t := -99.0
var _obs: Array = []
var dbg := {}
var last_ai := {}
func dbg_branch(k: String) -> void:
	dbg[k] = int(dbg.get(k, 0)) + 1


func _init(p_def: Dictionary = {}, a_def: Dictionary = {}, seed_val: int = 0) -> void:
	rng.seed = seed_val
	p = _make(p_def if not p_def.is_empty() else ROSTER[0], -1.0)
	a = _make(a_def if not a_def.is_empty() else ROSTER[1], 1.0)


func _make(d: Dictionary, x0: float) -> Fighter:
	var f := Fighter.new()
	f.id = str(d.get("id", "aegis"))
	f.name_key = str(d.get("name_key", "fighter_p"))
	f.hp_max = float(d.get("hp", 100.0))
	f.stam_max = float(d.get("stam", 110.0))
	f.dmg_mult = float(d.get("dmg", 1.0))
	f.speed_mult = float(d.get("speed", 1.0))
	f.reset(x0)
	f.facing = 1.0 if x0 < 0.0 else -1.0
	return f


func reset_fight() -> void:
	p.reset(-1.0)
	a.reset(1.0)
	p.facing = 1.0
	a.facing = -1.0
	timer = FIGHT_TIME
	over = false
	won = false
	end_reason = ""
	sim_t = 0.0
	events.clear()
	combo = 0
	combo_t = 0.0
	best_combo = 0
	_ai_think = 0.0
	_ai_guard = 0.0
	_ai_counter = 0.0
	_ai_pause = 0.0
	_ai_move = 0.0
	_ai_want = ""
	_ai_press = 0.0
	_p_atk_t = -99.0
	_obs.clear()


# ---------------- main step ----------------
# inp: {move: float, light: bool, heavy: bool, kick: bool, block: bool}
func step(dt: float, inp: Dictionary) -> void:
	if over:
		_tick_over(dt)
		return
	sim_t += dt
	timer = maxf(0.0, timer - dt)

	if p.state == "attack" and p.t <= dt * 1.5:
		_p_atk_t = sim_t
	_obs.push_back({"t": sim_t, "state": p.state, "kind": p.kind, "atk_t": p.t, "x": p.x})
	while _obs.size() > 240:
		_obs.pop_front()

	_update(p, a, inp, dt)
	var ai_in := _ai_input(dt)
	last_ai = ai_in
	_update(a, p, ai_in, dt)

	# keep them on the lane, apart, and facing each other
	p.x = clampf(p.x, -LANE, LANE)
	a.x = clampf(a.x, -LANE, LANE)
	if absf(a.x - p.x) < MIN_GAP:
		var mid := (a.x + p.x) * 0.5
		var s := 1.0 if a.x >= p.x else -1.0
		a.x = mid + s * MIN_GAP * 0.5
		p.x = mid - s * MIN_GAP * 0.5
	if p.state != "dead" and a.state != "dead":
		p.facing = 1.0 if a.x >= p.x else -1.0
		a.facing = -p.facing

	if combo_t > 0.0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 0

	if p.hp <= 0.0 and p.state != "dead":
		p.state = "dead"
		p.dead_t = 0.0
		_end(false, "ko")
	elif a.hp <= 0.0 and a.state != "dead":
		a.state = "dead"
		a.dead_t = 0.0
		_end(true, "ko")
	elif timer <= 0.0:
		if p.frac() == a.frac():
			_end(false, "draw")
		else:
			_end(p.frac() > a.frac(), "time")


func _tick_over(dt: float) -> void:
	p.dead_t += dt if p.state == "dead" else 0.0
	a.dead_t += dt if a.state == "dead" else 0.0


func _end(win: bool, reason: String) -> void:
	over = true
	won = win
	end_reason = reason
	_ev({"k": "end", "win": win, "reason": reason})


# ---------------- one fighter ----------------
func _update(f: Fighter, other: Fighter, inp: Dictionary, dt: float) -> void:
	f.cd = maxf(0.0, f.cd - dt)
	f.dodge_cd = maxf(0.0, f.dodge_cd - dt)
	var move := float(inp.get("move", 0.0))
	var want_block := bool(inp.get("block", false))
	var want_atk := ""
	if bool(inp.get("heavy", false)):
		want_atk = "heavy"
	elif bool(inp.get("kick", false)):
		want_atk = "kick"
	elif bool(inp.get("light", false)):
		want_atk = "light"

	match f.state:
		"attack":
			var ad: Dictionary = ATK[f.kind]
			var s: float = ad["startup"]
			var e: float = s + ad["active"]
			var was := f.t
			f.t += dt
			# the committed step forward: spacing is real, you cannot steer mid swing
			if f.t <= s:
				f.x += f.facing * float(ad["lunge"]) * dt * f.speed_mult
			# the active window: one chance to connect, checked against the real gap
			if not f.hit_done and f.t >= s and was < s + ad["active"]:
				if _gap(f, other) <= float(ad["range"]):
					_resolve(f, other, ad)
			if f.t >= e and not f.hit_done:
				if not f.whiffed:
					f.whiffed = true
					f.whiffs += 1
					_ev({"k": "whiff", "who": _tag(f)})
			var total: float = e + float(ad["recovery"]) + (float(ad["whiff"]) if f.whiffed else 0.0)
			if f.t >= total:
				f.state = "idle"
				f.t = 0.0
				f.kind = ""
				f.whiffed = false
				if f == a:
					_ai_pause = rng.randf_range(0.12, 0.38)
		"hit":
			f.t += dt
			if f.t >= f.stun_t:
				f.state = "idle"
				f.t = 0.0
				if f == a:
					_ai_think = 0.0
		"guardbreak":
			f.t += dt
			if f.t >= GUARD_BREAK_TIME:
				f.state = "idle"
				f.t = 0.0
		"dodge":
			f.t += dt
			f.x -= f.facing * DODGE_SPEED * dt * f.speed_mult
			if f.t >= DODGE_TIME:
				f.state = "idle"
				f.t = 0.0
		"block":
			if want_block and f.stam > 0.0:
				f.stam = maxf(0.0, f.stam - BLOCK_DRAIN * dt)
				if f.stam <= 0.0:
					_guard_break(f)
			else:
				f.state = "idle"
				f.t = 0.0
				f.regen_delay = STAM_REGEN_DELAY
		"dead":
			pass
		_:
			# free: idle / walk / start something
			if want_block and f.stam > 4.0:
				f.state = "block"
				f.t = 0.0
			elif want_atk != "" and f.cd <= 0.0 and f.stam >= float(ATK[want_atk]["stam"]):
				_start_attack(f, want_atk)
			elif absf(move) > 0.05:
				f.state = "walk"
				f.x += signf(move) * WALK * f.speed_mult * dt
			else:
				if f.state == "walk":
					f.state = "idle"
	if f.state != "block" and f.state != "attack":
		if f.regen_delay > 0.0:
			f.regen_delay = maxf(0.0, f.regen_delay - dt)
		else:
			f.stam = minf(f.stam_max, f.stam + STAM_REGEN * dt)


func _start_attack(f: Fighter, kind: String) -> void:
	var ad: Dictionary = ATK[kind]
	f.state = "attack"
	f.kind = kind
	f.t = 0.0
	f.hit_done = false
	f.whiffed = false
	f.stam = maxf(0.0, f.stam - float(ad["stam"]))
	f.cd = float(ad["startup"]) + float(ad["active"]) + float(ad["recovery"]) + 0.04
	if kind == "heavy":
		f.heavies += 1


func _gap(f: Fighter, other: Fighter) -> float:
	return absf(other.x - f.x)


func _tag(f: Fighter) -> String:
	return "p" if f == p else "a"


func _resolve(f: Fighter, other: Fighter, ad: Dictionary) -> void:
	# a dodge is real: it beats the swing even if the range check passes
	if other.state == "dodge" and other.t <= DODGE_IFRAME:
		f.hit_done = true
		f.whiffed = true
		f.whiffs += 1
		other.dodges += 1
		_ev({"k": "dodged", "who": _tag(other)})
		return
	f.hit_done = true
	var dmg: float = float(ad["dmg"]) * f.dmg_mult
	var dir := 1.0 if other.x >= f.x else -1.0
	if other.state == "block":
		var chip: float = dmg * BLOCK_CHIP
		other.hp = maxf(0.0, other.hp - chip)
		other.stam = maxf(0.0, other.stam - float(ad["stam_block"]))
		other.x += dir * float(ad["push"]) * 0.35
		f.blocked += 1
		other.blocked += 1
		if other == a:
			_ai_counter = 0.30
			_ai_guard = 0.0
		_ev({"k": "blocked", "who": _tag(other), "by": _tag(f), "dmg": chip})
		if other.stam <= 0.0:
			_guard_break(other)
		return
	dbg[("hit_into_" + str(other.state))] = int(dbg.get("hit_into_" + str(other.state), 0)) + 1
	other.hp = maxf(0.0, other.hp - dmg)
	other.state = "hit"
	other.t = 0.0
	other.stun_t = float(ad["stun"])
	other.x += dir * float(ad["push"])
	other.whiffed = false
	other.kind = ""
	f.hits += 1
	f.dmg_dealt += dmg
	if f == p:
		combo += 1
		combo_t = 1.1
		best_combo = maxi(best_combo, combo)
	_ev({"k": "hit", "who": _tag(other), "by": _tag(f), "dmg": dmg, "x": other.x, "combo": combo})


func _guard_break(f: Fighter) -> void:
	f.state = "guardbreak"
	f.t = 0.0
	f.stam = 0.0
	f.regen_delay = STAM_REGEN_DELAY
	_ev({"k": "guardbreak", "who": _tag(f)})


func _ev(e: Dictionary) -> void:
	e["t"] = sim_t
	events.push_back(e)
	if events.size() > 200:
		events.pop_front()


# ---------------- opponent AI ----------------
func _start_dodge(f: Fighter) -> void:
	f.state = "dodge"
	f.t = 0.0
	f.dodge_cd = DODGE_CD


func _ai_input(dt: float) -> Dictionary:
	var inp := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}
	if a.state in ["dead", "hit", "attack", "guardbreak", "dodge"]:
		dbg_branch(a.state)
		return inp

	var dist := _gap(a, p)
	var seen := _delayed()
	var seen_atk: bool = str(seen["state"]) == "attack"
	var seen_into: float = float(seen["t_into"])
	var seen_kind: String = str(seen["kind"])
	if not ATK.has(seen_kind):
		seen_kind = "light"
	var reach: float = float(ATK[seen_kind]["startup"]) + float(ATK[seen_kind]["active"])
	var incoming: bool = seen_atk and seen_into < reach + 0.03 and dist <= 1.60

	# A) answer a swing it just blocked, unless another one is already coming
	if _ai_counter > 0.0:
		_ai_counter -= dt
		if a.cd <= 0.0 and dist <= float(ATK["light"]["range"]):
			var deep: bool = seen_atk and seen_into > reach + 0.16
			if deep and a.stam >= float(ATK["heavy"]["stam"]) and rng.randf() < 0.55:
				inp["heavy"] = true
			else:
				inp["light"] = true
			return inp

	# B) punish a whiff, a stun or a guard break (real openings only)
	var long_rec: bool = seen_atk and seen_kind != "light" and seen_into >= reach + 0.06
	var opening: bool = long_rec or p.state == "hit" or p.state == "guardbreak"
	if opening and a.cd <= 0.0:
		if dist > float(ATK["heavy"]["range"]) - 0.05:
			inp["move"] = signf(p.x - a.x)
			return inp
		var deep2: bool = (seen_atk and seen_into > reach + 0.16) or p.state == "hit" or p.state == "guardbreak"
		if deep2 and a.stam >= float(ATK["heavy"]["stam"]) and rng.randf() < 0.55:
			inp["heavy"] = true
		else:
			inp["light"] = true
		return inp

	# C) the player is mid-string: the guard goes up at once, no hesitation
	var since_atk: float = sim_t - _p_atk_t
	if dist <= 1.45 and since_atk < 1.05 and a.dodge_cd <= 0.0 and a.stam > 20.0 and rng.randf() < ai_dodge_p:
		_start_dodge(a)
		return inp
	if dist > 1.45:
		dbg_branch("C_far")
	elif a.stam <= 16.0:
		dbg_branch("C_stam")
	elif since_atk >= 0.90:
		dbg_branch("C_quiet")
	if dist <= 1.45 and a.stam > 20.0 and since_atk < 1.05:
		dbg_branch("C_guard")
		_ai_guard = maxf(_ai_guard, 0.10)
		inp["block"] = true
		return inp

	# D) a swing is on the way: block it, slip it, or back off
	if incoming:
		if a.dodge_cd <= 0.0 and a.stam > 20.0 and rng.randf() < ai_dodge_p:
			_start_dodge(a)
			return inp
		if a.stam > 14.0 and rng.randf() < ai_block_p:
			_ai_guard = 0.28
		if _ai_guard > 0.0:
			_ai_guard -= dt
			inp["block"] = true
			return inp
		if dist < 1.15:
			inp["move"] = -a.facing
		return inp

	# E) hold the guard it committed to
	if _ai_guard > 0.0:
		_ai_guard -= dt
		inp["block"] = true
		return inp

	# F) a beat between actions
	if _ai_pause > 0.0:
		_ai_pause -= dt
		if dist > 1.05:
			inp["move"] = signf(p.x - a.x)
		return inp

	# G) turn taking: guard duty cycle in range, press between guards
	if _ai_guard <= 0.0 and _ai_press <= 0.0:
		_ai_think -= dt
		if _ai_think <= 0.0:
			_ai_think = rng.randf_range(0.18, 0.40)
			if dist <= 1.42 and a.stam > 16.0:
				if rng.randf() < 0.62:
					_ai_guard = rng.randf_range(0.28, 0.55)
				else:
					_ai_press = rng.randf_range(0.35, 0.85)
			elif dist > 1.42:
				_ai_move = signf(p.x - a.x)

	if _ai_guard > 0.0:
		dbg_branch("D_guard")
		_ai_guard -= dt
		inp["block"] = true
		return inp

	if _ai_press > 0.0:
		dbg_branch("F_press")
		_ai_press -= dt
		if dist > float(ATK["light"]["range"]) - 0.05:
			inp["move"] = signf(p.x - a.x)
			return inp
		if a.cd <= 0.0:
			var r := rng.randf()
			if r < ai_heavy_p and a.stam >= float(ATK["heavy"]["stam"]) and p.state == "block":
				inp["heavy"] = true
			elif r < ai_heavy_p + ai_kick_p and a.stam >= float(ATK["kick"]["stam"]):
				inp["kick"] = true
			else:
				inp["light"] = true
			return inp
		return inp

	dbg_branch("idle")
	if dist > 1.05:
		inp["move"] = signf(p.x - a.x)
	return inp


func _delayed() -> Dictionary:
	var cut := sim_t - ai_react
	var best := {"state": "idle", "kind": "", "t_into": 0.0}
	for i in range(_obs.size() - 1, -1, -1):
		var o: Dictionary = _obs[i]
		if float(o["t"]) <= cut:
			best = {"state": o["state"], "kind": o["kind"], "t_into": float(o.get("atk_t", 0.0))}
			break
	return best


# ---------------- helpers for the view / tests ----------------
func last_events() -> Array:
	var out := events.duplicate()
	events.clear()
	return out
