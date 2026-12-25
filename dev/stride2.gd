extends SceneTree
var f
var n := 0
var ap: AnimationPlayer
var sk: Skeleton3D
var li := -1
var ri := -1
var t := 0.0
var lo := 1e9
var hi := -1e9
var loY := 1e9
var hiY := -1e9
var done := false
func _init():
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	get_root().add_child(f)
func _process(_d: float) -> bool:
	if done:
		return true
	n += 1
	if n < 4:
		return false
	if ap == null:
		ap = f._p_anim
		sk = f._p_node.find_child("Skeleton3D", true, false)
		for i in sk.get_bone_count():
			var bn := sk.get_bone_name(i)
			if bn.ends_with("LeftFoot"):
				li = i
			if bn.ends_with("RightFoot"):
				ri = i
		print("bones L=", li, " R=", ri)
		f._play_p("Walking_A", true)
		ap.speed_scale = 1.0
		ap.seek(0.0, true)
		return false
	var a: Animation = ap.get_animation("mix/Walk")
	var ln: float = a.length
	var dt := 1.0 / 60.0
	ap.seek(fmod(t, ln), true)
	sk.force_update_all_bone_transforms()
	for idx in [li, ri]:
		var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx).origin
		var rel: Vector3 = p - f._p_node.global_position
		lo = minf(lo, rel.z)
		hi = maxf(hi, rel.z)
		loY = minf(loY, rel.y)
		hiY = maxf(hiY, rel.y)
	t += dt
	if t > ln * 2.0:
		var step: float = hi - lo
		print("WALK len=", ln, " foot z span=", step, " y span=", hiY - loY)
		print("WALK base speed (2 steps per cycle)=", 2.0 * step / ln)
		done = true
		return true
	return false
