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
		get_root().get_texture().get_image().save_png("/downloads/levels_v2.png")
		print("OK15")
		return true
	return false
