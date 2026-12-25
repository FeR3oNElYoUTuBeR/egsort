extends SceneTree
func _init() -> void:
	var c := App.referral_code_get()
	print("CODE '", c, "' len=", c.length(), " bytes=", c.to_utf8_buffer().size())
	var f := UI.font_bold()
	print("FONT ", f, " name=", f.get_font_name() if f is FontFile else "?")
	quit()
