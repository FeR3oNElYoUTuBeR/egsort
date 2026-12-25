extends SceneTree
const STEP := 1.0 / 60.0
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	var t := 0.0
	while t < 12.0:
		run._step(STEP)
		t += STEP
	var zmin := 999.0
	var zmax := -999.0
	for s in run.soldiers:
		var z: float = (s as Node3D).position.z
		zmin = minf(zmin, z)
		zmax = maxf(zmax, z)
	print("squad n=%d  z from %.2f to %.2f  (road d %.2f to %.2f)  depth %.2f m" % [run.soldiers.size(), zmax, zmin, -zmax, -zmin, zmax - zmin])
	quit()
