extends SceneTree
var f
var n := 0
const DT := 1.0 / 12.0
const SUB := 3
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	App.lang = "ar"
	get_root().add_child(f)
func _process(_d: float) -> bool:
	for k in SUB:
		f.step(DT / SUB, Vector2.ZERO, "", false)
		for ap in [f._p_anim, f._a_anim]:
			if ap != null:
				ap.advance(DT / SUB)
	n += 1
	var img: Image = get_root().get_texture().get_image()
	img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
	img.save_png("/tmp/ent_frames/f%04d.png" % n)
	if f.entrance <= 0.0 or n > 200:
		print("ENT DONE frames=", n, " p=", f.p_x, ",", f.p_z, " a=", f.a_x, ",", f.a_z)
		return true
	return false
