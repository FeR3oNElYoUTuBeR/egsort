extends SceneTree
var f
var n := 0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	App.lang = "ar"
	get_root().add_child(f)
func _process(_d: float) -> bool:
	if n < 55:
		f.step(1.0 / 20.0, Vector2.ZERO, "", false)
		n += 1
		return false
	if n == 55:
		# player's guard half spent, opponent's nearly gone and flashing broken
		f.p_guard = 58.0
		f.a_guard = 14.0
		f.a_guard_flash = 0.5
		f._sync_hud()
		n = 56
		return false
	var img: Image = get_root().get_texture().get_image()
	img.save_png("/downloads/guard_hud.png")
	print("saved guard_hud")
	return true
