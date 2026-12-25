extends SceneTree
var f
var n := 0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	f.entrance = 0.0
	f.intro = 0.0
	App.lang = "ar"
	get_root().add_child(f)
func _process(_d: float) -> bool:
	f.step(1.0 / 20.0, Vector2.ZERO, "", false)
	n += 1
	if n == 40:
		var img: Image = get_root().get_texture().get_image()
		img.save_png("/downloads/tunnel_fix.png")
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/tunnel_fix_small.png")
		print("saved tunnel_fix")
		return true
	return false
