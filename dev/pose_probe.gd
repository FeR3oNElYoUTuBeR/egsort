extends SceneTree
func _init() -> void:
	var sc: PackedScene = load("res://assets/fight/clips/Punching.glb")
	var inst: Node = sc.instantiate()
	root.add_child(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
	var names := ap.get_animation_list()
	print("ANIMS ", names)
	var an: String = names[0]
	ap.play(an)
	var hl := -1; var hr := -1; var hd := -1
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		if bn.ends_with("LeftHand"): hl = i
		if bn.ends_with("RightHand"): hr = i
		if bn.ends_with("Head"): hd = i
	var t := 0.0
	while t <= 1.05:
		ap.seek(t, true)
		await process_frame
		var pl: Vector3 = sk.get_bone_global_pose(hl).origin
		var pr: Vector3 = sk.get_bone_global_pose(hr).origin
		var ph: Vector3 = sk.get_bone_global_pose(hd).origin
		print("T ", "%.2f" % t, " Lh=", "%.2f" % pl.y, " Lz=", "%.2f" % pl.z, " Rh=", "%.2f" % pr.y, " Rz=", "%.2f" % pr.z, " Head=", "%.2f" % ph.y)
		t += 0.05
	quit()
