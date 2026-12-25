extends SceneTree
var paths := ["res://assets/cmp/gob_squad.glb","res://assets/cmp/quat_squad.glb","res://assets/cmp/kay_squad.glb"]
var i := 0
var holder: Node3D
var frames := 0
var scl := 1.0
func _init() -> void:
	holder = Node3D.new()
	get_root().add_child(holder)
	_load(0)
func _load(k: int) -> void:
	for c in holder.get_children():
		c.queue_free()
	var scn: PackedScene = load(paths[k])
	var inst: Node3D = scn.instantiate()
	holder.add_child(inst)
	frames = 0
func _process(_d: float) -> bool:
	frames += 1
	if frames != 3:
		return false
	var inst: Node3D = holder.get_child(holder.get_child_count() - 1)
	var sk := _skeleton(inst)
	var lo := 1e9
	var hi := -1e9
	if sk != null:
		for b in range(sk.get_bone_count()):
			var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(b).origin
			lo = minf(lo, p.y); hi = maxf(hi, p.y)
	print(paths[i], " bones_lo=", lo, " bones_hi=", hi, " span=", hi - lo, " root_scale=", inst.scale, " sk_scale=", (sk.global_transform.basis.get_scale() if sk else Vector3.ZERO))
	i += 1
	if i >= paths.size():
		quit()
	else:
		_load(i)
	return false
func _skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _skeleton(c)
		if r != null:
			return r
	return null
