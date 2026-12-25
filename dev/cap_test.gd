extends SceneTree
var f
var n := 0
var cd := 0.0
var si := -1
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	get_root().add_child(f)
	f.entrance = 0.0
	f.intro = 0.0
func _process(_d: float) -> bool:
	var DT := 1.0 / 20.0
	var mv := Vector2.ZERO
	if not f.over:
		cd -= DT
		if cd <= 0.0:
			si += 1
			f._atk_q = ["jab", "hook", "elbow", "jab", "hook"][si % 5]
			cd = 0.46
		var d: float = Vector2(f.a_x - f.p_x, f.a_z - f.p_z).length()
		if d > 0.82:
			mv = Vector2(1.0 if f.a_x > f.p_x else -1.0, sin(n * 0.05) * 0.30)
		else:
			mv = Vector2(0.0, sin(n * 0.11) * 0.75)
	f.step(DT, mv, f._atk_q, false)
	f._atk_q = ""
	n += 1
	if n % 40 == 0:
		print("n=%d dist=%.2f p_state=%s a_state=%s p_hp=%.0f a_hp=%.0f hits=%s" % [n, Vector2(f.a_x-f.p_x, f.a_z-f.p_z).length(), f.p_state, f.a_state, f.p_hp, f.a_hp, f.hits_by])
	if f.over or n > 600:
		print("END n=", n, " over=", f.over, " p_hp=", f.p_hp, " a_hp=", f.a_hp)
		return true
	return false
