extends SceneTree
var f
var n := 0
var done := false
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	get_root().add_child(f)
	f.set_process(false)
func _process(_d: float) -> bool:
	n += 1
	if n < 3 or done:
		return n > 5
	done = true
	var skp: Skeleton3D = f._p_node.find_child("Skeleton3D", true, false)
	var ir: int = skp.find_bone("mixamorig_RightHand")
	var il: int = skp.find_bone("mixamorig_LeftHand")
	for atk in ["jab", "hook", "elbow"]:
		f.reset_fight()
		f.p_x = 0.0
		f.a_x = 2.0
		f._sync_models()
		var spd: float = float(f.ATTACKS[atk]["speed"])
		f._play_p(atk, false, spd)
		var a: Animation = f._p_anim.get_animation("mix/" + String(f.ATTACKS[atk]["mix"]))
		var dur: float = a.length
		var best := -99.0
		var best_t := 0.0
		var best_hand := "R"
		var samples := []
		var t := 0.0
		while t <= dur:
			f._p_anim.seek(t, true)
			skp.force_update_all_bone_transforms()
			var hr: Vector3 = skp.global_transform * skp.get_bone_global_pose(ir).origin
			var hl: Vector3 = skp.global_transform * skp.get_bone_global_pose(il).origin
			var hx: float = hr.x if hr.x > hl.x else hl.x
			if hx > best:
				best = hx
				best_t = t
				best_hand = "R" if hr.x > hl.x else "L"
			samples.append("%.2f:%.2f" % [t, hx])
			t += 0.02
		print("EXT atk=%s dur=%.2f maxfwd=%.3f at_t=%.2f hand=%s" % [atk, dur, best, best_t, best_hand])
	return true
