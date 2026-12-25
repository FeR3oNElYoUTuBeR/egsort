extends SceneTree
var n := 0
func _init():
	var root := Control.new()
	root.size = Vector2(720, 1280)
	root.theme = UI.build_theme()
	get_root().add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("12151d")
	bg.size = Vector2(720, 1280)
	root.add_child(bg)
	var v := VBoxContainer.new()
	v.position = Vector2(20, 60)
	v.size = Vector2(680, 1100)
	v.add_theme_constant_override("separation", 26)
	root.add_child(v)
	var sign_text := "DÜŞERİZ, YENİDEN KALKARIZ — UMUDUMUZU HİÇ KAYBETMEYİZ."
	v.add_child(UI.lab("FREE STREET FIGHTING", 40, UI.GOLD, true))
	v.add_child(UI.lab(sign_text, 26, UI.TXT, true))
	v.add_child(UI.lab(sign_text, 18, UI.MUTED))
	var f: Font = UI.font_bold()
	var missing := []
	for c in sign_text:
		if not f.has_char(c.unicode_at(0)):
			missing.append(c)
	print("TURKISH missing=", missing, " text=", sign_text)
func _process(_d: float) -> bool:
	n += 1
	if n == 8:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/turkish_check.png")
		print("saved turkish_check")
		return true
	return false
