extends SceneTree

# Close-up of a real in-game soldier: run the actual scene, then park the camera
# in front of one squad member so the tint and model detail can be judged.

func _init() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	await process_frame
	var s: Node3D = run.soldiers[0]
	var p: Vector3 = s.global_position
	var cam: Camera3D = run.cam
	cam.look_at_from_position(p + Vector3(0.9, 1.3, 2.4), p + Vector3(0, 0.95, 0), Vector3.UP)
	run.set_process(false)
	for i in range(6):
		await process_frame
	get_root().get_texture().get_image().save_png("/downloads/soldier_test.png")
	print("SOLDIER_TEST saved")
	quit()
