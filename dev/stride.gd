extends SceneTree
var f
var n := 0
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	get_root().add_child(f)
func _process(_d: float) -> bool:
	n += 1
	if n < 3:
		return false
	var ap: AnimationPlayer = f._p_anim
	print("clips: ", ap.get_animation_list())
	for nm in ap.get_animation_list():
		if str(nm).findn("Walk") < 0:
			continue
		var a: Animation = ap.get_animation(nm)
		print("clip ", nm, " len=", a.length, " tracks=", a.get_track_count())
		for t in a.get_track_count():
			var path := str(a.track_get_path(t))
			if a.track_get_type(t) != Animation.TYPE_POSITION_3D:
				continue
			if path.findn("Foot") < 0 and path.findn("Hips") < 0:
				continue
			var lo := 1e9
			var hi := -1e9
			var loY := 1e9
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				lo = minf(lo, v.z)
				hi = maxf(hi, v.z)
				loY = minf(loY, v.y)
			print("  ", path, " z ", lo, "..", hi, " span=", hi - lo)
	return true
