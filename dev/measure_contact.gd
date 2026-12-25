extends SceneTree
var f
var n := 0
var ran := false
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	get_root().add_child(f)
	f.set_process(false)
func _process(_d: float) -> bool:
	n += 1
	if n < 3:
		return false
	if ran:
		return true
	ran = true
	var skp: Skeleton3D = f._p_node.find_child("Skeleton3D", true, false)
	var ska: Skeleton3D = f._a_node.find_child("Skeleton3D", true, false)
	if skp == null or ska == null:
		print("NO SKELETON")
		return true
	var ir: int = skp.find_bone("mixamorig_RightHand")
	var il: int = skp.find_bone("mixamorig_LeftHand")
	var ic: int = ska.find_bone("mixamorig_Spine2")
	var ih: int = ska.find_bone("mixamorig_Head")
	var hips: int = ska.find_bone("mixamorig_Hips")
	print("BONES handR=", ir, " handL=", il, " chest=", ic, " head=", ih, " hips=", hips, " count=", skp.get_bone_count())
	var atks := {"jab": 0.154, "hook": 0.291, "elbow": 0.379}
	for gap in [0.92, 1.05, 1.20, 1.40]:
		for atk in atks.keys():
			f.reset_fight()
			f.p_x = 0.0
			f.a_x = gap
			f._sync_models()
			f._play_p(atk, false, float(f.ATTACKS[atk]["speed"]))
			f._p_anim.seek(float(atks[atk]), true)
			skp.force_update_all_bone_transforms()
			ska.force_update_all_bone_transforms()
			var hr: Vector3 = skp.global_transform * skp.get_bone_global_pose(ir).origin
			var hl: Vector3 = skp.global_transform * skp.get_bone_global_pose(il).origin
			var chest: Vector3 = ska.global_transform * ska.get_bone_global_pose(ic).origin
			var head: Vector3 = ska.global_transform * ska.get_bone_global_pose(ih).origin
			var hipsp: Vector3 = ska.global_transform * ska.get_bone_global_pose(hips).origin
			var use_r: bool = hr.distance_to(chest) <= hl.distance_to(chest)
			var hand: Vector3 = hr if use_r else hl
			print("MEAS atk=%s gap=%.2f hand=%s fist_chest=%.3f fist_head=%.3f fist_hip=%.3f handpos=(%.2f,%.2f,%.2f) chest=(%.2f,%.2f,%.2f) hipX=%.2f" % [
				atk, gap, ("R" if use_r else "L"), hand.distance_to(chest), hand.distance_to(head), hand.distance_to(hipsp),
				hand.x, hand.y, hand.z, chest.x, chest.y, chest.z, hipsp.x])
	return true
