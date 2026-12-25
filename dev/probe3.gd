extends SceneTree
func _init():
	var r = load("res://run/run.tscn").instantiate()
	get_root().add_child(r)
	for i in range(4): await process_frame
	for pair in [["soldier", r.soldiers[0]], ["zombie", r.horde[0]["node"]]]:
		var n: Node3D = pair[1]
		var sk: Skeleton3D = null
		var st := [n]
		while st.size() > 0:
			var c = st.pop_back()
			if c is Skeleton3D: sk = c
			for k in c.get_children(): st.append(k)
		if sk != null:
			var box := AABB(sk.global_transform.origin, Vector3.ZERO)
			for i in range(sk.get_bone_count()):
				box = box.expand(sk.global_transform * sk.get_bone_global_pose(i).origin)
			print(pair[0], " boneH=", box.size.y, " pos=", n.global_position, " scale=", n.scale.x)
		else:
			print(pair[0], " NO SKELETON scale=", n.scale.x)
	quit()
