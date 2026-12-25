extends SceneTree
# Drives the fight at a fixed 1/20 s per rendered frame so the saved frames
# encode to a real-time 20 fps clip: the walk-in with its camera cuts, then a
# fight played with the stick, then the KO.
var f
var frames := 0
var cd := 0.0
var swing_i := -1
var _started := false
var over_at := -1
var out := OS.get_environment("OUTDIR")
const DT := 1.0 / 12.0
const SUB := 3
const SAVE := true
var SKIP := int(OS.get_environment("SK"))
var LIMIT := int(OS.get_environment("LM"))

func _init():
	DirAccess.make_dir_recursive_absolute(out)
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	get_root().add_child(f)
	for ap in [f._p_anim, f._a_anim]:
		if ap != null:
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# shadows off for the capture: the clip is lit by the practicals and the
	# ring lights, and shadow maps are what make the render slow
	print("PROBE entrance=", f.entrance)

func _process(_delta: float) -> bool:
	if f == null:
		return true
	var mv := Vector2.ZERO
	if f.entrance <= 0.0 and not f.over:
		if not _started:
			_started = true
			# the clip is a demo, not a balance test: a shorter opponent bar so
			# the KO lands inside it (the fight itself runs 140 each)
			f.a_hp = 20.0
		cd -= DT
		if cd <= 0.0:
			swing_i += 1
			f._atk_q = ["jab", "hook", "elbow", "jab", "hook"][swing_i % 5]
			cd = 0.46
		# play it like a person: close the distance, then circle with the stick
		var d: float = Vector2(f.a_x - f.p_x, f.a_z - f.p_z).length()
		if d > 0.95:
			mv = Vector2(1.0 if f.a_x > f.p_x else -1.0, 0.0)
		elif frames % 56 < 16:
			# a short sideways step now and then, so the stick is visibly working
			mv = Vector2(0.0, 0.85)
		else:
			mv = Vector2.ZERO
		if f._stick != null:
			f._stick.vec = mv
	# three sim sub-steps per rendered frame: the clip is 12 fps, but the attack
	# windows are 60-80 ms, so the fight itself has to run finer than the video
	for k in SUB:
		f.step(DT / SUB, mv, f._atk_q if k == 0 else "", false)
		for ap in [f._p_anim, f._a_anim]:
			if ap != null:
				ap.advance(DT / SUB)
	f._atk_q = ""
	if f.over and over_at < 0:
		over_at = frames
		print("KO at frame ", frames, " p_hp=", f.p_hp, " a_hp=", f.a_hp)
	frames += 1
	if SAVE and frames > SKIP:
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("%s/f%04d.png" % [out, frames])
	if (over_at > 0 and frames > over_at + 64) or frames > LIMIT:
		print("CAPTURED frames=", frames, " over_at=", over_at, " p_hp=", f.p_hp, " a_hp=", f.a_hp)
		print("HITS ", f.hits_by, " SWINGS ", f.swings_by, " SFX ", f.sfx_fired)
		return true
	return false
