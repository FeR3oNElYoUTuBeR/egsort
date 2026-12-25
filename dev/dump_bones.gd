extends SceneTree
var f
var n := 0
var done := false
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	get_root().add_child(f)
	f.set_process(false)
func _process(_d: float) -> bool:
	n += 1
	if n < 3 or done:
		return n > 4
	done = true
	var skp: Skeleton3D = f._p_node.find_child("Skeleton3D", true, false)
	var names := []
	for i in skp.get_bone_count():
		names.append(skp.get_bone_name(i))
	print("NAMES " + ", ".join(names))
	return true
