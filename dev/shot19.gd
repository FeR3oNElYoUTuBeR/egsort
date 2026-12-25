extends SceneTree
var n := 0
var m
func _init() -> void:
	m = load("res://main.tscn").instantiate()
	get_root().add_child(m)
func _process(_d: float) -> bool:
	n += 1
	if n == 3:
		App.lang = "ar"
		m.show_screen("gems")
	if n == 13:
		get_root().get_texture().get_image().save_png("/downloads/w_empty.png")
		m._wallet_le.text = "TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE"
		m._on_request("gems")
	if n == 23:
		get_root().get_texture().get_image().save_png("/downloads/w_bad.png")
		m._wallet_le.text = "0x9f8a2c4b6d1e3f50718293a4b5c6d7e8f9012345"
		m._on_request("gems")
	if n == 33:
		get_root().get_texture().get_image().save_png("/downloads/w_good.png")
		print("OK19")
		return true
	return false
