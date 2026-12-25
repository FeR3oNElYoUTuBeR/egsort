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
	if n == 13:
		get_root().get_texture().get_image().save_png("/downloads/f_home.png")
		m.show_screen("referrals")
	if n == 23:
		get_root().get_texture().get_image().save_png("/downloads/f_ref.png")
		m.show_screen("board")
	if n == 33:
		get_root().get_texture().get_image().save_png("/downloads/f_board.png")
		m.show_screen("tasks")
	if n == 43:
		get_root().get_texture().get_image().save_png("/downloads/f_gems.png")
		print("OK17")
		return true
	return false
