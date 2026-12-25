extends SceneTree
var f
var n := 0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.set_process(false)
	get_root().add_child(f)
	print("entrance0=", f.entrance, " is_processing=", f.is_processing())
func _process(_d: float) -> bool:
	var DT := 1.0 / 24.0
	f.step(DT, Vector2.ZERO, "", false)
	n += 1
	if n <= 6 or n == 40:
		print("n=", n, " entrance=%.3f" % f.entrance, " is_processing=", f.is_processing())
	if n > 40:
		return true
	return false
