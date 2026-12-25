extends SceneTree
const STEP := 1.0 / 60.0
func _init() -> void:
	_run()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var target := 4.4
	for a in args:
		if a.begins_with("t="):
			target = float(a.substr(2))
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	var t := 0.0
	var want := -1
	for a in args:
		if a.begins_with("n="):
			want = int(a.substr(2))
	while t < target:
		run._step(STEP)
		t += STEP
	if want > 0:
		while run.soldiers.size() < want:
			run._add_soldier()
		run._place_camera()
	var cam: Camera3D = run.cam
	var n: int = run.soldiers.size()
	var zmin := 999.0
	var zmax := -999.0
	for s in run.soldiers:
		var z: float = (s as Node3D).position.z
		zmin = minf(zmin, z)
		zmax = maxf(zmax, z)
	print("t=%.1f soldiers=%d squad z %.1f..%.1f" % [t, n, zmin, zmax])
	var bar: Node3D = null
	for b in run.barricades:
		if b["alive"]:
			bar = b["node"]
			break
	if bar == null:
		print("no fence"); quit(); return
	print("fence at z=%.2f top y=%.2f" % [bar.position.z, bar.position.y + 0.62])
	var grow: float = clampf(float(n - 6) / 54.0, 0.0, 1.0)
	var ez: float = 10.2 + 3.0 * grow
	print("grow=%.2f eye z=%.1f" % [grow, ez])
	for ey in [5.1, 6.1, 6.6, 7.1, 7.6, 8.6, 10.0, 12.0, 14.0, 17.0, 19.0]:
		var eye := Vector3(0, ey, ez)
		var look := Vector3(0, 1.15, -6.0)
		cam.look_at_from_position(eye, look, Vector3.UP)
		var top := 9999.0
		for s in run.soldiers:
			var p: Vector3 = (s as Node3D).global_position + Vector3(0, 1.80, 0)
			top = minf(top, cam.unproject_position(p).y)
		var ftop := cam.unproject_position(bar.global_position + Vector3(0, 0.62, 0)).y
		var fbot := cam.unproject_position(bar.global_position).y
		print("eye y=%.1f  highest helmet y=%.0f  fence top y=%.0f  fence base y=%.0f  clear=%s" % [ey, top, ftop, fbot, str(ftop < top - 4.0)])
	quit()
