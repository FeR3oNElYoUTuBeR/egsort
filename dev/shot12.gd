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
		m.show_screen("gems")
	if n == 12:
		get_root().get_texture().get_image().save_png("/downloads/gems_now.png")
	if n == 14:
		m.show_screen("coins")
	if n == 24:
		get_root().get_texture().get_image().save_png("/downloads/coins_now.png")
		print("OKW")
		return true
	return false
