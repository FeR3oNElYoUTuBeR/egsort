extends Control

class HPBar extends Control:
	var value := 1.0
	var col := Color.WHITE
	var right_side := false

	func _init(c: Color, rs: bool) -> void:
		col = c
		right_side = rs
		custom_minimum_size = Vector2(0, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(v: float) -> void:
		value = clampf(v, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("10141d"), true)
		var w: float = size.x * value
		var x: float = size.x - w if right_side else 0.0
		if w > 0.0:
			draw_rect(Rect2(Vector2(x, 2), Vector2(w, size.y - 4)), col, true)
			# a lit top edge so the bar keeps its colour against a bright wall
			draw_rect(Rect2(Vector2(x, 2), Vector2(w, 3)), col.lightened(0.25), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color("0a0d14"), false, 2.0)


class GuardBar extends Control:
	# a slim second bar under the health bar. Blocking spends guard, so the
	# player has to see it draining, and the break has to read before it lands.
	var value := 1.0
	var right_side := false
	var broken := 0.0

	func _init(rs: bool) -> void:
		right_side = rs
		custom_minimum_size = Vector2(0, 9)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(v: float) -> void:
		value = clampf(v, 0.0, 1.0)
		queue_redraw()

	func set_broken(t: float) -> void:
		broken = maxf(0.0, t)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0d1119"), true)
		var col := Color("8fb4e0")
		if value < 0.30:
			col = Color("f0b447")
		var w: float = size.x * value
		var x: float = size.x - w if right_side else 0.0
		if w > 0.0:
			draw_rect(Rect2(Vector2(x, 1.5), Vector2(w, size.y - 3.0)), col, true)
			draw_rect(Rect2(Vector2(x, 1.5), Vector2(w, 2.0)), col.lightened(0.35), true)
		if broken > 0.0:
			# broken: the fill is gone, the frame burns red and a red stub pulses
			# at the fill end, so it never reads as a second health bar
			var a: float = clampf(broken / 0.60, 0.0, 1.0)
			var sw: float = size.x * 0.16
			var sx: float = size.x - sw if right_side else 0.0
			draw_rect(Rect2(Vector2(sx, 1.5), Vector2(sw, size.y - 3.0)),
				Color(1.0, 0.98, 0.94, 0.40 + 0.55 * a), true)
			draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.98, 0.94, 0.60 + 0.40 * a), false, 2.0)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color("0a0d14"), false, 1.5)


class Stick extends Control:
	# an analog pad: drag anywhere in this area and the knob follows the drag,
	# the vector is the displacement scaled to 1.0 at the rim
	var vec := Vector2.ZERO
	var _id := -1
	var _c := Vector2.ZERO
	var _r := 92.0

	func _init() -> void:
		custom_minimum_size = Vector2(196, 196)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _c0() -> Vector2:
		return _c if _c != Vector2.ZERO else size * 0.5

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventScreenTouch:
			if ev.pressed and _id < 0:
				_id = ev.index
				_c = ev.position
				_apply(ev.position)
			elif not ev.pressed and ev.index == _id:
				_id = -1
				vec = Vector2.ZERO
				queue_redraw()
		elif ev is InputEventScreenDrag and ev.index == _id:
			_apply(ev.position)
		elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_c = ev.position
				_apply(ev.position)
			else:
				vec = Vector2.ZERO
				queue_redraw()
		elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_apply(ev.position)

	func _apply(p: Vector2) -> void:
		var d: Vector2 = p - _c0()
		var l: float = d.length()
		if l < 0.001:
			vec = Vector2.ZERO
		else:
			vec = d / _r
			if vec.length() > 1.0:
				vec = vec.normalized()
		queue_redraw()

	func _draw() -> void:
		var c := _c0()
		draw_circle(c, _r + 8.0, Color(0.06, 0.08, 0.12, 0.45))
		draw_arc(c, _r, 0.0, TAU, 56, Color(1, 1, 1, 0.16), 2.0)
		draw_circle(c + vec * _r, _r * 0.40, Color(0.95, 0.75, 0.30, 0.80))
		draw_arc(c + vec * _r, _r * 0.40, 0.0, TAU, 40, Color(0.1, 0.08, 0.03, 0.55), 2.0)

# ==============================================================
#  VORTX - the fight. One-on-one lane fighter on a 3D stage.
#  Two rigged characters (KayKit Adventurers, CC0), real touch
#  controls, real hit resolution: startup/active/recovery windows,
#  stun, knockback, block, round timer, KO, result.
#  Placeholder fighters (Aegis / Brakka) - original, not licensed IP.
# ==============================================================

signal finished(win: bool)

const FIGHT_TIME := 55.0
# stride-matched walking speed: the mix/Walk clip covers 0.489 m/s at speed 1.0
# (measured off the foot bone), so the body never outruns the feet
const SPEED := 0.95
const RANGE := 0.92
const MIN_GAP := 0.80
# each fighter is a capsule of this radius; the two may never come closer than
# the sum, whatever the walk-in or the attack lunge does
const BODY_R := 0.24
const MIN_SEP := BODY_R * 2.0
const LANE := 1.65

# Each attack: clip, timing window, damage multiplier, reach offset, lunge, playback speed.
# Contact frame of each Mixamo clip lands inside its own active window:
# Punching 0.40s -> jab 0.40/2.60 = 0.154s in [0.11, 0.20]
# Right_Hook 0.67s -> hook 0.67/2.30 = 0.291s in [0.19, 0.30]
# Elbow_Punching 1.10s -> elbow 1.10/2.90 = 0.379s in [0.26, 0.38]
const ATTACKS := {
	"jab": {"mix": "Jab", "startup": 0.169, "active": 0.06, "total": 0.42, "cd": 0.26, "dmg": 1.00, "reach": -0.067, "lunge": 0.0, "speed": 2.60, "hitstop": 0.045, "shake": 0.020, "kb": 0.95, "stun": 0.22, "whiff": 0.0},
	"hook": {"mix": "Hook", "startup": 0.157, "active": 0.06, "total": 0.52, "cd": 0.44, "dmg": 1.65, "reach": -0.12, "lunge": 0.048, "speed": 2.30, "hitstop": 0.075, "shake": 0.045, "kb": 1.95, "stun": 0.34, "whiff": 0.14},
	"elbow": {"mix": "Elbow", "startup": 0.469, "active": 0.08, "total": 0.62, "cd": 0.62, "dmg": 2.20, "reach": -0.12, "lunge": 0.275, "speed": 2.90, "hitstop": 0.105, "shake": 0.075, "kb": 2.90, "stun": 0.48, "whiff": 0.26},
}
const A_CD_SCALE := 2.60
const AI_BLOCK_CHANCE := 0.28

const P_STARTUP := 0.11
const P_ACTIVE := 0.09
const P_TOTAL := 0.42
const P_COOLDOWN := 0.46
const P_DAMAGE := 9.0
const P_STUN := 0.30
const P_PUSH := 0.14
# ---- movement physics ----
const WALK_BASE := 0.489      # m/s the walk clip covers at speed_scale 1.0
const ACCEL := 7.5            # m/s^2 into a walk
const DECEL := 12.0           # m/s^2 out of one
const KB_DECEL := 7.0         # m/s^2 that knockback bleeds off
const TURN_RATE := 5.2        # rad/s, so facing turns instead of snapping
const ROPE_BOUNCE := 0.34
const RING_X := 2.94          # side rope contact
const RING_ZF := -1.52        # far rope
const RING_ZN := 1.40         # near limit, kept short of the camera
const GUARD_MAX := 100.0
const GUARD_REGEN := 12.0
const GUARD_COST := 15.0

const A_DAMAGE := 7.5
const A_COOLDOWN := 0.72

var _sfx := {}
var _bgm: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _crowd_calls: Array = []
var _ann: Dictionary = {}
var _ann_fight_done := false
var _call_cd := 0.0
var _idle_t := 0.0
var _next_call := 0
var roster: Array = []
var f_p: Dictionary = {}
var f_a: Dictionary = {}
var p_max_hp := 100.0
var a_max_hp := 100.0
var p_damage := P_DAMAGE
var a_damage := A_DAMAGE
var p_speed := SPEED
var a_speed := SPEED * 0.92
var p_hp := 100.0
var a_hp := 100.0
var p_lunge := 0.0
var p_vel := Vector2.ZERO
var a_vel := Vector2.ZERO
var p_kb := Vector2.ZERO
var a_kb := Vector2.ZERO
var p_face_cur := 0.0
var a_face_cur := 0.0
var _face_ready := false
var p_guard := GUARD_MAX
var a_guard := GUARD_MAX
var p_stun_len := P_STUN
var a_stun_len := P_STUN
var p_whiff := 0.0
var a_whiff := 0.0
var p_guard_flash := 0.0
var a_guard_flash := 0.0
var rope_hits := 0
# entrance-only: vertical offset, forward lean and facing while the fighters
# walk the aisle and climb through the ropes
var p_y := 0.0
var a_y := 0.0
var p_lean := 0.0
var a_lean := 0.0
var p_face := 0.0
var a_face := 0.0
var a_lunge := 0.0
var p_x := -1.05
var a_x := 1.05
var p_state := "idle"
var a_state := "idle"
var p_t := 0.0
var a_t := 0.0
var p_cd := 0.0
var a_cd := 0.0
var p_hit_done := false
var a_hit_done := false
var p_atk := "jab"
var a_atk := "jab"
var p_swings := 0
var a_seen_swing := 0
var _rng := RandomNumberGenerator.new()
var intro := 1.8
var combo := 0
var combo_t := 0.0
var hitstop := 0.0
var shake := 0.0
var _cam_x := 0.0
var _cam_z := 4.45
var settle := 0.0
var ko_zoom := 0.0
const CAM_HOME := Vector3(0, 1.46, 4.30)
const StageLight = preload("res://scripts/stage_light.gd")
const CAM_FOV := 62.0
var p_block := false
var a_block := false
var p_dead_t := 0.0
var timer := FIGHT_TIME
var over := false
var won := false
var end_reason := ""

var _stick: Stick
var _pad: Control
var _stand_slots: Array = []
var _flashes: Array = []
var _flash_mesh: SphereMesh
var _flash_mat: StandardMaterial3D
var _flash_heat := 0.0
const ENTRANCE_TIME := 0.0
var entrance := 0.0
# when a probe or the capture drives step() itself, the game loop must not
var driven := false
var _entrance_sfx := false
var test_move := Vector2.ZERO
var use_test_move := false
# the ring is no longer a lane: x is across, z is depth
var p_z := 0.15
var a_z := 0.15
const DEPTH := 1.05
var _atk_q := ""
var _block_held := false

var _world: Node3D
var _p_node: Node3D
var _a_node: Node3D
var _p_anim: AnimationPlayer
var _a_anim: AnimationPlayer
var _p_clip := ""
var _a_clip := ""
var _p_bar: HPBar
var _a_bar: HPBar
var _p_guard_bar: GuardBar
var _a_guard_bar: GuardBar
var _timer_lab: Label
var _result: Control
var _result_title: Label
var _result_sub: Label
var _intro_lab: Label
var _combo_lab: Label
var _cam: Camera3D
var _spark_mesh: SphereMesh
var _spark_mat: StandardMaterial3D
var _p_spark: MeshInstance3D
var _a_spark: MeshInstance3D
var _spark_t := 0.0
var _blood: CPUParticles3D
var _spatter: Array = []
var _spatter_i := 0
var _spatter_mesh: CylinderMesh

# ---------------- build ----------------
func _ready() -> void:
	_build_stage()
	_build_hud()

func _build_stage() -> void:
	_load_roster()
	_world = Node3D.new()
	add_child(_world)

	StageLight.apply(_world)

	# floor: dark arena deck outside the ring
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("0d1119")
	floor_mat.roughness = 1.0
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(14, 0.4, 12)
	var floor_inst := MeshInstance3D.new()
	floor_inst.mesh = floor_mesh
	floor_inst.material_override = floor_mat
	floor_inst.position = Vector3(0, -0.2, 0)
	_world.add_child(floor_inst)

	# the ring mat, with a generated woven texture and a centre emblem
	var mat_mat := StandardMaterial3D.new()
	mat_mat.albedo_texture = _mat_texture()
	mat_mat.roughness = 0.82
	mat_mat.uv1_scale = Vector3(1, 1, 1)
	var mat_mesh := BoxMesh.new()
	mat_mesh.size = Vector3(6.6, 0.06, 6.0)
	var mat_inst := MeshInstance3D.new()
	mat_inst.mesh = mat_mesh
	mat_inst.material_override = mat_mat
	mat_inst.position = Vector3(0, 0.01, 1.0)
	_world.add_child(mat_inst)

	# ring edge line along the far side
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color("d9b45a")
	edge_mat.emission_enabled = true
	edge_mat.emission = Color("d9b45a")
	edge_mat.emission_energy_multiplier = 0.8
	var bar := MeshInstance3D.new()
	var bm0 := BoxMesh.new()
	bm0.size = Vector3(6.2, 0.03, 0.05)
	bar.mesh = bm0
	bar.material_override = edge_mat
	bar.position = Vector3(0, 0.06, -1.72)
	_world.add_child(bar)

	# corner posts and ropes; the near side is left open so the camera sees in
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color("232833")
	post_mat.metallic = 0.55
	post_mat.roughness = 0.45
	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color("a8302c")
	rope_mat.roughness = 0.65
	for p in [Vector3(-3.2, 0, -1.8), Vector3(3.2, 0, -1.8), Vector3(-3.2, 0, 3.4), Vector3(3.2, 0, 3.4)]:
		var post := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.07
		pm.bottom_radius = 0.085
		pm.height = 1.28
		post.mesh = pm
		post.material_override = post_mat
		post.position = p + Vector3(0, 0.64, 0)
		_world.add_child(post)
	for h in [0.42, 0.76, 1.10]:
		var rf := MeshInstance3D.new()
		if h > 0.5:
			# top and middle rope on this side are deformable: a fighter presses
			# them down when he climbs through
			rf.mesh = _rope_mesh(h, 0.0, 0.0)
		else:
			var rmf := CylinderMesh.new()
			rmf.top_radius = 0.022
			rmf.bottom_radius = 0.022
			rmf.height = 6.4
			rf.mesh = rmf
			rf.rotation.z = deg_to_rad(90)
			rf.position = Vector3(0, h, -1.8)
		rf.material_override = rope_mat
		_world.add_child(rf)
		if h == 1.10:
			_far_rope_top = rf
		elif h == 0.76:
			_far_rope_mid = rf
		for sx in [-3.2, 3.2]:
			var rs := MeshInstance3D.new()
			var rms := CylinderMesh.new()
			rms.top_radius = 0.022
			rms.bottom_radius = 0.022
			rms.height = 5.2
			rs.mesh = rms
			rs.material_override = rope_mat
			rs.rotation.x = deg_to_rad(90)
			rs.position = Vector3(sx, h, 0.8)
			_world.add_child(rs)

	# blackout behind the stands so the crowd does not end in mid air
	# (no blackout panel: the venue wall behind the stands replaces it)

	# the fourth side of the bowl: a tall ring-side wall with seating climbing
	# away behind it, closed right across, so every side of the hall is crowd
	var wmat := StandardMaterial3D.new()
	var wall_col: Texture2D = load("res://assets/fight/tex/wall_color.jpg")
	var wall_nrm: Texture2D = load("res://assets/fight/tex/wall_normal.jpg")
	var wall_rgh: Texture2D = load("res://assets/fight/tex/wall_rough.jpg")
	if wall_col != null:
		wmat.albedo_texture = wall_col
		wmat.albedo_color = Color(0.62, 0.60, 0.58)
		wmat.uv1_triplanar = true
		wmat.uv1_scale = Vector3(0.42, 0.42, 0.42)
	if wall_nrm != null:
		wmat.normal_enabled = true
		wmat.normal_texture = wall_nrm
		wmat.normal_scale = 1.0
		wmat.normal_texture_force_rgbe = false
	if wall_rgh != null:
		wmat.roughness_texture = wall_rgh
	wmat.roughness = 0.95
	wmat.emission_enabled = true
	wmat.emission = Color("1a2334")
	wmat.emission_energy_multiplier = 0.05
	var back_wall := MeshInstance3D.new()
	var bwm := BoxMesh.new()
	bwm.size = Vector3(14.6, 3.90, 0.32)
	back_wall.mesh = bwm
	back_wall.material_override = wmat
	back_wall.position = Vector3(0, 1.95, -5.60)
	back_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(back_wall)

	# signage on that wall
	var sign_main := Label3D.new()
	sign_main.text = "FREE STREET FIGHTING"
	sign_main.font = UI.font_bold()
	sign_main.font_size = 96
	sign_main.pixel_size = 0.0036
	sign_main.modulate = Color("f5c451")
	sign_main.outline_size = 10
	sign_main.outline_modulate = Color(0, 0, 0, 0.9)
	sign_main.position = Vector3(0, 3.55, -5.38)
	sign_main.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_world.add_child(sign_main)

	var sign_sub := Label3D.new()
	sign_sub.text = "DÜŞERİZ, YENİDEN KALKARIZ — UMUDUMUZU HİÇ KAYBETMEYİZ."
	sign_sub.font = UI.font_bold()
	sign_sub.font_size = 44
	sign_sub.pixel_size = 0.0036
	sign_sub.width = 900.0
	sign_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sign_sub.modulate = Color("e8eefc")
	sign_sub.outline_size = 8
	sign_sub.outline_modulate = Color(0, 0, 0, 0.85)
	sign_sub.position = Vector3(-13.05, 5.40, 1.00)
	_world.add_child(sign_sub)

	# stands: a bank of twelve tiers set back behind the ring and climbing past the
	# top of the frame, so the upper part of a portrait screen reads as arena
	var crowd_tex := _crowd_texture()
	var stand_mat := StandardMaterial3D.new()
	stand_mat.albedo_texture = crowd_tex
	stand_mat.albedo_color = Color(0.64, 0.66, 0.72)
	stand_mat.roughness = 1.0
	stand_mat.emission_enabled = true
	stand_mat.emission_texture = crowd_tex
	stand_mat.emission_energy_multiplier = 1.45
	stand_mat.uv1_scale = Vector3(14, 1, 1)
	# the bowl: stands on all four sides of the ring, so a camera that moves
	# sees seating around the fight rather than a backdrop behind it. The two
	# long sides run the full depth of the hall and climb away from the ring;
	# the ends close the bowl behind the wall and behind the camera.
	for i in 14:
		for side in [-1.0, 1.0]:
			var st := MeshInstance3D.new()
			var sm3 := BoxMesh.new()
			sm3.size = Vector3(9.6, 0.52, 0.55)
			st.mesh = sm3
			st.material_override = stand_mat
			st.position = Vector3(side * 7.2, 0.26 + i * 0.52, -4.40 - i * 0.55)
			st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_world.add_child(st)
			_stand_slots.append(st.position + Vector3(randf_range(-3.6, 3.6), 0.55, 0.0))
	# the near end of the bowl, behind the fight camera
	for i in 10:
		for side in [-1.0, 1.0]:
			var sf := MeshInstance3D.new()
			var sfm := BoxMesh.new()
			sfm.size = Vector3(9.6, 0.52, 0.55)
			sf.mesh = sfm
			sf.material_override = stand_mat
			sf.position = Vector3(side * 7.2, 0.26 + i * 0.52, 6.10 + i * 0.55)
			sf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_world.add_child(sf)
			_stand_slots.append(sf.position + Vector3(randf_range(-3.6, 3.6), 0.55, 0.0))
	# nine flags of the crowd's countries, hanging on the ring-side wall
	# Egypt in the middle of the row, the rest spaced out from it
	var flag_files := ["Iraq", "Syria", "Turkey", "Egypt", "Saudi_Arabia", "Libya", "Jordan", "Lebanon", "Algeria"]
	# Egypt sits at the centre index; the row is spaced out from it either side,
	# so dropping or adding a flag keeps Egypt dead centre
	var eg_i := flag_files.find("Egypt")
	var flag_x: Array = []
	for fi in flag_files.size():
		flag_x.append(float(fi - eg_i) * 0.645)
	for fi in flag_files.size():
		var ftex: Texture2D = load("res://assets/flags/" + str(flag_files[fi]) + ".png")
		if ftex == null:
			continue
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = ftex
		fmat.roughness = 0.95
		fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var fw := 0.56
		var fh := 0.35
		var cols := 8
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var x0: float = float(flag_x[fi])
		for cxi in cols:
			var u0: float = float(cxi) / float(cols)
			var u1: float = float(cxi + 1) / float(cols)
			var xa: float = x0 - fw * 0.5 + fw * u0
			var xb: float = x0 - fw * 0.5 + fw * u1
			# the hem sags between the top corners
			var sag_a: float = 0.055 * sin(PI * u0)
			var sag_b: float = 0.055 * sin(PI * u1)
			var ya: float = 1.70 + fh * 0.5
			var yb: float = 1.70 - fh * 0.5 - sag_a
			var yb2: float = 1.70 - fh * 0.5 - sag_b
			var p00 := Vector3(xa, ya, -5.40 + 0.02 * sin(PI * u0))
			var p10 := Vector3(xb, ya, -5.40 + 0.02 * sin(PI * u1))
			var p01 := Vector3(xa, yb, -5.40 + 0.035 * sin(PI * u0))
			var p11 := Vector3(xb, yb2, -5.40 + 0.035 * sin(PI * u1))
			for v in [[p00, Vector2(u0, 0.0)], [p10, Vector2(u1, 0.0)], [p11, Vector2(u1, 1.0)],
					[p00, Vector2(u0, 0.0)], [p11, Vector2(u1, 1.0)], [p01, Vector2(u0, 1.0)]]:
				st.set_uv(v[1])
				st.add_vertex(v[0])
		st.generate_normals()
		var fl := MeshInstance3D.new()
		fl.mesh = st.commit()
		fl.material_override = fmat
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(fl)

	# the fourth side: seating climbing away above the ring-side wall
	for i in 8:
		var tw := MeshInstance3D.new()
		var twm := BoxMesh.new()
		twm.size = Vector3(14.6, 0.50, 0.56)
		tw.mesh = twm
		tw.material_override = stand_mat
		tw.position = Vector3(0, 4.05 + i * 0.50, -5.95 - i * 0.56)
		tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(tw)
		_stand_slots.append(tw.position + Vector3(randf_range(-5.4, 5.4), 0.45, 0.0))
	# the far seating is lit so the crowd reads as people, not dark blocks
	for lp in [Vector3(-4.4, 5.10, -4.20), Vector3(4.4, 5.10, -4.20)]:
		var cl := OmniLight3D.new()
		cl.position = lp
		cl.light_energy = 7.0
		cl.omni_range = 11.0
		cl.light_color = Color("ffe2bc")
		cl.shadow_enabled = false
		_world.add_child(cl)
	# the crowd itself: standing figures in every row, so the seating reads as
	# people at 9 to 13 m rather than as a speckled band
	_build_crowd_figures()
	# the ends: a bank behind the wall on each side of the aisle, and the corners
	for i in 10:
		for side in [-1.0, 1.0]:
			var se := MeshInstance3D.new()
			var sem := BoxMesh.new()
			sem.size = Vector3(0.55, 0.52, 4.6)
			se.mesh = sem
			se.material_override = stand_mat
			se.position = Vector3(side * (8.30 + i * 0.55), 0.26 + i * 0.52, -1.40)
			se.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_world.add_child(se)
			_stand_slots.append(se.position + Vector3(0.0, 0.55, randf_range(-1.8, 1.8)))

	# the room around the bowl: side walls, a front wall and a roof, so nothing
	# the camera turns to is empty space
	var shell_mat := StandardMaterial3D.new()
	shell_mat.albedo_color = Color("171b24")
	shell_mat.roughness = 1.0
	for sh in [Vector4(-13.4, 6.0, -1.4, 0), Vector4(13.4, 6.0, -1.4, 0),
			Vector4(0, 6.0, 13.6, 1), Vector4(0, 12.4, -1.4, 2)]:
		var shm := MeshInstance3D.new()
		var shb := BoxMesh.new()
		if sh.w == 0.0:
			shb.size = Vector3(0.4, 12.4, 30.0)
		elif sh.w == 1.0:
			shb.size = Vector3(27.2, 12.4, 0.4)
		else:
			shb.size = Vector3(27.2, 0.4, 30.0)
		shm.mesh = shb
		shm.material_override = shell_mat
		shm.position = Vector3(sh.x, sh.y, sh.z)
		shm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(shm)

	# crowd camera flashes: a pool of small bright points in the stands that pop
	# for a fraction of a second, staggered, heaviest during the entrance
	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.10
	_flash_mesh.height = 0.20
	_flash_mesh.radial_segments = 8
	_flash_mesh.rings = 4
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.98, 0.92, 1.0)
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.no_depth_test = false
	for slot in _stand_slots:
		var fn := MeshInstance3D.new()
		fn.mesh = _flash_mesh
		fn.material_override = _flash_mat
		fn.position = slot
		fn.visible = false
		fn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(fn)
		_flashes.append({"node": fn, "t": 0.0})


	# eleven lines painted around the hall, in the language the game is set to
	var wl_txt := FileAccess.open("res://data/wall_lines.json", FileAccess.READ)
	if wl_txt != null:
		var wl_parsed: Variant = JSON.parse_string(wl_txt.get_as_text())
		wl_txt.close()
		if typeof(wl_parsed) == TYPE_DICTIONARY:
			for ln in wl_parsed.get("lines", []):
				var d: Dictionary = ln
				var txt: String = str(d.get(App.lang, d.get("en", "")))
				if txt == "":
					continue
				var lb := Label3D.new()
				lb.text = txt
				lb.font = UI.font_hand()
				# scripts differ in how tall a glyph sits for a given point size:
				# even them out so a line reads the same size in every language
				var lscale := 1.0
				if App.lang == "zh":
					lscale = 0.85
				elif App.lang == "hi":
					lscale = 0.62
				lb.font_size = int(round(float(d.get("size", 48)) * lscale))
				lb.pixel_size = 0.0042
				# near-black paint straight on the brick: no glow, no outline
				lb.modulate = Color(0.06, 0.05, 0.045)
				lb.outline_size = 0
				lb.shaded = true
				lb.double_sided = false
				# a hand does not write level: tilt each line a little
				var tilt: float = float(d.get("tilt", 0.0))
				var pp: Array = d.get("pos", [0, 5, -9])
				var rr: Array = d.get("rot", [0, 0, 0])
				# a line that runs wider than the wall reads as a block instead:
				# break it near the middle at a word gap or a comma
				var wtw: float = lb.font.get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.font_size).x * lb.pixel_size
				if wtw > 7.4:
					var mid: int = int(lb.text.length() / 2)
					var best: int = -1
					for ch in [" ", "，", "،", "、"]:
						var k: int = lb.text.find(ch, maxi(1, mid - 9))
						if k > 0 and k < lb.text.length() - 3 and (best < 0 or absi(k - mid) < absi(best - mid)):
							best = k
					if best < 0:
						best = mid
					lb.text = lb.text.substr(0, best + 1) + "\n" + lb.text.substr(best + 1)
				lb.position = Vector3(float(pp[0]), float(pp[1]), float(pp[2]))
				lb.rotation = Vector3(deg_to_rad(float(rr[0])), deg_to_rad(float(rr[1])), deg_to_rad(float(rr[2]) + tilt))
				_world.add_child(lb)

	# hit spark: a small emissive pop parented to the striking fist, gone in ~0.1 s
	var sm := SphereMesh.new()
	sm.radius = 0.10
	sm.height = 0.20
	sm.radial_segments = 16
	sm.rings = 8
	_spark_mesh = sm
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(1.0, 0.66, 0.06, 1.0)
	_spark_mat.no_depth_test = true
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD

	# blood: droplet spray at the impact, then spatter that stays on the mat
	var bm := SphereMesh.new()
	bm.radius = 0.5
	bm.height = 1.0
	bm.radial_segments = 6
	bm.rings = 3
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(0.36, 0.015, 0.015)
	bmat.vertex_color_use_as_albedo = true
	bm.material = bmat
	_blood = CPUParticles3D.new()
	_blood.emitting = false
	_blood.one_shot = true
	_blood.amount = 55
	_blood.lifetime = 0.70
	_blood.explosiveness = 1.0
	_blood.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_blood.emission_sphere_radius = 0.035
	_blood.direction = Vector3(1, 0.25, 0)
	_blood.spread = 55.0
	_blood.initial_velocity_min = 1.8
	_blood.initial_velocity_max = 4.2
	_blood.gravity = Vector3(0, -9.8, 0)
	_blood.damping_min = 0.6
	_blood.damping_max = 1.6
	_blood.scale_amount_min = 0.008
	_blood.scale_amount_max = 0.030
	_blood.mesh = bm
	_world.add_child(_blood)

	var dm := CylinderMesh.new()
	dm.top_radius = 1.0
	dm.bottom_radius = 1.0
	dm.height = 0.002
	dm.radial_segments = 10
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.34, 0.02, 0.02, 0.97)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.roughness = 0.4
	dm.material = dmat
	_spatter_mesh = dm
	for i in 60:
		var mi := MeshInstance3D.new()
		mi.mesh = dm
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(mi)
		_spatter.append(mi)

	# fighters
	var knight_scene: PackedScene = load("res://assets/fight/Maria.glb")
	var barb_scene: PackedScene = load("res://assets/fight/Maria.glb")
	_p_node = knight_scene.instantiate()
	_a_node = barb_scene.instantiate()
	_world.add_child(_p_node)
	_world.add_child(_a_node)
	# Maria is a 1.75 m Mixamo character; the old auto-fit measured her AABB in the
	# wrong space (it produced a 444x scale), so scale her directly to the 1.62 m slot.
	_p_node.scale = Vector3(0.926, 0.926, 0.926)
	_a_node.scale = Vector3(0.926, 0.926, 0.926)
	_p_anim = _p_node.find_child("AnimationPlayer", true, false)
	_a_anim = _a_node.find_child("AnimationPlayer", true, false)
	_mix_lib(_p_anim)
	_mix_lib(_a_anim)
	_play_p("Idle", true)
	_play_a("Idle", true)
	_clear_spatter()
	_p_spark = _attach_spark(_p_node)
	_a_spark = _attach_spark(_a_node)

	# camera framed for a portrait phone
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.position = CAM_HOME
	cam.look_at_from_position(cam.position, Vector3(0, 1.14, 0), Vector3.UP)
	cam.current = true
	_world.add_child(cam)
	_cam = cam

	_sync_models()
	_make_audio()

func _mat_texture() -> ImageTexture:
	# woven mat: dark cloth, faint weave, gold rings and a centre mark
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var weave := 0.008 if ((x / 4) % 2 == (y / 4) % 2) else -0.008
			var c := Color(0.085 + weave, 0.10 + weave, 0.145 + weave)
			var dx := (float(x) - n * 0.5) / (n * 0.5)
			var dy := (float(y) - n * 0.5) / (n * 0.5)
			var r := sqrt(dx * dx + dy * dy)
			if absf(r - 0.20) < 0.010:
				c = Color(0.34, 0.28, 0.14)
			if r < 0.018:
				c = Color(0.40, 0.33, 0.16)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


# solid geometry the crowd must never intersect: xmin, xmax, ymin, ymax, zmin, zmax
const CROWD_SOLIDS := [
	[-7.30, 7.30, -0.10, 3.90, -5.78, -5.42],       # the brick wall in front of the far seating
	[-13.62, -13.18, -0.10, 12.40, -16.60, 13.80],  # left room wall
	[13.18, 13.62, -0.10, 12.40, -16.60, 13.80],    # right room wall
	[-3.34, 3.34, -0.10, 1.36, -1.94, 3.54],        # ring posts, ropes and the barrier line
]
const CROWD_RAD := 0.36

func _crowd_clear(p: Vector3) -> bool:
	# footprint test: a body of radius CROWD_RAD standing at p, 1.85 m tall, must
	# sit clear of every solid with the margin already in CROWD_RAD
	for s in CROWD_SOLIDS:
		if p.x > float(s[0]) - CROWD_RAD and p.x < float(s[1]) + CROWD_RAD \
				and p.z > float(s[4]) - CROWD_RAD and p.z < float(s[5]) + CROWD_RAD \
				and p.y < float(s[3]) and p.y + 1.85 > float(s[2]):
			return false
	return true

func _build_crowd_figures() -> void:
	# the whole crowd is the CC0 low-poly pack: one visual language, no
	# procedural stand-ins. Rows are cut rather than mixed if the count hurts.
	var people: Array = []
	for nm in ["crowd_spectator_man_blue_tshirt", "crowd_spectator_man_gray_jacket",
			"crowd_spectator_man_green_jacket_bald", "crowd_spectator_man_red_shirt_cap",
			"crowd_spectator_man_navy_suit_tie", "crowd_spectator_man_green_jacket_jeans",
			"crowd_spectator_old_woman_headscarf", "crowd_spectator_man_red_tshirt_shorts",
			"crowd_spectator_man_white_polo", "crowd_spectator_man_white_tshirt_beard",
			"crowd_spectator_old_man_blue_polo", "crowd_spectator_old_man_green_tshirt_cap",
			"crowd_spectator_old_man_straw_hat", "crowd_spectator_old_woman_navy_blazer",
			"crowd_spectator_woman_green_polo", "crowd_spectator_woman_pink_tshirt",
			"crowd_spectator_woman_purple_jacket"]:
		people.append(nm)
	var clips := ["sentar", "sentar", "sentar", "sentar", "parado", "parado", "torcer", "torcer"]
	# every row is a bench run: "at" is the fixed coordinate, a..b the run along
	# the other axis, already pulled in by the body radius so nobody stands off
	# the end of a bench or in mid air
	var rows: Array = []
	# the two long sides: eight rows climbing away from the ring. Past the brick
	# wall the seating survives only beside the wall, never inside it.
	for i in 8:
		var zr: float = -4.40 - i * 0.55
		var ya: float = 0.52 + i * 0.52
		var xa: float = 2.75
		if zr < -5.20:
			xa = 7.85
		rows.append({"axis": "x", "y": ya, "at": zr, "a": xa, "b": 11.65, "face": 0.0, "step": 1.45})
		rows.append({"axis": "x", "y": ya, "at": zr, "a": -11.65, "b": -xa, "face": 0.0, "step": 1.45})
	# the far side, seated above the wall: this is the band the camera sees
	for i in 8:
		rows.append({"axis": "x", "y": 4.30 + i * 0.50, "at": -5.95 - i * 0.56, "a": -6.95, "b": 6.95, "face": 0.0, "step": 1.35})
	# the two ends: benches run away from the ring, so the rows run along z
	for i in 6:
		var ex: float = 8.30 + i * 0.55
		var ey: float = 0.52 + i * 0.52
		rows.append({"axis": "z", "y": ey, "at": -ex, "a": -3.30, "b": 0.50, "face": -PI * 0.5, "step": 1.30})
		rows.append({"axis": "z", "y": ey, "at": ex, "a": -3.30, "b": 0.50, "face": PI * 0.5, "step": 1.30})
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	var placed := 0
	var skipped := 0
	for r in rows:
		var a2: float = float(r["a"])
		var b2: float = float(r["b"])
		var span: float = b2 - a2
		var n2: int = maxi(1, int(span / float(r["step"])))
		for k2 in n2:
			if rng.randf() < 0.15:
				continue
			var u2: float = a2 + span * (float(k2) + 0.5 + rng.randf_range(-0.26, 0.26)) / float(n2)
			var pos: Vector3
			if str(r["axis"]) == "x":
				pos = Vector3(u2, float(r["y"]), float(r["at"]))
			else:
				pos = Vector3(float(r["at"]), float(r["y"]), u2)
			var cl: String = clips[rng.randi() % clips.size()]
			if cl == "sentar":
				pos += Vector3(0, -0.34, 0)
			if not _crowd_clear(pos):
				skipped += 1
				continue
			var scn: PackedScene = load("res://assets/crowd/" + str(people[rng.randi() % people.size()]) + ".glb")
			if scn == null:
				continue
			var inst: Node3D = scn.instantiate()
			inst.position = pos
			inst.rotation.y = float(r["face"]) + rng.randf_range(-0.18, 0.18)
			_world.add_child(inst)
			var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
			if ap != null and ap.has_animation(cl):
				ap.play(cl)
				ap.speed_scale = rng.randf_range(0.85, 1.15)
				ap.seek(rng.randf_range(0.0, 1.0), true)
			_darken_crowd(inst)
			placed += 1
	print("CROWD people=", placed, " skipped=", skipped)

func _darken_crowd(inst: Node3D) -> void:
	# the pack's own colours are bright: knock them down so the stands read as a
	# dim audience rather than a row of shirts
	var stack := [inst]
	while stack.size() > 0:
		var nd = stack.pop_back()
		if nd is MeshInstance3D:
			# keep the painted texture, pull its brightness down
			var base = nd.get_active_material(0)
			if base is StandardMaterial3D:
				var dim: StandardMaterial3D = base.duplicate()
				dim.albedo_color = Color(0.40, 0.38, 0.36)
				dim.roughness = 1.0
				nd.material_override = dim
			nd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in nd.get_children():
			stack.append(ch)

func _crowd_texture() -> ImageTexture:
	# a lit crowd: dark rows with scattered faces and shirts
	var w := 256
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for y in h:
		for x in w:
			img.set_pixel(x, y, Color(0.05, 0.06, 0.09))
	for row in 5:
		var yy := 4 + row * 9
		for i in 150:
			var px := rng.randi_range(0, w - 1)
			var py := yy + rng.randi_range(-2, 2)
			if py < 0 or py >= h:
				continue
			var tone := rng.randf_range(0.16, 0.48)
			var tint := rng.randf()
			var col := Color(tone * 0.9, tone * 0.8, tone * 0.7)
			if tint > 0.82:
				col = Color(tone, tone * 0.35, tone * 0.3)
			elif tint > 0.68:
				col = Color(tone * 0.4, tone * 0.6, tone)
			img.set_pixel(px, py, col)
	return ImageTexture.create_from_image(img)

# scale a character to a target height and sit its feet on the mat
func _fit_height(root: Node3D, target: float) -> void:
	var box := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.push_back(c)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			var local: AABB = mi.transform.affine_inverse() * AABB()
			var g: AABB = mi.global_transform * mi.get_aabb()
			# express in root space
			var rel: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
			var b: AABB = rel * mi.get_aabb()
			if first:
				box = b
				first = false
			else:
				box = box.merge(b)
	if first or box.size.y <= 0.001:
		return
	var k: float = target / box.size.y
	print("FIT ", root.name, " aabb=", box, " k=", k)
	root.scale = Vector3(k, k, k)
	root.position.y = -box.position.y * k

func _build_hud() -> void:
	var top := MarginContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_constant_override("margin_left", 16)
	top.add_theme_constant_override("margin_right", 16)
	top.add_theme_constant_override("margin_top", 26)
	add_child(top)
	var row := UI.hbox(10)
	top.add_child(row)

	var back := UI.icon_button("back", 40, false, UI.TXT, 18.0)
	back.pressed.connect(func(): show_screen_back())
	row.add_child(back)

	var bars := UI.hbox(8)
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bars)

	var left := _hp_block(App.t("fighter_p"), Color("f2b52e"), false)
	bars.add_child(left["root"])
	var mid := UI.vbox(0)
	mid.custom_minimum_size = Vector2(64, 0)
	var tl := UI.lab(str(int(FIGHT_TIME)), 26, UI.TXT, true)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lab = tl
	mid.add_child(tl)
	var rl := UI.lab(App.t("round_1"), 10, UI.MUTED)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(rl)
	bars.add_child(mid)
	var right := _hp_block(App.t("fighter_a"), Color("e0342f"), true)
	bars.add_child(right["root"])
	_p_bar = left["bar"]
	_a_bar = right["bar"]
	_p_guard_bar = left["guard"]
	_a_guard_bar = right["guard"]

	# controls
	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	pad.offset_top = -206
	pad.offset_bottom = -26
	pad.add_theme_constant_override("margin_left", 18)
	pad.add_theme_constant_override("margin_right", 18)
	pad.add_theme_constant_override("margin_bottom", 0)
	add_child(pad)
	_pad = pad
	var prow := UI.hbox(14)
	prow.layout_direction = Control.LAYOUT_DIRECTION_LTR
	pad.add_child(prow)

	# analog pad: drag anywhere in this area, the vector is the drag
	_stick = Stick.new()
	_stick.custom_minimum_size = Vector2(196, 196)
	prow.add_child(_stick)

	prow.add_child(UI.grow())

	var acts := UI.vbox(10)
	prow.add_child(acts)
	var atk_row := UI.hbox(8)
	acts.add_child(atk_row)
	atk_row.add_child(_hold_button(App.t("jab"), 78, true, func(v):
		if v:
			_atk_q = "jab"))
	atk_row.add_child(_hold_button(App.t("hook"), 78, false, func(v):
		if v:
			_atk_q = "hook"))
	atk_row.add_child(_hold_button(App.t("elbow"), 78, false, func(v):
		if v:
			_atk_q = "elbow"))
	acts.add_child(_hold_button(App.t("block"), 250, false, func(v): _block_held = v))

	# intro beat and combo counter
	_intro_lab = UI.lab("", 34, UI.GOLD, true)
	_intro_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_intro_lab.add_theme_constant_override("outline_size", 10)
	_intro_lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_intro_lab.visible = false
	# centred by geometry rather than by text alignment: an RTL Arabic label
	# centred by horizontal_alignment alone drifted left of the frame centre
	var intro_box := CenterContainer.new()
	intro_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	intro_box.offset_top = 690
	intro_box.offset_bottom = 790
	intro_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_box.add_child(_intro_lab)
	add_child(intro_box)

	_combo_lab = UI.lab("", 34, UI.GOLD, true)
	_combo_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combo_lab.add_theme_constant_override("outline_size", 8)
	_combo_lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_combo_lab.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_combo_lab.offset_top = 108
	_combo_lab.visible = false
	add_child(_combo_lab)

	# result overlay
	_result = Control.new()
	_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.07, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_TOP_WIDE)
	cc.offset_top = 150
	cc.offset_bottom = 480
	_result.add_child(cc)
	var card := UI.card(UI.CARD, 22, UI.LINE, 1, 22)
	card.custom_minimum_size = Vector2(340, 0)
	var cv := UI.vbox(12)
	_result_title = UI.lab("", 30, UI.GOLD, true)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_result_title)
	_result_sub = UI.lab("", 20, Color("cfd9ea"))
	_result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_result_sub)
	var again := UI.button(App.t("rematch"), UI.GOLD, Color("1a1405"), 18, 56, 16, true)
	again.pressed.connect(func(): reset_fight())
	cv.add_child(again)
	var home := UI.button(App.t("back_home"), UI.CARD2, UI.TXT, 16, 52, 14, false)
	home.pressed.connect(func(): show_screen_back())
	cv.add_child(home)
	UI.card_body(card).add_child(cv)
	cc.add_child(card)
	add_child(_result)

func _hp_block(name_txt: String, col: Color, right_side: bool) -> Dictionary:
	var root := UI.vbox(4)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm := UI.lab(name_txt, 12, UI.MUTED, true)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right_side else HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(nm)
	var bar := HPBar.new(col, right_side)
	root.add_child(bar)
	var gbar := GuardBar.new(right_side)
	root.add_child(gbar)
	return {"root": root, "bar": bar, "guard": gbar}

func _hold_button(txt: String, min_w: float, primary: bool, cb: Callable) -> Button:
	var bg := UI.GOLD if primary else Color("1b2333")
	var fg := Color("1a1405") if primary else UI.TXT
	var b := UI.button(txt, bg, fg, 17, 76, 18, true)
	b.custom_minimum_size = Vector2(min_w, 76)
	b.button_down.connect(func(): cb.call(true))
	b.button_up.connect(func(): cb.call(false))
	return b

const MIX_CLIPS := {"Jab": "Punching", "Hook": "Right_Hook", "Elbow": "Elbow_Punching", "Zombie": "Zombie_Punching",
	"HeadHit": "Head_Hit", "BlockIdle": "Standing_Block_Idle", "Death": "Death", "Walk": "Standing_Walk_Forward"}
# clips that play as a real loop at natural speed (the punches are re-timed instead)
const MIX_LOOPS := ["mix/BlockIdle", "mix/Walk"]
const MIX_PUNCH_SPEED := 2.6

func _mix_lib(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	var lib := AnimationLibrary.new()
	for key in MIX_CLIPS.keys():
		var sc: PackedScene = load("res://assets/fight/clips/" + str(MIX_CLIPS[key]) + ".glb")
		if sc == null:
			continue
		var inst: Node = sc.instantiate()
		var cap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
		if cap != null:
			for a in cap.get_animation_list():
				lib.add_animation(str(key), cap.get_animation(a))
				if str(MIX_CLIPS[key]) == "Punching":
					lib.add_animation("Jab_idle", cap.get_animation(a))
					lib.add_animation("BlockPose", cap.get_animation(a))
				if str(MIX_CLIPS[key]) == "Right_Hook":
					lib.add_animation("Guard", cap.get_animation(a))
		inst.free()
	ap.add_animation_library("mix", lib)

func _mix_name(n: String) -> String:
	match n:
		"jab":
			return "mix/Jab"
		"hook":
			return "mix/Hook"
		"elbow":
			return "mix/Elbow"
		"Blocking", "Idle":
			return "mix/BlockIdle"
		"Walking_A":
			return "mix/Walk"
		"Hit_A":
			return "mix/HeadHit"
		"Death_A":
			return "mix/Death"
		"Unarmed_Melee_Attack_Punch_A":
			return "mix/Jab"
		_:
			return n

# ---------------- animation ----------------
func _clip_ok(anim: AnimationPlayer, name: String) -> bool:
	return anim != null and anim.has_animation(name)

func _play_p(name: String, loop: bool, spd: float = MIX_PUNCH_SPEED) -> void:
	var key := _mix_name(name)
	if _p_clip == key or _p_anim == null:
		return
	if name == "Death_A" and not _clip_ok(_p_anim, key):
		_p_clip = key
		var tw := create_tween()
		tw.tween_property(_p_node, "rotation_degrees:x", -78.0, 0.55)
		return
	if not _clip_ok(_p_anim, key):
		return
	var loop_clip: bool = MIX_LOOPS.has(key)
	var a := _p_anim.get_animation(key)
	a.loop_mode = Animation.LOOP_LINEAR if (loop and loop_clip) else Animation.LOOP_NONE
	_p_anim.play(key)
	if loop_clip:
		_p_anim.speed_scale = 1.0
	elif key.begins_with("mix/"):
		_p_anim.speed_scale = spd
	else:
		_p_anim.speed_scale = 1.0
	_p_anim.seek(0.0, true)
	_p_clip = key

func _play_a(name: String, loop: bool, spd: float = MIX_PUNCH_SPEED) -> void:
	var key := _mix_name(name)
	if _a_clip == key or _a_anim == null:
		return
	if name == "Death_A" and not _clip_ok(_a_anim, key):
		_a_clip = key
		var tw := create_tween()
		tw.tween_property(_a_node, "rotation_degrees:x", -78.0, 0.55)
		return
	if not _clip_ok(_a_anim, key):
		return
	var loop_clip: bool = MIX_LOOPS.has(key)
	var a := _a_anim.get_animation(key)
	a.loop_mode = Animation.LOOP_LINEAR if (loop and loop_clip) else Animation.LOOP_NONE
	_a_anim.play(key)
	if loop_clip:
		_a_anim.speed_scale = 1.0
	elif key.begins_with("mix/"):
		_a_anim.speed_scale = spd
	else:
		_a_anim.speed_scale = 1.0
	_a_anim.seek(0.0, true)
	_a_clip = key

# ---------------- simulation ----------------
func reset_fight() -> void:
	p_hp = p_max_hp
	a_hp = a_max_hp
	p_x = -1.0
	a_x = 1.0
	p_z = 0.0
	a_z = 0.0
	p_state = "idle"
	a_state = "idle"
	p_t = 0.0
	a_t = 0.0
	p_cd = 0.0
	a_cd = 0.0
	p_hit_done = false
	a_hit_done = false
	p_block = false
	a_block = false
	p_atk = "jab"
	a_atk = "jab"
	p_swings = 0
	a_seen_swing = 0
	_rng.seed = 20261216
	p_dead_t = 0.0
	hitstop = 0.0
	shake = 0.0
	_cam_x = 0.0
	_cam_z = CAM_HOME.z
	settle = 0.9
	ko_zoom = 0.0
	if _cam != null:
		_cam.position = CAM_HOME
		_cam.fov = CAM_FOV
	entrance = ENTRANCE_TIME
	_entrance_sfx = false
	intro = 1.8
	combo = 0
	combo_t = 0.0
	if _intro_lab != null:
		_intro_lab.visible = false
	if _combo_lab != null:
		_combo_lab.visible = false
	if _cam != null:
		_cam.position = CAM_HOME
		_cam.fov = CAM_FOV
	timer = FIGHT_TIME
	over = false
	won = false
	end_reason = ""
	_p_clip = ""
	_a_clip = ""
	_play_p("Idle", true)
	_play_a("Idle", true)
	_p_spark = _attach_spark(_p_node)
	_a_spark = _attach_spark(_a_node)
	if _result != null:
		_result.visible = false
	_sync_models()
	_sync_hud()

func _process(delta: float) -> void:
	if driven:
		return
	step(delta, _input_move(), _atk_q, _block_held)
	_atk_q = ""

func _input_move() -> Vector2:
	if use_test_move:
		return test_move
	if _stick == null:
		return Vector2.ZERO
	return _stick.vec

func step(dt: float, move: Vector2, atk: String, block: bool) -> void:
	if over:
		_tick_dead(dt)
		return
	shake = maxf(0.0, shake - dt * 0.55)
	settle = maxf(0.0, settle - dt * 0.75)
	if _pad != null:
		_pad.visible = true
	if intro > 0.0:
		# the round does not start until the intro beat has played
		if not _ann_fight_done:
			_ann_fight_done = true
			if _ann.has("fight"):
				_ann["fight"].play()
		intro = maxf(0.0, intro - dt)
		if _intro_lab != null:
			_intro_lab.visible = true
			_intro_lab.text = App.t("round_1") if intro > 0.62 else App.t("fight_go")
			_intro_lab.modulate.a = clampf(intro / 0.30, 0.0, 1.0)
			_intro_lab.modulate.a = clampf(intro / 0.35, 0.0, 1.0) if intro < 0.62 else 1.0
		if intro == 0.0 and _intro_lab != null:
			_intro_lab.visible = false
		_tick_flashes(dt, 14.0)
		_sync_models()
		_sync_hud()
		return
	if combo_t > 0.0:
		combo_t = maxf(0.0, combo_t - dt)
		if combo_t == 0.0:
			combo = 0
	if _combo_lab != null:
		_combo_lab.visible = combo >= 2
		if combo >= 2:
			_combo_lab.text = "%s x%d" % [App.t("combo"), combo]
	if hitstop > 0.0:
		# impact freeze: the whole fight holds for a few frames, the camera keeps shaking
		hitstop = maxf(0.0, hitstop - dt)
		_sync_models()
		_sync_hud()
		return
	_tick_flashes(dt, 5.0)
	_call_cd = maxf(0.0, _call_cd - dt)
	if p_state == "idle" and a_state == "idle":
		_idle_t += dt
		if _idle_t > 2.2:
			_idle_t = 0.0
			_crowd_call(false)
	else:
		_idle_t = 0.0
	timer = maxf(0.0, timer - dt)
	p_cd = maxf(0.0, p_cd - dt)
	a_cd = maxf(0.0, a_cd - dt)

	# ---- player ----
	match p_state:
		"attack":
			p_vel = p_vel.move_toward(Vector2.ZERO, DECEL * dt)
			var pa: Dictionary = ATTACKS[p_atk]
			p_t += dt
			p_lunge = float(pa["lunge"]) * sin(PI * clampf(p_t / float(pa["total"]), 0.0, 1.0))
			if not p_hit_done and p_t >= float(pa["startup"]) and p_t <= float(pa["startup"]) + float(pa["active"]):
				if _dist2(p_x, p_z, a_x, a_z) <= RANGE + float(pa["reach"]) and a_state != "dead":
					_land_hit(true)
			if p_t >= float(pa["total"]):
				if not p_hit_done:
					# over-extended: a whiffed heavy swing leaves them open
					p_whiff = float(pa["whiff"])
					p_cd = maxf(p_cd, p_whiff)
				p_state = "idle"
				p_t = 0.0
		"hit":
			p_lunge = 0.0
			p_vel = p_vel.move_toward(Vector2.ZERO, DECEL * dt)
			p_t += dt
			if p_t >= p_stun_len:
				p_state = "idle"
				p_t = 0.0
		"dead":
			p_lunge = 0.0
			p_vel = p_vel.move_toward(Vector2.ZERO, DECEL * dt)
			p_dead_t += dt
		_:
			p_lunge = 0.0
			p_block = block
			if atk != "" and p_cd <= 0.0 and p_whiff <= 0.0:
				p_atk = atk
				p_state = "attack"
				p_t = 0.0
				p_cd = float(ATTACKS[p_atk]["cd"])
				p_hit_done = false
				p_swings += 1
				swings_by["p_" + p_atk] = int(swings_by.get("p_" + p_atk, 0)) + 1
				_play_p(p_atk, false, float(ATTACKS[p_atk]["speed"]))
				_sfx_play("whiff")
			elif block:
				p_state = "block"
				_play_p("Blocking", true)
			elif move.length() > 0.06:
				p_state = "walk"
				var mv := move.limit_length(1.0)
				p_vel = p_vel.move_toward(mv * p_speed, ACCEL * dt)
				_play_p_walk(p_vel.length())
			else:
				p_state = "idle"
				p_vel = p_vel.move_toward(Vector2.ZERO, DECEL * dt)
				if p_vel.length() > 0.26:
					_play_p_walk(p_vel.length())
				else:
					_play_p("Idle", true)

	# ---- opponent AI ----
	var gapv := Vector2(a_x - p_x, a_z - p_z)
	var dist := gapv.length()
	match a_state:
		"attack":
			a_vel = a_vel.move_toward(Vector2.ZERO, DECEL * dt)
			var aa: Dictionary = ATTACKS[a_atk]
			a_t += dt
			a_lunge = float(aa["lunge"]) * sin(PI * clampf(a_t / float(aa["total"]), 0.0, 1.0))
			if not a_hit_done and a_t >= float(aa["startup"]) and a_t <= float(aa["startup"]) + float(aa["active"]):
				if _dist2(p_x, p_z, a_x, a_z) <= RANGE + float(aa["reach"]) and p_state != "dead":
					_land_hit(false)
			if a_t >= float(aa["total"]):
				if not a_hit_done:
					a_whiff = float(aa["whiff"])
					a_cd = maxf(a_cd, a_whiff)
				a_state = "idle"
				a_t = 0.0
		"block":
			a_lunge = 0.0
			a_t += dt
			a_block = true
			if a_t >= 0.44:
				a_state = "idle"
				a_t = 0.0
				a_block = false
		"hit":
			a_lunge = 0.0
			a_block = false
			a_vel = a_vel.move_toward(Vector2.ZERO, DECEL * dt)
			a_t += dt
			if a_t >= a_stun_len:
				a_state = "idle"
				a_t = 0.0
		"dead":
			pass
		_:
			if p_state == "dead":
				a_state = "idle"
				a_block = false
				_play_a("Idle", true)
			elif p_swings != a_seen_swing:
				# acknowledge every swing once, so the roll cannot repeat frame after frame
				a_seen_swing = p_swings
				if dist <= RANGE + 0.12 and _rng.randf() < AI_BLOCK_CHANCE:
					a_state = "block"
					a_t = 0.0
					a_block = true
					_play_a("Blocking", true)
				else:
					a_state = "idle"
					a_block = false
					_play_a("Idle", true)
			elif dist > RANGE - 0.10:
				# close on the player in two dimensions, not along a lane
				var dirv := gapv.normalized() if dist > 0.001 else Vector2(1, 0)
				a_vel = a_vel.move_toward(-dirv * a_speed, ACCEL * dt)
				a_state = "walk"
				a_block = false
				_play_a_walk(a_vel.length())
			elif a_cd <= 0.0:
				a_atk = _ai_pick(dist)
				a_state = "attack"
				a_t = 0.0
				a_block = false
				a_cd = float(ATTACKS[a_atk]["cd"]) * A_CD_SCALE
				a_hit_done = false
				swings_by["a_" + a_atk] = int(swings_by.get("a_" + a_atk, 0)) + 1
				_play_a(a_atk, false, float(ATTACKS[a_atk]["speed"]))
				_sfx_play("whiff")
			else:
				a_state = "idle"
				a_block = false
				a_vel = a_vel.move_toward(Vector2.ZERO, DECEL * dt)
				if a_vel.length() > 0.26:
					_play_a_walk(a_vel.length())
				else:
					_play_a("Idle", true)

	# ---- integrate momentum and knockback once, then the ropes ----
	p_x += (p_vel.x + p_kb.x) * dt
	p_z += (p_vel.y + p_kb.y) * dt
	a_x += (a_vel.x + a_kb.x) * dt
	a_z += (a_vel.y + a_kb.y) * dt
	p_kb = p_kb.move_toward(Vector2.ZERO, KB_DECEL * dt)
	a_kb = a_kb.move_toward(Vector2.ZERO, KB_DECEL * dt)
	p_whiff = maxf(0.0, p_whiff - dt)
	a_whiff = maxf(0.0, a_whiff - dt)
	p_guard_flash = maxf(0.0, p_guard_flash - dt)
	a_guard_flash = maxf(0.0, a_guard_flash - dt)
	if p_state != "block":
		p_guard = minf(GUARD_MAX, p_guard + GUARD_REGEN * dt)
	if a_state != "block":
		a_guard = minf(GUARD_MAX, a_guard + GUARD_REGEN * dt)
	# facing turns at a limited rate rather than snapping to the opponent
	p_face_cur = _turn_to(p_face_cur, atan2(a_x - p_x, a_z - p_z), TURN_RATE * dt)
	a_face_cur = _turn_to(a_face_cur, atan2(p_x - a_x, p_z - a_z), TURN_RATE * dt)
	# the ropes are the edge of the stage: they stop you, then push back a little
	if p_x > RING_X or p_x < -RING_X:
		p_x = clampf(p_x, -RING_X, RING_X)
		if absf(p_vel.x) + absf(p_kb.x) > 0.05:
			rope_hits += 1
			settle = maxf(settle, 0.12)
		p_vel.x = -p_vel.x * ROPE_BOUNCE
		p_kb.x = -p_kb.x * ROPE_BOUNCE
	if a_x > RING_X or a_x < -RING_X:
		a_x = clampf(a_x, -RING_X, RING_X)
		a_vel.x = -a_vel.x * ROPE_BOUNCE
		a_kb.x = -a_kb.x * ROPE_BOUNCE
	if p_z < RING_ZF or p_z > RING_ZN:
		p_z = clampf(p_z, RING_ZF, RING_ZN)
		if absf(p_vel.y) + absf(p_kb.y) > 0.05:
			rope_hits += 1
			settle = maxf(settle, 0.12)
		p_vel.y = -p_vel.y * ROPE_BOUNCE
		p_kb.y = -p_kb.y * ROPE_BOUNCE
	if a_z < RING_ZF or a_z > RING_ZN:
		a_z = clampf(a_z, RING_ZF, RING_ZN)
		a_vel.y = -a_vel.y * ROPE_BOUNCE
		a_kb.y = -a_kb.y * ROPE_BOUNCE

	var gap_now: float = _dist2(p_x, p_z, a_x, a_z)
	if gap_now < MIN_GAP:
		# bodies meeting: penetration resolves as a soft push and bleeds momentum,
		# so contact reads as mass rather than as two objects refusing to overlap
		var away := Vector2(a_x - p_x, a_z - p_z)
		away = away.normalized() if away.length() > 0.001 else Vector2(1, 0)
		var push: float = (MIN_GAP - gap_now) * minf(1.0, 12.0 * dt) * 0.5
		a_x += away.x * push
		a_z += away.y * push
		p_x -= away.x * push
		p_z -= away.y * push
		p_vel *= 0.94
		a_vel *= 0.94
	if _dist2(p_x, p_z, a_x, a_z) < MIN_SEP:
		var mid := Vector2((a_x + p_x) * 0.5, (a_z + p_z) * 0.5)
		var away2 := Vector2(a_x - p_x, a_z - p_z)
		away2 = away2.normalized() if away2.length() > 0.001 else Vector2(1, 0)
		a_x = mid.x + away2.x * MIN_SEP * 0.5
		a_z = mid.y + away2.y * MIN_SEP * 0.5
		p_x = mid.x - away2.x * MIN_SEP * 0.5
		p_z = mid.y - away2.y * MIN_SEP * 0.5

	if p_hp <= 0.0 and p_state != "dead":
		p_state = "dead"
		p_dead_t = 0.0
		_play_p("Death_A", false, 1.0)
		_end(false, "ko")
	if a_hp <= 0.0 and a_state != "dead":
		a_state = "dead"
		_play_a("Death_A", false, 1.0)
		_end(true, "ko")
	if timer <= 0.0 and not over:
		if p_hp == a_hp:
			_end(false, "draw")
		else:
			_end(p_hp > a_hp, "time")

	_sync_models()
	_sync_hud()

func _turn_to(cur: float, want: float, max_step: float) -> float:
	var d: float = wrapf(want - cur, -PI, PI)
	if absf(d) <= max_step:
		return want
	return cur + signf(d) * max_step

func _play_p_walk(spd: float) -> void:
	_play_p("Walking_A", true)
	if _p_anim != null:
		_p_anim.speed_scale = clampf(spd / WALK_BASE, 0.85, 2.60)

func _play_a_walk(spd: float) -> void:
	_play_a("Walking_A", true)
	if _a_anim != null:
		_a_anim.speed_scale = clampf(spd / WALK_BASE, 0.85, 2.60)

func _dist2(ax: float, az: float, bx: float, bz: float) -> float:
	return Vector2(ax - bx, az - bz).length()

func _ai_pick(dist: float) -> String:
	var close_ok: bool = dist <= RANGE + float(ATTACKS["elbow"]["reach"]) + 0.01
	var hook_ok: bool = dist <= RANGE + float(ATTACKS["hook"]["reach"]) + 0.01
	var r: float = _rng.randf()
	if close_ok and r < 0.40:
		return "elbow"
	if hook_ok and r < 0.75:
		return "hook"
	return "jab"

func _tick_dead(_dt: float) -> void:
	pass

func _land_hit(by_player: bool) -> void:
	if by_player:
		var hk: String = "p_" + p_atk + ("_blocked" if a_block else "_land")
		hits_by[hk] = int(hits_by.get(hk, 0)) + 1
		p_hit_done = true
		var dmg := p_damage * float(ATTACKS[p_atk]["dmg"]) * (0.45 if a_block else 1.0)

		a_hp = maxf(0.0, a_hp - dmg)
		var kd := Vector2(a_x - p_x, a_z - p_z)
		kd = kd.normalized() if kd.length() > 0.001 else Vector2(1, 0)
		# force follows the weight of the blow, not a flat nudge
		a_kb = kd * float(ATTACKS[p_atk]["kb"]) * (0.30 if a_block else 1.0)
		if a_block:
			# a blocked hit still costs guard and still moves the blocker
			a_guard = maxf(0.0, a_guard - GUARD_COST * float(ATTACKS[p_atk]["dmg"]))
		if a_hp > 0.0:
			a_state = "hit"
			a_t = 0.0
			a_stun_len = float(ATTACKS[p_atk]["stun"]) * (0.45 if a_block else 1.0)
			if a_block and a_guard <= 0.0:
				# guard broken: the arms come down and the beat lasts longer
				a_guard = GUARD_MAX * 0.35
				a_block = false
				a_stun_len = 0.62
				a_guard_flash = 0.60
				a_kb = kd * float(ATTACKS[p_atk]["kb"]) * 0.9
			_play_a("Hit_A", false)
		var w: float = 0.45 if a_block else 1.0
		hitstop = float(ATTACKS[p_atk]["hitstop"]) * w
		shake = float(ATTACKS[p_atk]["shake"]) * w
		if not a_block:
			combo += 1
			combo_t = 1.7
		_sfx_play("block" if a_block else "hit")
		var c0: Vector3 = _flash_at_contact(0, a_block)
		if c0 == Vector3.ZERO:
			c0 = _a_node.global_position + Vector3(0, 1.38, 0.28)
		_dmg_popup_at(dmg, c0, Color("ffd479") if not a_block else Color("9fc4ff"), a_block)
	else:
		var hk2: String = "a_" + a_atk + ("_blocked" if p_block else "_land")
		hits_by[hk2] = int(hits_by.get(hk2, 0)) + 1
		a_hit_done = true
		var dmg2 := a_damage * float(ATTACKS[a_atk]["dmg"]) * (0.45 if p_block else 1.0)

		p_hp = maxf(0.0, p_hp - dmg2)
		var kd2 := Vector2(p_x - a_x, p_z - a_z)
		kd2 = kd2.normalized() if kd2.length() > 0.001 else Vector2(1, 0)
		p_kb = kd2 * float(ATTACKS[a_atk]["kb"]) * (0.30 if p_block else 1.0)
		if p_block:
			p_guard = maxf(0.0, p_guard - GUARD_COST * float(ATTACKS[a_atk]["dmg"]))
		if p_hp > 0.0:
			p_state = "hit"
			p_t = 0.0
			p_stun_len = float(ATTACKS[a_atk]["stun"]) * (0.45 if p_block else 1.0)
			if p_block and p_guard <= 0.0:
				p_guard = GUARD_MAX * 0.35
				p_block = false
				p_stun_len = 0.62
				p_guard_flash = 0.60
				p_kb = kd2 * float(ATTACKS[a_atk]["kb"]) * 0.9
			_play_p("Hit_A", false)
		var w2: float = 0.45 if p_block else 1.0
		hitstop = float(ATTACKS[a_atk]["hitstop"]) * w2
		shake = float(ATTACKS[a_atk]["shake"]) * w2
		combo = 0
		combo_t = 0.0
		_sfx_play("block" if p_block else "hit")
		var c1: Vector3 = _flash_at_contact(1, p_block)
		if c1 == Vector3.ZERO:
			c1 = _p_node.global_position + Vector3(0, 1.38, 0.28)
		_dmg_popup_at(dmg2, c1, Color("ff6b6b") if not p_block else Color("9fc4ff"), p_block)

func _attach_spark(node: Node3D) -> MeshInstance3D:
	if node == null or _spark_mesh == null:
		return null
	var sk := node.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return null
	var idx := -1
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).ends_with("RightHand"):
			idx = i
			break
	if idx < 0:
		return null
	var sp := MeshInstance3D.new()
	sp.mesh = _spark_mesh
	sp.material_override = _spark_mat.duplicate()
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.visible = false
	sp.set_meta("sk", sk)
	sp.set_meta("bi", idx)
	_world.add_child(sp)
	return sp

# keep each spark glued to its fist in world space (bone scales do not apply)
func _follow_sparks() -> void:
	for sp in [_p_spark, _a_spark]:
		if sp == null or not is_instance_valid(sp) or not sp.visible:
			continue
		var sk: Skeleton3D = sp.get_meta("sk")
		var bi: int = sp.get_meta("bi")
		if sk == null or bi < 0:
			continue
		sp.global_position = sk.global_transform * sk.get_bone_global_pose(bi).origin

func _flash_at_contact(which: int, blocked: bool) -> Vector3:
	var sp: MeshInstance3D = _p_spark if which == 0 else _a_spark
	if sp == null:
		return Vector3.ZERO
	# the damage window now opens on the fist's measured peak, so the bone is
	# already extended here: the contact point is read at the hit instant
	if is_instance_valid(sp):
		var hsk: Skeleton3D = sp.get_meta("sk")
		var hbi: int = sp.get_meta("bi")
		var hp: Vector3 = hsk.global_transform * hsk.get_bone_global_pose(hbi).origin
		var attacker_x: float = p_x if which == 0 else a_x
		var defender_x: float = a_x if which == 0 else p_x
		var atk_node: Node3D = _p_node if which == 0 else _a_node
		var dfd_node: Node3D = _a_node if which == 0 else _p_node
		var ap: Vector3 = atk_node.global_position
		var dp: Vector3 = dfd_node.global_position
		var dir: Vector3 = (dp - ap).normalized()
		var contact: Vector3 = hp + dir * 0.06
		print("CONTACT sep=", "%.3f" % ap.distance_to(dp), " fist_to_defender=", "%.3f" % absf(hp.x - dp.x), " contact=", contact, " blocked=", blocked)
		if blocked:
			_block_flash(contact)
		else:
			_blood_burst(contact, dir)
			_spatter_at(dp, 5)
		return contact
	return Vector3.ZERO

func _dmg_popup(amount: float, target: Node3D, col: Color, blocked: bool) -> void:
	# kept for probes: place a number above a node
	if target == null or _cam == null:
		return
	_dmg_popup_at(amount, target.global_position + Vector3(0, 1.38, 0.28), col, blocked)

func _dmg_popup_at(amount: float, p3: Vector3, col: Color, blocked: bool) -> void:
	# damage numbers are HUD text placed at the projected contact point: crisp at any
	# distance and always readable over the arena
	if _cam == null:
		return
	var sp: Vector2 = _cam.unproject_position(p3)
	var l := UI.lab(str(int(round(amount))), 30, col, true)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.position = sp - Vector2(18, 34)
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 52, 0.55)
	tw.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.25)
	tw.chain().tween_callback(func(): l.queue_free())

func _block_flash(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _spark_mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.72, 0.86, 1.0, 0.9)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1.5, 1.5, 1.5)
	_world.add_child(mi)
	mi.global_position = at
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3(2.8, 2.8, 2.8), 0.20)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.20)
	tw.tween_callback(func(): mi.queue_free())

func _blood_burst(at: Vector3, dir: Vector3) -> void:
	if _blood == null:
		return
	_blood.global_position = at
	_blood.direction = (dir + Vector3(0, 0.45, 0.3)).normalized()
	_blood.restart()
	_blood.emitting = true

# one stain per hit: overlapping blobs near the feet plus a few droplets thrown wider
func _spatter_at(center: Vector3, n: int) -> void:
	var cx: float = center.x + randf_range(-0.16, 0.16)
	var cz: float = center.z + randf_range(0.28, 0.62)
	for k in (n + 2):
		if _spatter.is_empty():
			return
		var m: MeshInstance3D = _spatter[_spatter_i]
		_spatter_i = (_spatter_i + 1) % _spatter.size()
		m.visible = true
		if k < n:
			m.global_position = Vector3(cx + randf_range(-0.08, 0.08), 0.043, cz + randf_range(-0.06, 0.06))
			var sc := randf_range(0.05, 0.11)
			m.scale = Vector3(sc, 1.0, sc * randf_range(0.7, 1.3))
		else:
			m.global_position = Vector3(cx + randf_range(-0.34, 0.34), 0.043, cz + randf_range(-0.20, 0.34))
			var sc2 := randf_range(0.015, 0.035)
			m.scale = Vector3(sc2, 1.0, sc2 * randf_range(0.6, 1.4))
		m.rotation.y = randf() * TAU

func _clear_spatter() -> void:
	for m in _spatter:
		if is_instance_valid(m):
			m.visible = false
	_spatter_i = 0

func _show_spark(sp: MeshInstance3D, at: Vector3) -> void:
	sp.visible = true
	sp.global_position = at
	sp.scale = Vector3(0.55, 0.55, 0.55)
	var mat := sp.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_color.a = 1.0
	var tw := create_tween()
	tw.tween_property(sp, "scale", Vector3(1.15, 1.15, 1.15), 0.12)
	tw.tween_callback(func() -> void: sp.visible = false)
	if mat != null:
		var tw2 := create_tween()
		tw2.tween_interval(0.05)
		tw2.tween_property(mat, "albedo_color:a", 0.0, 0.07)

func _end(win: bool, reason: String) -> void:
	_sfx_play("ko")
	if _ann.has("ko"):
		_ann["ko"].play()
	over = true
	won = win
	end_reason = reason
	if _result != null:
		# the panel waits a beat so the KO push-in and shake are seen first
		_result.visible = true
		if _ann.has("win"):
			_ann["win"].play()
		_result.modulate.a = 0.0
		var rtw := create_tween()
		rtw.tween_interval(2.40)
		rtw.tween_property(_result, "modulate:a", 1.0, 0.35)
		_result_title.text = App.t("you_win") if win else App.t("you_lose")
		_result_title.add_theme_color_override("font_color", UI.GOLD if win else UI.DANGER)
		_result_sub.text = App.t("ko_text") if reason == "ko" else App.t("time_text")
	if reason == "ko" and _cam != null:
		var tw := create_tween()
		tw.tween_property(self, "ko_zoom", 1.0, 0.60).set_trans(Tween.TRANS_SINE)
		shake = 0.09
	finished.emit(win)

func _sync_models() -> void:
	if _p_node == null:
		return
	var to_a := Vector2(a_x - p_x, a_z - p_z)
	to_a = to_a.normalized() if to_a.length() > 0.001 else Vector2(1, 0)
	# the two bodies must not merge: cap the combined lunge so the capsules keep
	# a real gap, then let the strike reach the surface rather than the inside
	var gap0: float = _dist2(p_x, p_z, a_x, a_z)
	var allow: float = maxf(0.0, gap0 - MIN_SEP)
	var total_l: float = p_lunge + a_lunge
	if total_l > allow and total_l > 0.0001:
		var k: float = allow / total_l
		p_lunge *= k
		a_lunge *= k
	_p_node.position = Vector3(p_x + p_lunge * to_a.x, p_y, p_z + p_lunge * to_a.y)
	_a_node.position = Vector3(a_x - a_lunge * to_a.x, a_y, a_z - a_lunge * to_a.y)
	if _cam != null and entrance <= 0.0:
		var mid: float = clampf((p_x + a_x) * 0.5, -0.55, 0.55)
		_cam_x = lerpf(_cam_x, mid, 0.10)
		var midz: float = clampf((p_z + a_z) * 0.5, -DEPTH, DEPTH)
		# drift in as the fighters close on each other, back out when they separate
		var gapd: float = _dist2(p_x, p_z, a_x, a_z)
		var want_z: float = CAM_HOME.z - clampf(2.30 - gapd, 0.0, 1.50) * 0.30
		_cam_z = lerpf(_cam_z, want_z, 0.05)
		var ox := 0.0
		var oy := 0.0
		if shake > 0.0006:
			ox = randf_range(-shake, shake)
			oy = randf_range(-shake, shake) * 0.7
		# shake is an offset from the settled framing, never accumulated
		var zz: float = _cam_z + midz * 0.42 - ko_zoom * 0.95 + settle * 0.25
		var yy: float = CAM_HOME.y + oy + settle * 0.14
		_cam.position = Vector3(_cam_x + ox, yy, zz)
		_cam.fov = CAM_FOV - ko_zoom * 8.0
	if entrance > 0.0:
		# in the walk-in they face the ring, not each other
		_p_node.rotation.y = p_face
		_a_node.rotation.y = a_face
		_p_node.rotation.x = p_lean
		_a_node.rotation.x = a_lean
	else:
		# both keep facing each other, wherever they are on the floor, but they
		# turn at a limited rate instead of snapping round
		if not _face_ready:
			_face_ready = true
			p_face_cur = atan2(to_a.x, to_a.y)
			a_face_cur = atan2(-to_a.x, -to_a.y)
		_p_node.rotation.y = p_face_cur
		_a_node.rotation.y = a_face_cur

# the far ropes bend where a fighter presses one down to climb through, so the
# step-over has something real to push against
var _far_rope_top: MeshInstance3D
var _far_rope_mid: MeshInstance3D
var _rope_dip_x := 0.0
var _rope_dip_top := 0.0
var _rope_dip_mid := 0.0

func _rope_mesh(y0: float, depth: float, cx: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 48
	var rad := 6
	var rr := 0.022
	var half := 1.05
	var rings: Array = []
	for i in seg + 1:
		var x: float = lerpf(-3.2, 3.2, float(i) / float(seg))
		var d := 0.0
		var u: float = (x - cx) / half
		if absf(u) < 1.0:
			d = depth * 0.5 * (1.0 + cos(PI * u))
		var cy: float = y0 - d
		var ring: Array = []
		for j in rad:
			var a: float = TAU * float(j) / float(rad)
			ring.append(Vector3(x, cy + rr * sin(a), -1.80 + rr * cos(a)))
		rings.append(ring)
	for i in seg:
		for j in rad:
			var j2: int = (j + 1) % rad
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][j2]
			var c: Vector3 = rings[i + 1][j2]
			var d2: Vector3 = rings[i + 1][j]
			for v in [a, b, c, a, c, d2]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func _update_far_ropes(cx: float, top_d: float, mid_d: float) -> void:
	if _far_rope_top == null:
		return
	if absf(cx - _rope_dip_x) < 0.004 and absf(top_d - _rope_dip_top) < 0.004 and absf(mid_d - _rope_dip_mid) < 0.004:
		return
	_rope_dip_x = cx
	_rope_dip_top = top_d
	_rope_dip_mid = mid_d
	_far_rope_top.mesh = _rope_mesh(1.10, top_d, cx)
	_far_rope_mid.mesh = _rope_mesh(0.76, mid_d, cx)

func _tick_entrance(dt: float) -> void:
	entrance = maxf(0.0, entrance - dt)
	var e: float = ENTRANCE_TIME - entrance
	# a fixed cinematic, not gameplay: one fighter at a time, each walking the
	# aisle on a set path and climbing through the ropes before the next one
	# comes out of the tunnel. Nobody moves on input until the bell.
	var A_W1 := 4.6
	var A_R0 := 4.6
	var A_R1 := 5.2
	var A_C0 := 5.2
	var A_C1 := 6.9
	var B_W1 := 11.7
	var B_R0 := 11.7
	var B_R1 := 12.3
	var B_C0 := 12.3
	var B_C1 := 14.0
	var P_CORNER := Vector3(-1.55, 0, 0.35)
	var A_CORNER := Vector3(1.55, 0, 0.35)
	var APPROACH_Z := -2.55
	var p_start := Vector3(-0.75, 0, -8.60)
	var a_start := Vector3(0.75, 0, -10.40)

	p_x = p_start.x
	p_z = p_start.z
	a_x = a_start.x
	a_z = a_start.z
	p_y = 0.0
	a_y = 0.0
	p_lean = 0.0
	a_lean = 0.0
	p_face = 0.0
	a_face = 0.0

	# --- fighter A: walk, over the ropes, to his corner ---
	if e < A_W1:
		var k: float = clampf(e / A_W1, 0.0, 1.0)
		p_z = lerpf(p_start.z, APPROACH_Z, k)
		p_state = "walk"
		_play_p("Walking_A", true)
		_p_anim.speed_scale = 0.92
	elif e < A_R1:
		var k: float = clampf((e - A_R0) / (A_R1 - A_R0), 0.0, 1.0)
		# up and over the top rope: rise, lean in, come down inside
		p_x = lerpf(-0.75, -1.28, k)
		p_z = lerpf(APPROACH_Z, -0.75, k)
		p_y = 0.34 * sin(PI * k)
		p_lean = 0.30 * sin(PI * k)
		_update_far_ropes(p_x, 0.46 * sin(PI * k), 0.12 * sin(PI * k))
		p_state = "walk"
		_play_p("Walking_A", true)
		_p_anim.speed_scale = 0.85
	elif e < A_C1:
		var k: float = clampf((e - A_C0) / (A_C1 - A_C0), 0.0, 1.0)
		p_x = lerpf(-1.28, P_CORNER.x, k)
		p_z = lerpf(-0.75, P_CORNER.z, k)
		p_state = "walk"
		_play_p("Walking_A", true)
		_p_anim.speed_scale = 0.85
	else:
		p_x = P_CORNER.x
		p_z = P_CORNER.z
		p_state = "idle"
		_play_p("Idle", true)
		if e > 5.6:
			_update_far_ropes(0.0, 0.0, 0.0)

	# --- fighter B: waits in the mouth, then the same walk-in ---
	if e < 6.9:
		a_state = "idle"
		_play_a("Idle", true)
	elif e < B_W1:
		var k: float = clampf((e - 6.9) / (B_W1 - 6.9), 0.0, 1.0)
		a_z = lerpf(a_start.z, APPROACH_Z, k)
		a_state = "walk"
		_play_a("Walking_A", true)
		_a_anim.speed_scale = 0.92
	elif e < B_R1:
		var k: float = clampf((e - B_R0) / (B_R1 - B_R0), 0.0, 1.0)
		a_x = lerpf(0.75, 1.28, k)
		a_z = lerpf(APPROACH_Z, -0.75, k)
		a_y = 0.34 * sin(PI * k)
		a_lean = 0.30 * sin(PI * k)
		_update_far_ropes(a_x, 0.46 * sin(PI * k), 0.12 * sin(PI * k))
		a_state = "walk"
		_play_a("Walking_A", true)
		_a_anim.speed_scale = 0.85
	elif e < B_C1:
		var k: float = clampf((e - B_C0) / (B_C1 - B_C0), 0.0, 1.0)
		a_x = lerpf(1.28, A_CORNER.x, k)
		a_z = lerpf(-0.75, A_CORNER.z, k)
		a_state = "walk"
		_play_a("Walking_A", true)
		_a_anim.speed_scale = 0.85
	else:
		a_x = A_CORNER.x
		a_z = A_CORNER.z
		a_state = "idle"
		_play_a("Idle", true)

	# once both are inside they turn and square up to each other
	var fk: float = clampf((e - B_C1) / 0.70, 0.0, 1.0)
	p_face = lerpf(0.0, PI * 0.5, fk)
	a_face = lerpf(0.0, -PI * 0.5, fk)

	# eight shots cut to that order: A out of the tunnel, A along the aisle,
	# A over the ropes, A into his corner, then the same for B, then both squared up
	if _cam != null:
		var cpos: Vector3
		var ctgt: Vector3
		var cfov := 62.0
		if e < 2.6:
			cpos = Vector3(0.0, 5.20, 9.60)
			ctgt = Vector3(0.0, 1.60, -6.20)
			cfov = 70.0
		elif e < A_R0:
			cpos = Vector3(-7.60, 2.95, p_z + 3.60)
			ctgt = Vector3(p_x + 0.30, 0.95, p_z - 0.60)
			cfov = 46.0
		elif e < 5.3:
			cpos = Vector3(-3.85, 1.05, -4.60)
			ctgt = Vector3(p_x + 0.10, 1.05, -1.45)
			cfov = 50.0
		elif e < 7.6:
			cpos = Vector3(0.45, 2.05, 6.10)
			ctgt = Vector3(0.0, 1.20, -0.60)
			cfov = 62.0
		elif e < B_W1:
			cpos = Vector3(7.60, 2.95, a_z + 3.60)
			ctgt = Vector3(a_x - 0.30, 0.95, a_z - 0.60)
			cfov = 46.0
		elif e < 12.4:
			cpos = Vector3(3.85, 1.05, -4.60)
			ctgt = Vector3(a_x - 0.10, 1.05, -1.45)
			cfov = 50.0
		else:
			var kk: float = clampf((e - B_C1) / 0.80, 0.0, 1.0)
			kk = kk * kk * (3.0 - 2.0 * kk)
			cpos = Vector3(0.45, 2.05, 6.10).lerp(CAM_HOME, kk)
			ctgt = Vector3(0.0, 1.20, -0.60).lerp(Vector3(0, 1.14, 0), kk)
			cfov = 62.0
		_cam.position = cpos
		_cam.look_at_from_position(cpos, ctgt, Vector3.UP)
		_cam.fov = cfov

	if entrance == 0.0:
		# hand back to the fight camera, then the round announcement
		p_x = P_CORNER.x
		p_z = P_CORNER.z
		a_x = A_CORNER.x
		a_z = A_CORNER.z
		p_y = 0.0
		a_y = 0.0
		p_lean = 0.0
		a_lean = 0.0
		intro = 1.8

func _tick_flashes(dt: float, rate: float) -> void:
	_flash_heat += dt * rate
	while _flash_heat >= 1.0 and _flashes.size() > 0:
		_flash_heat -= 1.0
		var pick: Dictionary = _flashes[_rng.randi_range(0, _flashes.size() - 1)]
		if float(pick["t"]) <= 0.0:
			pick["t"] = 0.13
			var fn: MeshInstance3D = pick["node"]
			fn.visible = true
	for pick in _flashes:
		var t: float = float(pick["t"])
		if t > 0.0:
			t = maxf(0.0, t - dt)
			pick["t"] = t
			var fn2: MeshInstance3D = pick["node"]
			fn2.visible = t > 0.0
			var k: float = clampf(t / 0.13, 0.0, 1.0)
			fn2.scale = Vector3.ONE * (0.6 + k * 1.1)

func _sync_hud() -> void:
	if _p_bar != null:
		_p_bar.set_value(p_hp / maxf(1.0, p_max_hp))
	if _a_bar != null:
		_a_bar.set_value(a_hp / maxf(1.0, a_max_hp))
	if _p_guard_bar != null:
		_p_guard_bar.set_value(p_guard / GUARD_MAX)
		_p_guard_bar.set_broken(p_guard_flash)
	if _a_guard_bar != null:
		_a_guard_bar.set_value(a_guard / GUARD_MAX)
		_a_guard_bar.set_broken(a_guard_flash)
	if _timer_lab != null:
		_timer_lab.text = str(int(ceil(timer)))

func show_screen_back() -> void:
	var p := get_parent()
	if p != null and p.has_method("show_screen"):
		p.show_screen("home")


# ---------------- data + audio ----------------
func _load_roster() -> void:
	var f := FileAccess.open("res://data/fighters.json", FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	roster = parsed.get("fighters", [])
	if roster.size() >= 2:
		f_p = roster[0]
		f_a = roster[1]
		p_max_hp = float(f_p.get("health", 100))
		a_max_hp = float(f_a.get("health", 100))
		p_damage = float(f_p.get("strength", 11)) * 0.82
		a_damage = float(f_a.get("strength", 10)) * 0.75
		# walk speed is derived from the clip's own stride so the feet always plant
		p_speed = WALK_BASE * (1.30 + float(f_p.get("speed", 12)) * 0.050)
		a_speed = WALK_BASE * (1.30 + float(f_a.get("speed", 10)) * 0.050) * 0.92
		# the max values only mean something if the current HP follows them
		p_hp = p_max_hp
		a_hp = a_max_hp
		print("ROSTER p=", f_p.get("id"), " hp=", p_max_hp, " dmg=", "%.2f" % p_damage, " speed=", "%.2f" % p_speed,
			" | a=", f_a.get("id"), " hp=", a_max_hp, " dmg=", "%.2f" % a_damage, " speed=", "%.2f" % a_speed,
			" | round=", FIGHT_TIME)

func _make_audio() -> void:
	# impacts stay in front; the crowd sits well behind them
	var vols := {"hit": -3.0, "block": -5.0, "whiff": -9.0, "ko": -1.0}
	for k in vols.keys():
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/audio/" + str(k) + ".wav")
		p.volume_db = vols[k]
		_world.add_child(p)
		_sfx[k] = p
	_crowd = AudioStreamPlayer.new()
	var cw: AudioStream = load("res://assets/audio/crowd_murmur.ogg")
	if cw != null:
		if cw is AudioStreamOggVorbis:
			cw.loop = true
		_crowd.stream = cw
		_crowd.volume_db = -19.0
		_world.add_child(_crowd)
	# crowd one-shots: real Arabic crowd calls, fired sparsely, well under the bed
	for nm in ["chant_1", "chant_2", "chant_3", "chant_4"]:
		var cp := AudioStreamPlayer.new()
		var st: AudioStream = load("res://assets/audio/" + str(nm) + ".ogg")
		if st == null:
			continue
		cp.stream = st
		cp.volume_db = -14.0
		_world.add_child(cp)
		_crowd_calls.append(cp)
	# the ring announcer: one call at the start, one at the KO, one on the result.
	# Fixed to Arabic in every UI language - the venue is Arabic-speaking.
	for an in ["fight", "ko", "win"]:
		var ap := AudioStreamPlayer.new()
		var ast: AudioStream = load("res://assets/audio/ann_" + str(an) + ".ogg")
		if ast == null:
			continue
		ap.stream = ast
		ap.volume_db = -5.0
		_world.add_child(ap)
		_ann[an] = ap
	_bgm = AudioStreamPlayer.new()
	_bgm.stream = load("res://assets/audio/bgm.wav")
	_bgm.volume_db = -16.0
	_world.add_child(_bgm)
	_bgm.finished.connect(func() -> void: _bgm.play())
	_bgm.play()
	print("AUDIO hit=", _sfx["hit"].stream.get_length(), " block=", _sfx["block"].stream.get_length(),
		" whiff=", _sfx["whiff"].stream.get_length(), " ko=", _sfx["ko"].stream.get_length(),
		" bgm=", _bgm.stream.get_length(), " playing=", _bgm.playing)

var sfx_fired := {}
var hits_by := {}
var swings_by := {}
var sfx_total := 0

func _crowd_call(heavy: bool) -> void:
	if _crowd_calls.is_empty() or _call_cd > 0.0:
		return
	# a shout when a heavy hit lands, otherwise a call in the quiet between exchanges
	_call_cd = 5.5 if heavy else 9.0
	_next_call = (_next_call + 1) % _crowd_calls.size()
	var p: AudioStreamPlayer = _crowd_calls[_next_call]
	p.volume_db = -11.5 if heavy else -15.0
	p.play()

func _sfx_play(name: String) -> void:
	if _sfx.has(name):
		var p: AudioStreamPlayer = _sfx[name]
		if p != null:
			p.play()
			sfx_total += 1
			sfx_fired[name] = int(sfx_fired.get(name, 0)) + 1
