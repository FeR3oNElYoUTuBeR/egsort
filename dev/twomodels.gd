extends SceneTree
const STEP := 1.0 / 60.0
func _desc(n: Node) -> String:
	var names: Array = []
	var tris := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if not m.visible:
			continue
		names.append(String(m.name))
		if m.mesh != null:
			for si in range(m.mesh.get_surface_count()):
				tris += int(m.mesh.surface_get_array_index_len(si) / 3)
	return "%s [%s] %d tris scale %.3f" % [String(n.name), ", ".join(names), tris, n.scale.x]
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	var t := 0.0
	while t < 10.0:
		run._step(STEP)
		t += STEP
	print("squad model: ", run.squad_model)
	print("enemy model: ", run.enemy_model)
	print("distinct:    ", run.squad_model != run.enemy_model)
	print("squad soldier: ", _desc(run.soldiers[0]))
	print("horde enemy:   ", _desc(run.horde[0]["node"]))
	var a: PackedScene = load(run.squad_model)
	var b: PackedScene = load(run.enemy_model)
	print("two scenes load independently: ", a != b, "  paths: ", a.resource_path, " | ", b.resource_path)
	quit()
