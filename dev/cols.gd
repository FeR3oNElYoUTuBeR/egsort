extends SceneTree
func _init():
	var scn: PackedScene = load("res://assets/new/Character_Soldier.gltf")
	var n: Node = scn.instantiate()
	var stack := [n]
	while stack.size() > 0:
		var c: Node = stack.pop_back()
		for ch in c.get_children():
			stack.append(ch)
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var mi: MeshInstance3D = c
			for i in range(mi.mesh.get_surface_count()):
				var m: Material = mi.get_active_material(i)
				if m is StandardMaterial3D:
					var s2: StandardMaterial3D = m
					print(mi.name, " surf", i, " name=", s2.resource_name, " col=", s2.albedo_color)
				else:
					print(mi.name, " surf", i, " other=", m)
	quit()
