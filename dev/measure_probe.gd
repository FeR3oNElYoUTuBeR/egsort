extends SceneTree
var paths := ["res://assets/cmp/gob_squad.glb","res://assets/cmp/gob_enemy.glb","res://assets/cmp/quat_squad.glb","res://assets/cmp/quat_enemy.glb","res://assets/cmp/kay_squad.glb","res://assets/cmp/kay_enemy.glb"]
var i := 0
var cur: Node3D
var frames := 0
func _init() -> void:
	cur = Node3D.new()
	get_root().add_child(cur)
	_load(0)
func _load(k: int) -> void:
	for c in cur.get_children():
		c.queue_free()
	var scn: PackedScene = load(paths[k])
	cur.add_child(scn.instantiate())
	frames = 0
func _process(_d: float) -> bool:
	frames += 1
	if frames < 4:
		return false
	var n := cur.get_child(cur.get_child_count()-1)
	var box_mesh := AABB()
	var box_node := AABB()
	var first := true
	var st: Array = [n]
	while st.size() > 0:
		var c: Node = st.pop_back()
		if c is MeshInstance3D and c.mesh != null:
			var bm: AABB = c.global_transform * c.mesh.get_aabb()
			var bn: AABB = c.global_transform * c.get_aabb()
			box_mesh = bm if first else box_mesh.merge(bm)
			box_node = bn if first else box_node.merge(bn)
			first = false
		for ch in c.get_children():
			st.append(ch)
	print(paths[i], " mesh_y=", box_mesh.size.y, " node_y=", box_node.size.y)
	i += 1
	if i >= paths.size():
		quit()
	else:
		_load(i)
	return false
