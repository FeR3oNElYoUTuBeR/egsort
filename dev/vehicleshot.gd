extends SceneTree
func _init() -> void:
	_run()

# the vehicle in the run, bought with gold: one frame from the player's camera
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	App.upgrades["vehicles"] = true
	var scn: PackedScene = load("res://run/run.tscn")
	var r: Node = scn.instantiate()
	get_root().add_child(r)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	for i in range(40):
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/vehicle_run.png")
	print("SHOT vehicle=", r.vehicle != null)
	quit()
