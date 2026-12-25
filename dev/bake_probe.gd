extends SceneTree
var paths := ["res://assets/fight/Knight.glb", "res://assets/crowd/crowd_spectator_man_blue_tshirt.glb"]
var i := 0
var root_node: Node3D
var frames := 0
func _init() -> void:
	root_node = Node3D.new()
	get_root().add_child(root_node)
	_load(i)
func _load(k: int) -> void:
	for c in root_node.get_children():
		c.queue_free()
	var scn: PackedScene = load(paths[k])
	var n: Node3D = scn.instantiate()
	root_node.add_child(n)
	print("== ", paths[k])
	var mi := _find_mesh(n)
	var ap := _find_ap(n)
	if ap != null:
		var names: Array = ap.get_animation_list()
		print("anims: ", names.slice(0, 8), " n=", names.size())
		if names.size() > 0:
			ap.play(names[0])
			ap.seek(0.3, true)
	if mi != null:
		print("mesh node: ", mi.name, " mesh=", mi.mesh, " aabb=", mi.mesh.get_aabb() if mi.mesh else null)
		frames = 0
	else:
		print("no MeshInstance3D")
		_next()
func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_ap(c)
		if r != null:
			return r
	return null
func _next() -> void:
	i += 1
	if i < paths.size():
		_load(i)
	else:
		quit()
func _process(_d: float) -> bool:
	if root_node.get_child_count() > 0:
		frames += 1
		if frames == 6:
			var mi := _find_mesh(root_node)
			if mi != null:
				var baked: ArrayMesh = mi.bake_mesh_from_current_skeleton_pose()
				print("baked surfaces=", baked.get_surface_count(), " aabb=", baked.get_aabb())
			_next()
	return false
