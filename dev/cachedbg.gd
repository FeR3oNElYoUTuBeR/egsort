extends SceneTree
var m: Node
func _init() -> void:
	_run()
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	m = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.cloud_uid = "uid-x"
	m._apply_direction()
	m.show_screen("splash")
	for i in range(60):
		await process_frame
	print("DBG cache=", m._cache.keys())
	m.show_screen("home")
	for i in range(6):
		await process_frame
	print("DBG holder children=", m._holder.get_child_count())
	for c in m._holder.get_children():
		print("DBG child ", c.name, " visible=", (c as Control).visible, " size=", (c as Control).size)
	print("DBG home visible=", (m._cache["home"] as Control).visible, " size=", (m._cache["home"] as Control).size, " in_tree=", (m._cache["home"] as Control).is_inside_tree())
	quit()
