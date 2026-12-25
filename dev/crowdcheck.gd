extends SceneTree
var f
var n := 0
var vi := -1
var wait := 0
var views := [
	{"name": "low_left", "p": Vector3(-0.55, 1.32, 2.80), "t": Vector3(0, 1.15, -1.0), "fov": 62.0},
	{"name": "high_right", "p": Vector3(0.55, 1.60, 4.30), "t": Vector3(0, 1.14, 0.0), "fov": 62.0},
	{"name": "ko_low", "p": Vector3(0.0, 1.46, 1.85), "t": Vector3(0, 1.10, -1.0), "fov": 54.0},
	{"name": "over_top", "p": Vector3(0.0, 9.0, 6.0), "t": Vector3(0, 2.0, -3.0), "fov": 70.0},
	{"name": "over_left", "p": Vector3(-9.0, 5.5, 4.5), "t": Vector3(0, 2.0, -4.0), "fov": 70.0},
	{"name": "over_right", "p": Vector3(9.0, 5.5, 4.5), "t": Vector3(0, 2.0, -4.0), "fov": 70.0},
	{"name": "over_far", "p": Vector3(0.0, 5.0, -12.0), "t": Vector3(0, 2.0, -3.0), "fov": 70.0},
]
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	App.lang = "ar"
	get_root().add_child(f)
func _process(_d: float) -> bool:
	if n < 55:
		f.step(1.0 / 20.0, Vector2.ZERO, "", false)
		n += 1
		return false
	if vi < 0:
		vi = 0
		wait = 0
	var v = views[vi]
	if wait == 0:
		f._cam.position = v["p"]
		f._cam.look_at_from_position(v["p"], v["t"], Vector3.UP)
		f._cam.fov = v["fov"]
	wait += 1
	if wait >= 3:
		var img: Image = get_root().get_texture().get_image()
		img.save_png("/downloads/chk_" + str(v["name"]) + ".png")
		print("saved ", v["name"])
		vi += 1
		wait = 0
		if vi >= views.size():
			return true
	return false
