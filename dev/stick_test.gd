extends SceneTree
var f
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	get_root().add_child(f)
	f.set_process(false)
	f.use_test_move = true
	var DT := 1.0 / 60.0
	# run out the intro
	f.test_move = Vector2.ZERO
	for i in 200:
		f.step(DT, f.test_move, "", false)
	print("start p=(%.2f,%.2f) a=(%.2f,%.2f) dist=%.2f" % [f.p_x, f.p_z, f.a_x, f.a_z, Vector2(f.a_x-f.p_x, f.a_z-f.p_z).length()])
	# push forward (toward the opponent) for 0.6 s
	f.test_move = Vector2(1, 0)
	for i in 36:
		f.step(DT, f.test_move, "", false)
	print("after right p=(%.2f,%.2f) dist=%.2f" % [f.p_x, f.p_z, Vector2(f.a_x-f.p_x, f.a_z-f.p_z).length()])
	# strafe (depth) for 0.6 s
	f.test_move = Vector2(0, 1)
	var z0 = f.p_z
	for i in 36:
		f.step(DT, f.test_move, "", false)
	print("after strafe p=(%.2f,%.2f) dz=%.2f dist=%.2f" % [f.p_x, f.p_z, f.p_z - z0, Vector2(f.a_x-f.p_x, f.a_z-f.p_z).length()])
	# release: does the fighter stop?
	f.test_move = Vector2.ZERO
	var p0 = Vector2(f.p_x, f.p_z)
	for i in 30:
		f.step(DT, f.test_move, "", false)
	print("after release drift=%.3f state=%s" % [Vector2(f.p_x, f.p_z).distance_to(p0), f.p_state])
	# AI approach: park the player far away and let the AI close
	f.test_move = Vector2.ZERO
	f.p_x = -1.6
	f.p_z = 1.0
	for i in 240:
		f.step(DT, f.test_move, "", false)
	print("ai approach: a=(%.2f,%.2f) dist=%.2f a_state=%s" % [f.a_x, f.a_z, Vector2(f.a_x-f.p_x, f.a_z-f.p_z).length(), f.a_state])
	# a swing at that distance must connect
	f.use_test_move = false
	var hp0 = f.a_hp
	for i in 40:
		f.step(DT, Vector2.ZERO, "jab" if i == 0 else "", false)
	print("jab landed dmg=%.2f dist=%.2f hits=%s" % [hp0 - f.a_hp, Vector2(f.a_x-f.p_x, f.a_z-f.p_z).length(), f.hits_by])
	quit()
