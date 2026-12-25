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
		m.show_screen("home")
	if n == 14:
		get_root().get_texture().get_image().save_png("/downloads/home_v2.png")
		print("OKH2")
		return true
	return false
