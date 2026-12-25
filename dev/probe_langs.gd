extends SceneTree
var n := 0
func _init():
	var root := Control.new()
	root.size = Vector2(720, 1280)
	root.theme = UI.build_theme()
	get_root().add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("0b0e14")
	bg.size = Vector2(720, 1280)
	root.add_child(bg)
	var v := VBoxContainer.new()
	v.position = Vector2(24, 30)
	v.size = Vector2(672, 1220)
	v.add_theme_constant_override("separation", 14)
	root.add_child(v)
	for lg in App.LANGS:
		App.lang = lg
		v.add_child(UI.lab(lg.to_upper(), 15, UI.MUTED))
		v.add_child(UI.lab(App.t("you_lose") + "   " + App.t("you_win"), 30, UI.DANGER, true))
		v.add_child(UI.lab(App.t("ko_text") + "   " + App.t("time_text"), 20, Color("cfd9ea")))
		v.add_child(UI.lab(App.t("rematch") + "   " + App.t("back_home"), 18, UI.TXT, true))
		v.add_child(UI.lab(App.t("round_1") + "   " + App.t("combo") + " x2", 18, UI.GOLD, true))
func _process(_d: float) -> bool:
	n += 1
	if n == 8:
		var img: Image = get_root().get_texture().get_image()
		img.save_png("/downloads/probe_langs.png")
		print("saved langs probe ", img.get_width(), "x", img.get_height())
		return true
	return false
