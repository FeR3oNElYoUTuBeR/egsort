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
	var ska: Skeleton3D = f._a_node.find_child("Skeleton3D", true, false)
	var ir: int = skp.find_bone("mixamorig_RightHand")
	var il: int = skp.find_bone("mixamorig_LeftHand")
	var ic: int = ska.find_bone("mixamorig_Spine2")
	var ih: int = ska.find_bone("mixamorig_Head")
	for atk in ["jab", "hook", "elbow"]:
		var OLD := {"jab": {"startup": 0.11, "reach": 0.00, "lunge": 0.10, "speed": 2.60, "total": 0.42}, "hook": {"startup": 0.19, "reach": 0.05, "lunge": 0.13, "speed": 2.30, "total": 0.52}, "elbow": {"startup": 0.26, "reach": -0.02, "lunge": 0.06, "speed": 2.90, "total": 0.62}}
		var A: Dictionary = OLD[atk]
		var gate: float = f.RANGE + float(A["reach"])
		var tc: float = float(A["startup"])
		f.reset_fight()
		f.p_x = 0.0
		f.a_x = gate
		f.p_lunge = float(A["lunge"]) * sin(PI * clampf(tc / float(A["total"]), 0.0, 1.0))
		f._sync_models()
		f._play_p(atk, false, float(A["speed"]))
		f._p_anim.seek(tc * float(A["speed"]), true)
		skp.force_update_all_bone_transforms()
		ska.force_update_all_bone_transforms()
		var hr: Vector3 = skp.global_transform * skp.get_bone_global_pose(ir).origin
		var hl: Vector3 = skp.global_transform * skp.get_bone_global_pose(il).origin
		var chest: Vector3 = ska.global_transform * ska.get_bone_global_pose(ic).origin
		var head: Vector3 = ska.global_transform * ska.get_bone_global_pose(ih).origin
		var use_r: bool = hr.distance_to(chest) <= hl.distance_to(chest)
		var hand: Vector3 = hr if use_r else hl
		print("BEFORE atk=%s gate=%.2f tc=%.3f hand=%s fist_chest=%.3f fist_head=%.3f handX=%.2f chestX=%.2f surfGap=%.3f" % [
			atk, gate, tc, ("R" if use_r else "L"), hand.distance_to(chest), hand.distance_to(head), hand.x, chest.x, absf(chest.x - hand.x) - 0.20])
	return true
