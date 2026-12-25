extends SceneTree
var f
var stage := 0
var n := 0
var langs := ["tr"]

func _spawn() -> void:
	if f != null:
		f.queue_free()
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	f.entrance = 0.0
	f.intro = 0.0
	App.lang = langs[stage]
	get_root().add_child(f)

func _init():
	_spawn()

func _process(_d: float) -> bool:
	var DT := 1.0 / 20.0
	f.step(DT, Vector2.ZERO, "", false)
	n += 1
	if n == 30:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/lang_%s.png" % langs[stage])
		print("SHOT ", langs[stage], " keys: ", App.t("round_1"), " | ", App.t("jab"), " | ", App.t("block"), " | ", App.t("you_win"))
		stage += 1
		n = 0
		if stage >= langs.size():
			return true
		_spawn()
	return false
