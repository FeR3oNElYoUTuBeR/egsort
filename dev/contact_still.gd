extends SceneTree
var f
var n := 0
var done := false
var atk := "jab"
func _init():
	atk = OS.get_environment("PROBE_ATK")
	if atk == "":
		atk = "jab"
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.theme = UI.build_theme()
	get_root().add_child(f)
	f.set_process(false)
func _process(_d: float) -> bool:
	n += 1
	if n < 3:
		return false
	if not done:
		done = true
		var A: Dictionary = f.ATTACKS[atk]
		var gate: float = f.RANGE + float(A["reach"])
		var tc: float = float(A["startup"])
		f.reset_fight()
		f.p_x = 0.0
		f.a_x = gate
		f.p_lunge = float(A["lunge"]) * sin(PI * clampf(tc / float(A["total"]), 0.0, 1.0))
		f.a_lunge = 0.0
		f._sync_models()
		f._play_p(atk, false, float(A["speed"]))
		f._p_anim.seek(tc * float(A["speed"]), true)
		var skp: Skeleton3D = f._p_node.find_child("Skeleton3D", true, false)
		var ska: Skeleton3D = f._a_node.find_child("Skeleton3D", true, false)
		skp.force_update_all_bone_transforms()
		ska.force_update_all_bone_transforms()
		var ir: int = skp.find_bone("mixamorig_RightHand")
		var il: int = skp.find_bone("mixamorig_LeftHand")
		var ic: int = ska.find_bone("mixamorig_Spine2")
		var hr: Vector3 = skp.global_transform * skp.get_bone_global_pose(ir).origin
		var hl: Vector3 = skp.global_transform * skp.get_bone_global_pose(il).origin
		var chest: Vector3 = ska.global_transform * ska.get_bone_global_pose(ic).origin
		var use_r: bool = hr.distance_to(chest) <= hl.distance_to(chest)
		var hand: Vector3 = hr if use_r else hl
		var pn: Vector3 = f._p_node.global_position
		var an: Vector3 = f._a_node.global_position
		var sep: float = absf(an.x - pn.x)
		var fist_to_node: float = absf(hand.x - an.x)
		print("STILL atk=%s gate=%.2f sep_after_lunge=%.3f fist_to_centre=%.3f fist_to_surface=%.3f fist_chest=%.3f hand=%s" % [
			atk, gate, sep, fist_to_node, fist_to_node - f.BODY_R, hand.distance_to(chest), ("R" if use_r else "L")])
		return false
	if n >= 8:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/contact_%s.png" % atk)
		print("saved contact_", atk)
		return true
	return false
