extends SceneTree
func _init() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/screen_%s.png" % name)
	print("SHOT ", name)

# screen_03 only: the run with the vehicle the player bought, some way into the
# level, from the player's own camera
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.upgrades["vehicles"] = true
	var r: Node = load("res://run/run.tscn").instantiate()
	get_root().add_child(r)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	for i in range(190):
		await process_frame
	await _shot("03_run")
	if r.vehicle != null:
		print("VEH in run scale=", r.vehicle.scale.x, " pos=", r.vehicle.position)
	quit()
