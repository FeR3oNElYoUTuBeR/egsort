extends SceneTree
func _init() -> void:
	for c in ["Punching","Right_Hook","Elbow_Punching","Zombie_Punching"]:
		var sc: PackedScene = load("res://assets/fight/clips/" + c + ".glb")
		var inst: Node = sc.instantiate()
		root.add_child(inst)
		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
		var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
		var an: String = ap.get_animation_list()[0]
		ap.play(an)
		var hl := -1; var hr := -1; var hd := -1
		for i in sk.get_bone_count():
			var bn := sk.get_bone_name(i)
			if bn.ends_with("LeftHand"): hl = i
			if bn.ends_with("RightHand"): hr = i
			if bn.ends_with("Head"): hd = i
		for t in [0.0, 0.1, 0.2, 0.3, 0.5]:
			ap.seek(t, true)
			await process_frame
			var pl: Vector3 = sk.get_bone_global_pose(hl).origin
			var pr: Vector3 = sk.get_bone_global_pose(hr).origin
			var ph: Vector3 = sk.get_bone_global_pose(hd).origin
			print("C ", c, " t=", "%.1f" % t, " L=", "%.0f/%.0f" % [pl.y, pl.z], " R=", "%.0f/%.0f" % [pr.y, pr.z], " head=", "%.0f/%.0f" % [ph.y, ph.z])
		inst.queue_free()
	quit()
