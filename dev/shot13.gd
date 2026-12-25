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
	if n == 12:
		get_root().get_texture().get_image().save_png("/downloads/home_v3.png")
		m.show_screen("gems")
	if n == 22:
		get_root().get_texture().get_image().save_png("/downloads/gems_v3.png")
		m.show_screen("coins")
	if n == 32:
		get_root().get_texture().get_image().save_png("/downloads/coins_v3.png")
		print("OK13")
		return true
	return false
