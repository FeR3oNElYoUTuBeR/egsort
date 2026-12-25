extends SceneTree
var f
var sk: Skeleton3D
var li := -1
var ri := -1
var phase := 0
var t := 0.0
var dt := 1.0 / 60.0
var prev_p := Vector2.ZERO
var prev_f := Vector3.ZERO
var body_sum := 0.0
var foot_sum := 0.0
var samples := 0
var ymin := 1e9
var ymax := -1e9
var rows: Array = []
var kb_start := Vector2.ZERO
var kb_peak := 0.0
var guard_hits := 0
var rope_max := -9.0
var rope_back := 0.0
var turn_start := 0.0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	get_root().add_child(f)
func _process(_d: float) -> bool:
	if f == null or f._p_node == null:
		return false
	if sk == null:
		sk = f._p_node.find_child("Skeleton3D", true, false)
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).ends_with("LeftFoot"):
				li = i
			if sk.get_bone_name(i).ends_with("RightFoot"):
				ri = i
		f.intro = 0.0
		f.a_cd = 99.0
		return false
	if phase == 0:
		if t == 0.0:
			f.a_x = 6.0; f.a_z = 0.0; f.a_state = "idle"; f.a_cd = 99.0
			f.p_x = 0.0; f.p_z = 0.0
			prev_p = Vector2(f.p_x, f.p_z)
			prev_f = sk.global_transform * sk.get_bone_global_pose(li).origin
		f.step(dt, Vector2(1, 0), "", false)
		t += dt
		var fp: Vector3 = sk.global_transform * sk.get_bone_global_pose(li).origin
		var body := Vector2(f.p_x, f.p_z)
		var bd := (body - prev_p).length() / dt
		# world velocity of the foot along the walking axis (+x here): a planted
		# foot holds still in the world, so this should read close to zero
		var fz: float = (fp.x - prev_f.x) / dt
		ymin = minf(ymin, fp.y); ymax = maxf(ymax, fp.y)
		rows.append([fp.y, bd, fz])
		prev_p = body
		prev_f = fp
		if t > 3.0:
			var thr: float = ymin + (ymax - ymin) * 0.18
			var bsum := 0.0
			var fsum := 0.0
			var n := 0
			var allb := 0.0
			var alln := 0
			for r in rows:
				allb += float(r[1])
				alln += 1
				if float(r[0]) < thr:
					bsum += float(r[1])
					fsum += -float(r[2])
					n += 1
			print("SLIP planted frames=", n, " body_v=", bsum / maxf(n, 1), " foot_world_v=", fsum / maxf(n, 1),
				" slip_frac=", (fsum / maxf(n, 1)) / maxf(bsum / maxf(n, 1), 0.001),
				" mean_body_v=", allb / maxf(alln, 1))
			print("WALK p_speed=", f.p_speed, " clip_scale=", f._p_anim.speed_scale)
			phase = 1; t = 0.0
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = 0.62
			f.a_state = "idle"; f.a_block = false; f.a_hp = 100.0; f.a_cd = 99.0
			f.p_atk = "elbow"; f.p_state = "attack"; f.p_t = 0.0; f.p_hit_done = false; f.p_cd = 1.0
			kb_start = Vector2(f.a_x, f.a_z)
		return false
	if phase == 1:
		f.step(dt, Vector2.ZERO, "", false); t += dt
		kb_peak = maxf(kb_peak, Vector2(f.a_x, f.a_z).distance_to(kb_start))
		if t > 1.2:
			print("KB elbow moved=", kb_peak, " hp=", f.a_hp)
			phase = 2; t = 0.0; kb_peak = 0.0
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = 0.62
			f.a_state = "idle"; f.a_block = false; f.a_hp = 100.0
			f.p_atk = "jab"; f.p_state = "attack"; f.p_t = 0.0; f.p_hit_done = false; f.p_cd = 1.0
			kb_start = Vector2(f.a_x, f.a_z)
		return false
	if phase == 2:
		f.step(dt, Vector2.ZERO, "", false); t += dt
		kb_peak = maxf(kb_peak, Vector2(f.a_x, f.a_z).distance_to(kb_start))
		if t > 1.0:
			print("KB jab moved=", kb_peak)
			phase = 3; t = 0.0
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = 2.5
			f.a_state = "idle"; f.a_hp = 100.0; f.a_cd = 99.0
			f.p_atk = "elbow"; f.p_state = "attack"; f.p_t = 0.0; f.p_hit_done = false; f.p_cd = 0.0
		return false
	if phase == 3:
		f.step(dt, Vector2.ZERO, "", false); t += dt
		if f.p_whiff > 0.0 and t < 0.1:
			print("WHIFF elbow locked: whiff=", f.p_whiff, " cd=", f.p_cd, " at t=", t)
		if t > 1.2:
			print("WHIFF elbow cleared after ", 0.62 + 0.26, "s nominal; now whiff=", f.p_whiff, " cd=", f.p_cd)
			phase = 4; t = 0.0
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = 0.62
			f.a_guard = f.GUARD_MAX; f.a_state = "block"; f.a_block = true; f.a_hp = 100.0; f.a_cd = 99.0
		return false
	if phase == 4:
		if t == 0.0:
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = 0.62
			f.a_guard = f.GUARD_MAX; f.a_state = "block"; f.a_block = true; f.a_hp = 100.0; f.a_cd = 99.0
			f.p_atk = "hook"; f.p_state = "attack"; f.p_t = 0.0; f.p_hit_done = false; f.p_cd = 1.0
			f.p_kb = Vector2.ZERO
		var g0: float = f.a_guard
		f.step(dt, Vector2.ZERO, "", false); t += dt
		if f.a_guard < g0 - 1.0 and guard_hits == 0:
			guard_hits = 1
			print("GUARD one blocked hook costs ", g0 - f.a_guard, " of ", f.GUARD_MAX,
				" and pushes the blocker ", 0.62 - (f.a_z - 0.0), " back; hp=", f.a_hp)
		if t > 1.0:
			# now break it: guard already low, one more blocked elbow
			f.a_guard = 12.0
			f.a_state = "block"; f.a_block = true; f.a_hp = 100.0; f.a_cd = 99.0
			f.p_atk = "elbow"; f.p_state = "attack"; f.p_t = 0.0; f.p_hit_done = false; f.p_cd = 1.0
			phase = 8; t = 0.0
		return false
	if phase == 8:
		f.step(dt, Vector2.ZERO, "", false); t += dt
		if t > 0.7:
			print("GUARD break: state=", f.a_state, " block=", f.a_block, " guard=", f.a_guard, " stun=", f.a_stun_len)
			phase = 5; t = 0.0
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = 1.0; f.a_state = "idle"; f.a_cd = 99.0
		return false
	if phase == 5:
		t += dt
		f.step(dt, Vector2(1, 0), "", false)
		rope_max = maxf(rope_max, f.p_x)
		if rope_max > f.RING_X - 0.02 and f.p_x < rope_max - 0.03:
			print("ROPE reached x=", rope_max, " bounced back to ", f.p_x, " at ", t, "s; rope_hits=", f.rope_hits)
			phase = 6; t = 0.0
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = 1.0; f.a_state = "idle"; f.a_cd = 99.0
			turn_start = f.p_face_cur
			f.a_z = -1.0
		elif t > 10.0:
			print("ROPE not reached: x=", f.p_x, " max=", rope_max)
			phase = 6; t = 0.0
			f.p_x = 0.0; f.p_z = 0.0; f.a_x = 0.0; f.a_z = -1.0; f.a_state = "idle"; f.a_cd = 99.0
			turn_start = f.p_face_cur
		return false
	if phase == 6:
		f.step(dt, Vector2.ZERO, "", false); t += dt
		var want: float = atan2(f.a_x - f.p_x, f.a_z - f.p_z)
		if absf(wrapf(want - f.p_face_cur, -PI, PI)) < 0.05:
			print("TURN 180 deg took ", t, "s (start ", turn_start, " -> ", f.p_face_cur, ")")
			phase = 7
			return true
		if t > 3.0:
			print("TURN not settled: err=", wrapf(want - f.p_face_cur, -PI, PI))
			phase = 7
			return true
		return false
	return true
