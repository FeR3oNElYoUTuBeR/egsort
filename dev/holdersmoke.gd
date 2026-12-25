extends SceneTree
var m: Node
func _init() -> void:
	_run()
func _shot(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/%s.png" % n)
	print("SHOT ", n)
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	m = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.maintenance = false
	App.cloud_uid = "uid-1234567890abcdef"
	m._apply_direction()
	m.show_screen("splash")
	for i in range(40):
		await process_frame
	m.show_screen("home")
	for i in range(3):
		await process_frame
	m.show_screen("fight")
	for i in range(4):
		await process_frame
	print("DBG fight top=", m._top_screen().name if m._top_screen() else "NULL", " field_vis=", m._bg_field.visible)
	await _shot("smoke_fight")
	m.show_screen("maintenance")
	for i in range(3):
		await process_frame
	print("DBG maint top=", m._top_screen().name if m._top_screen() else "NULL", " field_vis=", m._bg_field.visible, " cached=", m._cache.size())
	await _shot("smoke_maint")
	m.show_screen("home")
	for i in range(3):
		await process_frame
	print("DBG home top=", m._top_screen().name if m._top_screen() else "NULL", " field_vis=", m._bg_field.visible, " kids=", m._holder.get_child_count())
	await _shot("smoke_home")
	quit()
