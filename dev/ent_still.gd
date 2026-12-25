extends SceneTree
var f
var n := 0
var shot := 0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	get_root().add_child(f)
	for ap in [f._p_anim, f._a_anim]:
		if ap != null:
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
func _process(_d: float) -> bool:
	var DT := 1.0 / 24.0
	f.step(DT, Vector2.ZERO, "", false)
	for ap in [f._p_anim, f._a_anim]:
		if ap != null:
			ap.advance(DT)
	n += 1
	var marks := [20, 60, 100, 135, 175]
	if shot < marks.size() and n == marks[shot]:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/ent_%02d.png" % shot)
		print("SHOT ", shot, " frame=", n, " cam=", f._cam.position, " p=", f._p_node.position, " a=", f._a_node.position)
		shot += 1
	if n > 180:
		return true
	return false
