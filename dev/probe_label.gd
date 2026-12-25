extends SceneTree
var f
var n := 0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	get_root().add_child(f)
	f.set_process(false)
func _process(_d: float) -> bool:
	n += 1
	if n == 3:
		f._dmg_popup(14.9, f._a_node, Color("ffd479"), false)
		print("POPUP spawned at ", f._a_node.global_position)
		for c in f.get_children():
			if c is Label and c.text == "15":
				print("LABEL pos=", c.position, " size=", c.size, " vis=", c.visible, " col=", c.get_theme_color("font_color"), " mod=", c.modulate)
	if n == 5:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/probe_label.png")
		print("saved")
		return true
	return false
