extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var scn: PackedScene = load("res://run/run.tscn")
	var r: Node = scn.instantiate()
	get_root().add_child(r)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	for i in range(5):
		await process_frame
	print("CAM ", r.cam.global_position, " look ", r.cam.rotation)
	var sr: Node3D = r.squad_root
	var lo := Vector3(999, 999, 999)
	var hi := Vector3(-999, -999, -999)
	for c in sr.get_children():
		if c is Node3D:
			var p: Vector3 = (c as Node3D).global_position
			lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
			hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
	print("SQUAD x[%.2f..%.2f] z[%.2f..%.2f] n=%d" % [lo.x, hi.x, lo.z, hi.z, sr.get_child_count()])
	var hr: Node3D = r.horde_root
	var hz := 999.0
	for c in hr.get_children():
		if c is Node3D:
			hz = minf(hz, (c as Node3D).global_position.z)
	print("HORDE front z=%.2f" % hz)
	print("FENCE front=%.2f FRONT=%.2f" % [r.FRONT, r.FRONT])
	quit()
