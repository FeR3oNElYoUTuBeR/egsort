extends SceneTree
var n := 0
var m
func _init() -> void:
	m = load("res://main.tscn").instantiate()
	get_root().add_child(m)
func _process(_d: float) -> bool:
	n += 1
	if n == 3:
		App.lang = "ar"
		m.show_screen("levels")
	if n == 14:
		get_root().get_texture().get_image().save_png("/downloads/icons_levels.png")
		m.show_screen("home")
	if n == 24:
		get_root().get_texture().get_image().save_png("/downloads/icons_home.png")
		m.show_screen("tasks")
	if n == 34:
		get_root().get_texture().get_image().save_png("/downloads/icons_tasks.png")
		print("OK16")
		return true
	return false
