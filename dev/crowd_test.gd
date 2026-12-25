extends SceneTree
var f
var n := 0
var pend: Array = []
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	App.lang = "ar"
	get_root().add_child(f)
	var sc: PackedScene = load("res://assets/crowd/crowd_spectator_man_blue_tshirt.glb")
	var inst: Node3D = sc.instantiate()
	print("NODES ", inst.get_child_count())
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	if ap != null:
		print("ANIMS ", ap.get_animation_list())
	inst.position = Vector3(2.30, 0, 0.0)
	pend = [inst]
	var sc2: PackedScene = load("res://assets/crowd/crowd_spectator_man_red_shirt_cap.glb")
	var i2: Node3D = sc2.instantiate()
	i2.position = Vector3(-2.30, 0, -0.2)
	pend.append(i2)
	var sc3: PackedScene = load("res://assets/crowd/crowd_spectator_old_woman_headscarf.glb")
	var i3: Node3D = sc3.instantiate()
	i3.position = Vector3(0.0, 0, -1.2)
	pend.append(i3)
	for c in inst.get_children():
		print("CHILD ", c.name, " ", c.get_class())
	var mi: MeshInstance3D = inst.find_child("MeshInstance3D", true, false)
	if mi == null:
		# find any mesh instance
		var stack := [inst]
		while stack.size() > 0:
			var nd = stack.pop_back()
			if nd is MeshInstance3D:
				mi = nd
				break
			for ch in nd.get_children():
				stack.append(ch)
	if mi != null:
		print("MESH aabb ", mi.get_aabb(), " size=", mi.get_aabb().size)
func _process(_d: float) -> bool:
	if n == 2:
		for x in pend:
			f._world.add_child(x)
	f.step(1.0 / 20.0, Vector2.ZERO, "", false)
	n += 1
	if n == 55:
		var img: Image = get_root().get_texture().get_image()
		img.save_png("/downloads/crowd_test.png")
		print("saved")
		return true
	return false
