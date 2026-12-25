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
		m.show_screen("roster")
	if n == 13:
		get_root().get_texture().get_image().save_png("/downloads/r_roster.png")
		m.show_screen("settings")
	if n == 23:
		get_root().get_texture().get_image().save_png("/downloads/r_settings.png")
		print("OK18")
		return true
	return false
