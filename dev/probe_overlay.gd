extends SceneTree
var f
var n := 0
var lang := "zh"
func _init():
	var a := OS.get_environment("PROBE_LANG")
	if a != "":
		lang = a
	App.lang = lang
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.theme = UI.build_theme()
	get_root().add_child(f)
func _process(_d: float) -> bool:
	n += 1
	if n == 4:
		f._end(true, "ko")
	if n == 150:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/overlay_%s.png" % lang)
		print("saved overlay ", lang)
		return true
	return false
