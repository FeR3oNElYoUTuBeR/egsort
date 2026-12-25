extends SceneTree
var f
var n := 0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	get_root().add_child(f)
	f.driven = true
	f.set_physics_process(false)
	print("after: is_processing=", f.is_processing())
func _process(_d: float) -> bool:
	var DT := 1.0 / 24.0
	f.step(DT, Vector2.ZERO, "", false)
	n += 1
	if n == 1 or n == 40:
		print("n=", n, " entrance=%.3f" % f.entrance, " is_processing=", f.is_processing())
	if n > 40:
		return true
	return false
