extends SceneTree

func _init() -> void:
	for path in ["res://assets/gobkit/FrontlineRifleman.glb", "res://assets/gobkit/CleaverButcher.glb", "res://assets/gobkit/StitchedBrute.glb"]:
		var n: Node3D = (load(path) as PackedScene).instantiate()
		get_root().add_child(n)
		n.scale = Vector3.ONE
		n.force_update_transform()
		var sk := _skeleton(n)
		var bh := 0.0
		var sc := 1.0
		if sk != null:
			var box := AABB(sk.global_transform.origin, Vector3.ZERO)
			for i in range(sk.get_bone_count()):
				box = box.expand(sk.global_transform * sk.get_bone_global_pose(i).origin)
			bh = box.size.y
			sc = sk.global_transform.basis.get_scale().y
		var mb := AABB()
		var first := true
		for m in _meshes(n):
			var mi: MeshInstance3D = m
			mi.force_update_transform()
			var b: AABB = mi.global_transform * mi.get_aabb()
			mb = b if first else mb.merge(b)
			first = false
		print(path.get_file(), " bones_h=", bh, " skel_scale=", sc, " mesh_aabb_h=", mb.size.y, " node_scale=", n.scale)
		n.queue_free()
	quit()

func _skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _skeleton(c)
		if r != null:
			return r
	return null

func _meshes(n: Node, out: Array = []) -> Array:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)
	return out
