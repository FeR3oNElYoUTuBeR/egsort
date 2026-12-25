extends SceneTree

# Enemy model line-up at gameplay scale, facing the camera: untinted top row,
# green-tinted bottom row, so the silhouette can be judged from the front.

func _init() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	await process_frame
	for e in run.horde:
		e["node"].visible = false
	run.set_process(false)
	run.hud.visible = false
	var green := Color(0.42, 0.78, 0.30)
	for t in range(5):
		var a = run._make_enemy(t)
		run.horde_root.add_child(a)
		a.position = Vector3(-2.2 + float(t) * 1.1, 0, -2.0)
		a.rotation.y = 0.0
		var b = run._make_enemy(t)
		run.horde_root.add_child(b)
		run._tint(b, green)
		b.position = Vector3(-2.2 + float(t) * 1.1, 0, -3.6)
		b.rotation.y = 0.0
	run.cam.look_at_from_position(Vector3(0, 1.6, 1.6), Vector3(0, 0.9, -3.0), Vector3.UP)
	for i in range(6):
		await process_frame
	get_root().get_texture().get_image().save_png("/downloads/enemy_lineup.png")
	print("ENEMY_LINEUP saved")
	quit()
