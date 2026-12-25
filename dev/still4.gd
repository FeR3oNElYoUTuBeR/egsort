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
	f.step(1.0 / 20.0, Vector2.ZERO, "", false)
	n += 1
	if n == 55:
		var img: Image = get_root().get_texture().get_image()
		img.save_png("/downloads/fourth_side.png")
		print("saved fourth_side")
		return true
	return false
