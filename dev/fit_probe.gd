extends SceneTree
func _init():
	for p in ["res://assets/gobkit/FrontlineRifleman.glb","res://assets/gobkit/StitchedBrute.glb","res://assets/gobkit/TombMummy.glb","res://assets/gobkit/WerewolfCaptain.glb"]:
		var n: Node3D = load(p).instantiate()
		get_root().add_child(n)
		n.force_update_transform()
		var inv := n.global_transform.affine_inverse()
		var first := true
		var box := AABB()
		var cnt := 0
		var stack := [n]
		while stack.size() > 0:
			var cur = stack.pop_back()
			if cur is MeshInstance3D:
				var mi: MeshInstance3D = cur
				mi.force_update_transform()
				var b: AABB = (inv * mi.global_transform) * mi.get_aabb()
				box = b if first else box.merge(b)
				first = false
				cnt += 1
			for c in cur.get_children():
				stack.append(c)
		print(p.get_file(), " meshes=", cnt, " local_box=", box.size, " gscale=", n.scale)
		n.queue_free()
	quit()
