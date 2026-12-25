extends SceneTree
func _init() -> void:
	for p in ["res://assets/new/Character_Soldier.gltf", "res://assets/new/OrcLegionary.glb", "res://assets/new/OrcWarbandChampion.glb"]:
		var scn: PackedScene = load(p)
		var n: Node3D = scn.instantiate()
		get_root().add_child(n)
		print("== ", p)
		var ap := n.find_child("AnimationPlayer", true, false)
		if ap != null:
			print("clips: ", ap.get_animation_list())
		_dump(n, 0)
		n.queue_free()
	quit()
func _dump(n: Node, depth: int) -> void:
	if n is MeshInstance3D or n is Skeleton3D or n is BoneAttachment3D:
		print("  ".repeat(depth), n.name, " ", n.get_class())
	for c in n.get_children():
		_dump(c, depth + 1)
