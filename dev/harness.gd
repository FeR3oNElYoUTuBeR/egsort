extends SceneTree
var f
var frames := 0
var punch_cd := 0.0
var swing_i := -1
var last_hits := {}
var shot_dir := "/downloads/vortx-mixamo/fight"
var over_at := -1
func _init():
	Engine.time_scale = 0.28
	DirAccess.make_dir_recursive_absolute(shot_dir)
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	get_root().add_child(f)
func _process(delta: float) -> bool:
	if f == null:
		return true
	punch_cd -= delta
	# a real player steps in when out of reach
	var gap: float = f.a_x - f.p_x
	f._move_r = gap > 0.88
	f._move_l = gap < -0.88
	var snapshot: Dictionary = f.hits_by.duplicate()
	if snapshot != last_hits:
		for k in snapshot.keys():
			if int(snapshot[k]) != int(last_hits.get(k, 0)):
				print("HITF frame=", frames, " key=", k, " p_state=", f.p_state, " a_state=", f.a_state, " p_atk=", f.p_atk, " a_atk=", f.a_atk)
		last_hits = snapshot
	if f.over and over_at < 0:
		over_at = frames
		print("OVER at frame ", frames, " reason=", f.end_reason)
	if punch_cd <= 0.0 and not f.over:
		var seq := ["jab", "hook", "elbow"]
		swing_i += 1
		f._atk_q = seq[swing_i % 3]
		punch_cd = 0.66
	frames += 1
	for sp in [f._p_spark, f._a_spark]:
		if sp != null and sp.visible:
			var si: Image = get_root().get_texture().get_image()
			si.resize(540, 960, Image.INTERPOLATE_BILINEAR)
			si.save_jpg("%s/spark_%03d.jpg" % [shot_dir, frames], 0.85)
			print("SPARK frame ", frames, " at ", sp.global_position)
			break
	if frames % 4 == 0 and frames <= 1200:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_jpg("%s/g%03d.jpg" % [shot_dir, frames / 4], 0.78)
	if (over_at > 0 and frames > over_at + 50) or frames > 2000:
		print("DONE frames=", frames, " p_hp=", f.p_hp, " a_hp=", f.a_hp, " over=", f.over, " reason=", f.end_reason)
		print("HITS ", f.hits_by)
		print("SWINGS ", f.swings_by)
		print("SFX total=", f.sfx_total, " by=", f.sfx_fired, " bgm_pos=%.2f/%.2f bgm_playing=%s" % [f._bgm.get_playback_position(), f._bgm.stream.get_length(), str(f._bgm.playing)])
		return true
	return false
