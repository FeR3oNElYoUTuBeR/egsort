extends Node3D

# Lane horde shooter, conveyor model.
# The squad and the camera are planted; the road, the gates and the horde travel
# toward the camera. The only input is a left/right deck switch.

const SQUAD_MODEL := "res://assets/new/Character_Soldier.gltf"
# These names must match the node names inside SQUAD_MODEL exactly. _keep_meshes hides
# every mesh that is not listed, so a swapped model with different names gives an
# invisible squad rather than a broken-looking one. Change this list with the mesh.
const SQUAD_KEEP_MESHES := ["Body", "Head", "ShoulderPad_L", "ShoulderPad_R", "AK"]
# The mesh list and the scale are read from a manifest next to the model at startup,
# so the final soldier drops in with its own manifest and no edit here. The constants
# above are only the fallback when the manifest is missing.
const SQUAD_MANIFEST := "res://assets/new/squad_manifest.json"
var squad_model := SQUAD_MODEL
# the enemy is the same asset as the squad, red: one shape for both sides
var enemy_model := SQUAD_MODEL
var enemy_keep: Array = SQUAD_KEEP_MESHES.duplicate()
var enemy_scale := 1.8 / 2.335
var enemy_clip := "Walk_Shoot"
var squad_clip := "Walk_Shoot"
# horde packing, all data: how many abreast, how far apart sideways and front to
# back, and how much each figure's facing wanders off the road's angle
var enemy_cols := 16
var enemy_lat := 0.60
var enemy_row := 0.66
var enemy_yaw := 0.0
var enemy_tint := Color(0.72, 0.16, 0.14)
var enemy_mat: StandardMaterial3D = null
var enemy_has_tint := false
var squad_keep: Array = SQUAD_KEEP_MESHES.duplicate()
var squad_scale := 1.8 / 2.335
# one enemy only: the drawn figure in red. The mummy and the werewolf were a third
# of the wall and their materials did not take the red, so they stood in it as
# untextured brown slabs at the wrong scale.
const ENEMY_MODELS := [
	"res://assets/gobkit/CleaverButcher.glb",
]
const BOSS_MODEL := "res://assets/gobkit/PowerSuitEnforcer.glb"
const BLUE := Color(0.16, 0.34, 0.98)
const RED := Color(0.98, 0.20, 0.12)
const ZOMBIE := Color(0.62, 1.15, 0.52)

const SCROLL := 8.0             # world speed toward the camera, m/s
const WALK := 1.6               # horde closing speed on top of the scroll
const MAX_SOLDIERS := 500
const START_SOLDIERS := 5
const HORDE := 380
const LEVEL_LEN := 420.0        # metres of road before the boss arena
const GIANT_T := 32.0          # his number is 1:30-1:40 on a full-length level;
const GATE_FIRST := 40.0
const GATE_GAP := 34.0
const BOSS_HP := 1500.0
const BARD_TIME := 17.0        # the fence holds seventeen seconds, then the road opens
const SQUAD_MAX := 500         # ceiling for the x10 squad, so the block stays drawable
# Contact damage. Every enemy at the line bites a little every second, so the
# pressure is the size of the wall, not a single global timer: a big squad wears
# it down slowly, a small one goes quickly. This is what makes growing the squad
# the point of the run.
# Contact damage, quoted per enemy at a twelve-strong wall. A bigger wall costs
# more in total but each enemy costs less, and only so many can reach the line, so
# growth pays off steadily and no single row of gates decides the run.
const CONTACT_BITE := 0.26
const WALL_REF := 12.0
const PRESS_CAP := 40
const CONTACT_GRACE := 60.0     # metres of free road: the opening is where the
                                # player learns to grow, not where the run is lost
const DECK_OFF := RunConveyor.DECK_OFF
const GATE_W := 3.0
const DECK_W := RunConveyor.DECK_W
const ROAD_W := RunConveyor.ROAD_W
const FRONT := 7.2              # the horde stops this far ahead of the squad

# ---------------- wave mode ----------------
# The squad stands still and only slides between decks. The road does not scroll.
# A wave walks in from WAVE_SPAWN_D and stops at the line; when the last of it is
# down the squad takes one short step forward, through the gate row waiting there,
# and the next wave comes. Ten stages, then the arena boss.
# Every number for the pacing lives here.
const STAGES := 10
const WAVE_SIZE := [12, 16, 22, 28, 34, 40, 48, 56, 66, 78]
const WAVE_HP := [80.0, 95.0, 110.0, 130.0, 155.0, 180.0, 215.0, 250.0, 290.0, 335.0]
const WAVE_SPAWN_D := 58.0      # where a wave appears, metres ahead of the squad
const WAVE_WALK := 8.0          # closing speed of a wave, m/s
const WAVE_ECHELON := 10.0      # metres between the three arrival groups
const WAVE_GROUPS := 3
const STEP_LEN := 14.0          # the step forward to the next gate, metres
const STEP_TIME := 1.0          # how long that step takes, seconds
const WAVE_BREATH := 0.6        # beat between a clear and the step
const GIANT_STAGES := [3, 5, 8, 10]   # never two stages running
const GIANT_HP0 := 2400.0
const GIANT_HP_GROW := 0.5
const GIANT_MODELS := ["res://assets/gobkit/StitchedBrute.glb",
	"res://assets/gobkit/WerewolfCaptain.glb",
	"res://assets/gobkit/TombMummy.glb",
	"res://assets/gobkit/PumpkinScarecrow.glb",
	"res://assets/gobkit/VampireCountess.glb",
	"res://assets/gobkit/CleaverButcher.glb"]
const GIANT_TINTS := [Color("3a4a36"), Color("4a2a4e"), Color("6b5a2a"),
	Color("6b3a1a"), Color("4a1030"), Color("2a3a4a")]

var conv: RunConveyor
var hud: CanvasLayer
var squad_root: Node3D
var horde_root: Node3D
var gate_root: Node3D
var fx_root: Node3D
var cam: Camera3D

var soldiers: Array[Node3D] = []
var soldier_gun: Array[Node3D] = []
var weapon_root: Node3D
var soldier_ap: Array[AnimationPlayer] = []
var horde: Array = []
var gates: Array = []
var spawn_i := 0
var boss: Dictionary = {}
var boss_die := -1.0
var giants: Array = []
var barricades: Array = []
var barricade_at := 55.0
const BARRICADE_HP := 6000.0    # measured: a full-width wall breaks it at about 17 s
const BARRICADE_HIT := 2.0
# The fence is built from local x -(half-0.22) to BARD_PLANK_END and the node is
# turned a half circle, so in road-lateral terms its planks cover -BARD_PLANK_END to
# +(half-0.22). That one number is where the mesh is drawn AND what the block
# enforces: the drawn fence and the enforced fence cannot drift apart.
const BARD_PLANK_END := 0.38
const BARD_RAM_T := 1.15      # seconds between one orc's rams on the fence
const BARD_RAMS := 20        # rams an orc lands before it dies on the fence
var giants_spawned := false
var phase := "wave"             # wave -> clear -> step -> wave ... -> boss
var wave_i := 0                 # stage index, 0-based
var wave_left := 0              # enemies of the current wave still standing
var clear_t := 0.0
var step_t := 0.0
var scroll := 0.0               # road speed: zero in combat, live only during a step
var giant_n := 0                # how many giants have appeared, so each looks new

var deck := 0                    # 0 = left deck, 1 = right deck
var lat := -DECK_OFF
var lat_target := -DECK_OFF
var coins := 0
var coin_frac := 0.0
var fire_rate := 10.0
var dmg := 40.0
var revenue := 1.0
var price := {"fire": 250, "dmg": 250, "rev": 200}
var run_time := 0.0
var state := "run"
var shake := 0.0
var kills := 0
var contacts := 0
var contact_pool := 0.0        # fractional soldiers the wall has worn away
var drops := 0
var contact_cd := 0.0
var hitstop := 0.0
var live_numbers := 0
const SQUAD_D := 3.0
var fire_acc := 0.0
var anim_timer := 0.0
var tint_shader: Shader
var tint_cache := {}

func _ready() -> void:
	# the meta upgrades the player bought with gold: applied once, at the start
	fire_rate += App.upgrade_bonus("fire")
	dmg += App.upgrade_bonus("dmg")
	revenue += App.upgrade_bonus("rev")
	_load_squad_manifest()
	Ads.load_config()
	conv = RunConveyor.new()
	add_child(conv)
	conv.build()
	squad_root = _layer("Squad")
	weapon_root = _layer("Weapons")
	horde_root = _layer("Horde")
	gate_root = _layer("Gates")
	fx_root = _layer("FX")
	cam = Camera3D.new()
	cam.name = "Cam"
	cam.fov = 50.0
	cam.near = 0.1
	cam.far = 640.0
	add_child(cam)
	cam.current = true
	_place_camera()
	for i in range(START_SOLDIERS + int(App.upgrade_bonus("squad"))):
		_add_soldier()
	if App.owns("vehicles"):
		_add_vehicle()
	_spawn_pool()
	_spawn_wave(0)
	_spawn_flags()
	_spawn_gates()
	hud = RunHUD.build(self)
	add_child(hud)
	# the HUD is built outside any screen, so it takes the same type pass the
	# screens get - otherwise it alone would stay at the old size
	UI.scale_type(hud)

func _load_squad_manifest() -> void:
	if not FileAccess.file_exists(SQUAD_MANIFEST):
		return
	var f := FileAccess.open(SQUAD_MANIFEST, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return
	if d.has("model") and String(d["model"]) != "":
		squad_model = String(d["model"])
	if d.has("keep_meshes") and d["keep_meshes"] is Array and (d["keep_meshes"] as Array).size() > 0:
		squad_keep = d["keep_meshes"]
	if d.has("height_m") and d.has("source_height_m") and float(d["source_height_m"]) > 0.0:
		squad_scale = float(d["height_m"]) / float(d["source_height_m"])
	if d.has("walk_clip"):
		squad_clip = String(d["walk_clip"])
	if d.has("enemy") and d["enemy"] is Dictionary:
		var e2: Dictionary = d["enemy"]
		if e2.has("model") and String(e2["model"]) != "":
			enemy_model = String(e2["model"])
		if e2.has("keep_meshes") and e2["keep_meshes"] is Array and (e2["keep_meshes"] as Array).size() > 0:
			enemy_keep = e2["keep_meshes"]
		if e2.has("height_m") and e2.has("source_height_m") and float(e2["source_height_m"]) > 0.0:
			enemy_scale = float(e2["height_m"]) / float(e2["source_height_m"])
		if e2.has("walk_clip"):
			enemy_clip = String(e2["walk_clip"])
		if e2.has("tint") and (e2["tint"] as Array).size() == 3:
			enemy_has_tint = true
		if e2.has("cols"):
			enemy_cols = maxi(1, int(e2["cols"]))
		if e2.has("lat_step"):
			enemy_lat = float(e2["lat_step"])
		if e2.has("row_step"):
			enemy_row = float(e2["row_step"])
		if e2.has("yaw_jitter"):
			enemy_yaw = float(e2["yaw_jitter"])
		if e2.has("tint") and e2["tint"] is Array and (e2["tint"] as Array).size() >= 3:
			var t2: Array = e2["tint"]
			enemy_tint = Color(float(t2[0]), float(t2[1]), float(t2[2]))

func _layer(n: String) -> Node3D:
	var g := Node3D.new()
	g.name = n
	add_child(g)
	return g

func _place_camera() -> void:
	var sx := conv.sway(conv.travel) + lat * 0.95
	var lx := conv.sway(conv.travel + 3.0) + lat * 0.92
	var wide := 0.0
	if not boss.is_empty() and boss.get("alive", false):
		wide = 1.0
	# pull back as the squad grows so a big army does not fill the frame
	var grow := clampf(float(soldiers.size() - 6) / 54.0, 0.0, 1.0)
	# the eye sits high enough to look over the squad's back rank onto the fence:
	# at 5.1 the rear helmets cover the barrier and its bar from about forty soldiers
	var eye := Vector3(sx, 6.2 + 2.4 * grow + 1.4 * wide + shake * 0.35, 10.2 + 3.0 * grow + 1.2 * wide)
	var look := Vector3(lx, 1.15 + 2.0 * wide, -6.0 - 3.0 * wide)
	eye += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.16
	cam.look_at_from_position(eye, look, Vector3.UP)

var _acc := 0.0
const SIM := 1.0 / 60.0

var fixed_step := OS.get_cmdline_user_args().has("--fixed")

func _process(dt: float) -> void:
	if fixed_step:
		# deterministic stepping for recording: one rendered frame is 1/60 s of
		# game time no matter how slow the renderer is
		if state == "run" or state == "win" or state == "lose":
			_step(SIM)
		shake = maxf(0.0, shake - SIM * 2.6)
		_place_camera()
		return
	_acc += minf(dt, 0.25)
	var guard := 0
	while _acc >= SIM and guard < 16:
		if state == "run":
			_step(SIM)
		elif state == "win" or state == "lose":
			_step(SIM * 0.2)
		_acc -= SIM
		guard += 1
	shake = maxf(0.0, shake - dt * 2.6)
	_place_camera()

func _step(dt: float) -> void:
	if hitstop > 0.0:
		hitstop -= dt
		dt *= 0.2
	run_time += dt
	# the road only moves during the step between waves: in combat the squad and
	# the world are planted, and only the wave closes in
	scroll = STEP_LEN / STEP_TIME if phase == "step" else 0.0
	conv.step(dt, scroll * (0.45 if not boss.is_empty() and boss.get("alive", false) else 1.0))
	_layout_squad(dt)
	_tick_horde(dt)
	_tick_fire(dt)
	_tick_gates(dt)
	_tick_boss(dt)
	if boss_die > 0.0:
		boss_die -= dt
		if boss_die <= 0.0:
			boss_die = -1.0
			_end(true)
	_tick_giants(dt)
	_tick_waves(dt)
	_tick_flags(dt)
	_tick_numbers(dt)
	anim_timer -= dt
	if anim_timer <= 0.0:
		anim_timer = 0.25
		_tick_anims()
	if hud != null:
		hud.tick(self)

func _progress() -> float:
	# the bar counts stages cleared, not metres: the road no longer runs
	return clampf(float(wave_i) / float(STAGES), 0.0, 1.0)
func _skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _skeleton(c)
		if r != null:
			return r
	return null

# Height of the posed model in world units, measured from the skeleton's bones
# (a skinned mesh's own AABB ignores the pose and the rig's baked scale).

func _fit(n: Node3D, target_h: float) -> void:
	n.scale = Vector3.ONE
	n.force_update_transform()
	var h := 0.0
	var sk := _skeleton(n)
	if sk != null:
		# the skeleton's global transform is stale on the frame the model is
		# instanced; measuring it unforced reads ~11x too small and blows the scale up
		sk.force_update_transform()
		var box := AABB(sk.global_transform.origin, Vector3.ZERO)
		for i in range(sk.get_bone_count()):
			var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(i).origin
			box = box.expand(p)
		h = box.size.y
	if h < 0.0005:
		var mb := AABB()
		var first := true
		for m in _meshes(n):
			var mi: MeshInstance3D = m
			mi.force_update_transform()
			var b: AABB = mi.global_transform * mi.get_aabb()
			mb = b if first else mb.merge(b)
			first = false
		h = mb.size.y
	# The skinned mesh AABB is reported in a 0.1-scaled space (the pack bakes a
	# scale on an ancestor), so it is only trustworthy after that correction; the
	# bone box is in the same space. Take whichever gives the larger true height.
	var mh := 0.0
	var mb2 := AABB()
	var f2 := true
	for m in _meshes(n):
		var mi: MeshInstance3D = m
		mi.force_update_transform()
		var b: AABB = mi.global_transform * mi.get_aabb()
		mb2 = b if f2 else mb2.merge(b)
		f2 = false
	mh = mb2.size.y * 10.0
	h = maxf(maxf(h, mh), 0.0005)
	# the rest-pose bone box covers about a quarter of the posed model, so the
	# measured height is scaled up before the target is divided into it
	n.scale = Vector3.ONE * clampf(target_h / (h * 4.0), 0.05, 200.0)
	if debug_fit and fit_prints < 6:
		fit_prints += 1
		print("fit h=", h, " mesh*10=", mh, " scale=", n.scale.x, " name=", n.name)

var debug_fit := OS.get_cmdline_user_args().has("--fitdbg")
var fit_prints := 0


func _tint(n: Node, col: Color, mul: bool = false) -> void:
	if tint_shader == null:
		tint_shader = load("res://run/tint.gdshader")
	for m in _meshes(n):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for i in range(mi.mesh.get_surface_count()):
			var src: Material = mi.get_active_material(i)
			var key := "%s|%s|%s" % [str(src.get_instance_id() if src != null else 0), str(col), str(mul)]
			if not tint_cache.has(key):
				var sh := ShaderMaterial.new()
				sh.shader = tint_shader
				sh.set_shader_parameter("tint", col)
				sh.set_shader_parameter("sat", 0.0)
				sh.set_shader_parameter("mult", 1.0 if mul else 0.0)
				if src is StandardMaterial3D and src.albedo_texture != null:
					sh.set_shader_parameter("albedo_tex", src.albedo_texture)
				tint_cache[key] = sh
			mi.set_surface_override_material(i, tint_cache[key])


func _recolour_soldier(n: Node) -> void:
	# the model is flat-coloured, not textured: the olive cloth is one material
	# (Character_Main), the trousers are warm khaki and the rifle is cool grey.
	# Recolour only the cloth, so folds, pads, trousers and rifle stay as they are.
	for m in _meshes(n):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for i in range(mi.mesh.get_surface_count()):
			var src: Material = mi.get_active_material(i)
			if not (src is StandardMaterial3D):
				continue
			var s2 := src as StandardMaterial3D
			var c: Color = s2.albedo_color
			# the cloth material is Character_Main; the colour test is the fallback
			var is_cloth: bool = s2.resource_name == "Character_Main" or (c.g > c.r * 1.05 and c.g > c.b * 1.5 and c.g > 0.30 and c.g < 0.72)
			if is_cloth:
				var nm := s2.duplicate() as StandardMaterial3D
				nm.albedo_color = Color(0.085, 0.135, 0.360)
				mi.set_surface_override_material(i, nm)

func _meshes(n: Node, out: Array = []) -> Array:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)
	return out


func _anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _anim(c)
		if r != null:
			return r
	return null

# ---------------- squad ----------------
func _add_soldier() -> void:
	if soldiers.size() >= MAX_SOLDIERS:
		return
	var scn: PackedScene = load(squad_model)
	var n: Node3D = scn.instantiate()
	squad_root.add_child(n)
	# measured off the imported meshes: 2.335 m tall at scale 1
	n.scale = Vector3.ONE * squad_scale
	# the soldier ships fully textured (olive jacket, tan trousers, rifle); the tint
	# shader flattens it, so the squad keeps the model's own colours for now
	_recolour_soldier(n)
	_keep_meshes(n, squad_keep)
	var ap := _anim(n)
	if ap != null:
		if not ap.has_animation(squad_clip) and ap.get_animation_list().size() > 0:
			squad_clip = String(ap.get_animation_list()[0])
		ap.play(squad_clip)
		ap.speed_scale = 1.25
	soldiers.append(n)
	soldier_ap.append(ap)
	_layout_squad(1.0)

# The vehicle the player bought with gold. It rides beside the squad, its wheels
# turn with the road, and its gun fires on its own timer. It is not a soldier:
# it does not add to the squad count and it is not lost at a gate.
var vehicle: Node3D = null

func _add_vehicle() -> void:
	if vehicle != null:
		return
	var v: Node3D = load("res://run/vehicle.gd").new()
	squad_root.add_child(v)
	# left of the squad and slightly back, so it never covers the soldiers
	# left of the squad and a little ahead, so it reads as its own unit instead of
	# filling the camera's view of the soldiers
	# measured against the run: the squad stands at x -3.5..-1.8, z -3.5..-2.9,
	# and the camera sits at x -2.6 looking forward. The vehicle goes in the empty
	# lane to the right of the squad at the same depth, so it reads as a second
	# unit beside them rather than a crate in front of them.
	# the left lane, outside the squad's spread: at the old x it stood inside the
	# block of men and read as buried in the crowd rather than riding beside it
	v.position = Vector3(-4.6, 0.0, -3.6)
	v.rotation.y = 0.0
	vehicle = v

func _keep_meshes(n: Node, keep: Array) -> void:
	for c in n.get_children():
		_keep_meshes(c, keep)
	if n is MeshInstance3D and not keep.has(String(n.name)):
		(n as MeshInstance3D).visible = false

func _drop_soldier() -> void:
	drops += 1
	if soldiers.size() <= 0:
		_end(false)
		return
	var n: Node3D = soldiers.pop_back()
	soldier_ap.pop_back()
	if soldier_gun.size() > 0:
		var gw: Node3D = soldier_gun.pop_back()
		gw.queue_free()
	var t := create_tween()
	t.tween_property(n, "scale", Vector3(0.01, 0.01, 0.01), 0.18)
	t.tween_callback(n.queue_free)

func _layout_squad(dt: float) -> void:
	lat = lerpf(lat, lat_target, 1.0 - pow(0.00001, dt))
	var n := soldiers.size()
	var half := RunConveyor.ROAD_W * 0.5 - 0.6
	var cols := clampi(int(ceil(float(n) / 6.0)), 3, 11)
	var rows := int(ceil(float(n) / float(cols)))
	var dz := minf(0.45, 4.2 / float(maxi(rows - 1, 1)))
	var dx := minf(0.78, (half * 2.0) / float(maxi(cols - 1, 1)))
	for i in range(n):
		var r := int(i / cols)
		var c := i % cols
		var jx := sin(float(i) * 12.9898) * 0.13
		var jz := cos(float(i) * 78.233) * 0.11
		var xoff := (float(c) - float(cols - 1) * 0.5) * dx + jx
		var back := float(r) * dz + jz
		# the block never crosses the kerb, however wide the lane offset pushes it
		var here := clampf(lat + xoff, -half, half)
		var p := conv.wpos(SQUAD_D + back, here, 0.0)
		var nd := soldiers[i]
		nd.position = nd.position.lerp(p, 1.0 - pow(0.000001, dt))
		var yaw := conv.wyaw(SQUAD_D + back) + PI + sin(float(i) * 31.7) * 0.16
		nd.rotation.y = yaw
		if i < soldier_gun.size():
			var gw: Node3D = soldier_gun[i]
			var fwd := Vector3(0.42, 0.0, 0.0).rotated(Vector3.UP, yaw)
			gw.position = nd.position + fwd + Vector3(0, 1.02, 0)
			gw.rotation.y = yaw
			gw.visible = nd.visible
		nd.position.y = p.y + sin(run_time * 9.0 + float(i) * 1.7) * 0.03

# ---------------- horde ----------------
func _tick_waves(dt: float) -> void:
	match phase:
		"wave":
			var giant_up := false
			for g in giants:
				if bool(g["alive"]):
					giant_up = true
			if wave_left <= 0 and not giant_up:
				phase = "clear"
				clear_t = WAVE_BREATH
				print("CLEAR stage=%d t=%.1f squad=%d" % [wave_i + 1, run_time, soldiers.size()])
		"clear":
			clear_t -= dt
			if clear_t <= 0.0:
				phase = "step"
				step_t = 0.0
		"step":
			step_t += dt
			if step_t >= STEP_TIME:
				_end_step()

func _end_step() -> void:
	# the step is done: the gate row behind the squad has been taken by _tick_gates,
	# and the next stage begins
	if wave_i + 1 >= STAGES:
		phase = "boss"
		_spawn_boss()
		return
	wave_i += 1
	phase = "wave"
	_spawn_wave(wave_i)

func _spawn_pool() -> void:
	# every figure a wave can need is built at launch and then hidden, so a wave
	# arriving never pays for instancing: the pool is the biggest wave there is
	var cap: int = WAVE_SIZE[WAVE_SIZE.size() - 1]
	for i in range(cap):
		var d := {
			"node": null, "d": 0.0, "lat": 0.0, "hp": 0.0, "max": 0.0,
			"alive": false, "dying": 0.0, "ap": null, "atk": 0.0,
			"deck": 0, "stop": FRONT, "yaw": randf_range(-enemy_yaw, enemy_yaw),
			"type": i % ENEMY_MODELS.size(),
		}
		var nd: Node3D = _make_enemy(d["type"])
		horde_root.add_child(nd)
		nd.visible = false
		d["node"] = nd
		d["ap"] = _anim(nd)
		horde.append(d)

func _spawn_wave(i: int) -> void:
	# one wave, in three echelons so the line fills in steps instead of arriving as
	# a single block: the front group presses while the back groups are still walking
	var idx: int = mini(i, WAVE_SIZE.size() - 1)
	var n: int = WAVE_SIZE[idx]
	var hp: float = WAVE_HP[mini(i, WAVE_HP.size() - 1)]
	var per: int = int(ceil(float(n) / float(WAVE_GROUPS)))
	for j in range(horde.size()):
		var e: Dictionary = horde[j]
		var nd: Node3D = e["node"]
		if j >= n:
			e["alive"] = false
			nd.visible = false
			continue
		var grp: int = int(j / per)
		var k: int = j % per
		var row: int = int(k / enemy_cols)
		var col: int = k % enemy_cols
		var stagger: float = enemy_lat * 0.5 if row % 2 == 1 else 0.0
		e["alive"] = true
		e["dying"] = 0.0
		e["atk"] = 0.0
		e["hp"] = hp
		e["max"] = hp
		e["giant"] = false
		e["d"] = WAVE_SPAWN_D + float(grp) * WAVE_ECHELON + float(row) * enemy_row
		e["lat"] = (float(col) - float(enemy_cols - 1) * 0.5) * enemy_lat + stagger + randf_range(-0.03, 0.03)
		e["stop"] = FRONT + float(row) * 0.45 + randf_range(0.0, 0.7)
		e["deck"] = 0 if float(e["lat"]) < 0.0 else 1
		nd.visible = true
		var ap: AnimationPlayer = e["ap"]
		if ap != null:
			ap.play(enemy_clip)
		_place_enemy(e)
	wave_left = n
	print("WAVE stage=%d n=%d hp=%.0f t=%.1f squad=%d travel=%.0f" % [i + 1, n, hp, run_time, soldiers.size(), conv.travel])
	# a giant lands with the wave on its own stages, and every one looks different
	if GIANT_STAGES.has(i + 1):
		_spawn_stage_giant(i)

func _make_enemy(t: int) -> Node3D:
	# the placeholder drawn figure is still available for comparison, but the default
	# path is the squad's own mesh in red so both sides share one shape
	if OS.get_environment("VORTX_ENEMY_PLACEHOLDER") == "1":
		var pscn: PackedScene = load(ENEMY_MODELS[0])
		var pn: Node3D = pscn.instantiate()
		horde_root.add_child(pn)
		_fit(pn, 1.22)
		if t % 5 != 4:
			_tint(pn, Color(1.05, 0.34, 0.28), true)
		else:
			_tint(pn, Color(0.78, 0.20, 0.17), true)
		horde_root.remove_child(pn)
		return pn
	var scn: PackedScene = load(enemy_model)
	var n: Node3D = scn.instantiate()
	horde_root.add_child(n)
	n.scale = Vector3.ONE * enemy_scale
	_keep_meshes(n, enemy_keep)
	if enemy_has_tint:
		if enemy_mat == null:
			enemy_mat = StandardMaterial3D.new()
			enemy_mat.albedo_color = enemy_tint
			enemy_mat.roughness = 0.85
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = enemy_mat
	var ap := _anim(n)
	if ap != null:
		if not ap.has_animation(enemy_clip) and ap.get_animation_list().size() > 0:
			enemy_clip = String(ap.get_animation_list()[0])
		ap.play(enemy_clip)
		ap.speed_scale = 1.1
	horde_root.remove_child(n)
	return n

func _place_enemy(e: Dictionary) -> void:
	var n: Node3D = e["node"]
	var d: float = e["d"]
	var lim: float = ROAD_W * 0.5 - 0.3
	var off: float = float(e["lat"])
	off = clampf(off, -lim, lim)
	n.position = conv.wpos(d, off, 0.0)
	n.rotation.y = conv.wyaw(d) + float(e.get("yaw", 0.0))   # the horde faces the player

func _tick_horde(dt: float) -> void:
	contact_cd = maxf(0.0, contact_cd - dt)
	var press := 0
	for e in horde:
		if not e["alive"]:
			# a dead enemy of this wave stays down until the wave is replaced; the
			# pool is refilled by _spawn_wave, never by a respawn behind the line
			continue
		e["d"] -= WAVE_WALK * dt
		# the fence blocks the half of the road it covers, whoever the enemy is on the
		# other deck: it is a wall for its whole life, not a per-deck suggestion
		var bar := _any_barricade()
		if not bar.is_empty() and float(e["lat"]) > -BARD_PLANK_END and float(e["d"]) < float(bar["d"]) + 0.7 and float(bar["d"]) > 1.0:
			e["d"] = float(bar["d"]) + 0.7
			continue
		# a live fence is what the fenced half walks into: its stop line is the fence,
		# not a random distance, so respawns keep arriving instead of standing short
		# nothing red stands between the squad and the fence: the fence line holds the
		# whole road, not just the half the fence spawned on, so the open half cannot
		# walk past it and stand in the gap
		# the fence covers half the road, so only that half is held behind it; the
		# open half walks past it and reaches the squad, which is the whole point
		if not bar.is_empty() and bool(bar["alive"]) and float(e["lat"]) > -BARD_PLANK_END:
			e["stop"] = maxf(float(e["stop"]), float(bar["d"]) + 0.7)
		if e["d"] < float(e["stop"]):
			e["d"] = float(e["stop"])
			e["atk"] += dt
			# the horde presses at the line instead of throwing itself away, and every
			# enemy pressing wears the squad down: the wall's size is the damage
			if (bar.is_empty() or not bool(bar["alive"])) and conv.travel > CONTACT_GRACE:
				press += 1
			continue
		elif e["d"] < -6.0:
			e["d"] = float(e["stop"])
			continue
		# the horde parts around the boss instead of walking through it
		if not boss.is_empty() and boss.get("alive", false) and int(e["deck"]) == int(boss["deck"]):
			var gap: float = absf(float(e["d"]) - float(boss["d"]))
			if gap < 7.5:
				var want: float = 2.1 * (1.0 if float(e["lat"]) >= 0.0 else -1.0)
				e["lat"] = lerpf(float(e["lat"]), want, 1.0 - pow(0.02, dt))
		_place_enemy(e)

	# the wall's total bite grows with its size, but sublinearly, and only the front
	# PRESS_CAP enemies can reach the line at all
	var pressing: int = mini(press, PRESS_CAP)
	if pressing > 0:
		# deeper into the level the wall hits harder, so the back half is where a
		# squad that never grew runs out of soldiers
		var depth: float = 1.0 + 2.4 * clampf(conv.travel / LEVEL_LEN, 0.0, 1.0)
		var per_enemy: float = CONTACT_BITE * depth * sqrt(WALL_REF / float(maxi(pressing, 1)))
		contact_pool += per_enemy * float(pressing) * dt

	# one soldier falls at a time, so the squad thins in a way the player can see
	while contact_pool >= 1.0 and soldiers.size() > 0:
		contact_pool -= 1.0
		contacts += 1
		_drop_soldier()
	if contact_pool > 4.0:
		contact_pool = 4.0
	# the last soldier has to end the run: the loop above stops at zero without
	# dropping anyone, so the ending is made explicit here
	if soldiers.size() <= 0 and state == "run":
		_end(false)

func _respawn(e: Dictionary) -> void:
	spawn_i += 1
	e["alive"] = true
	e["hp"] = 80.0
	e["max"] = 80.0
	e["dying"] = 0.0
	e["atk"] = 0.0
	# respawns come back close enough to refill the open half while it is still in view
	# refills land in the front rank itself, not out in the depth: at 7 m the outer
	# lanes are outside the camera's width, so a refill placed deep reads as an
	# empty right half even though the figure exists
	e["d"] = 7.5 + randf_range(0.0, 6.5)
	e["stop"] = FRONT + randf_range(0.0, 1.5)
	# both halves get refilled: the open half empties fast because nothing stops it
	var open_side := randf() < 0.8
	var l := clampf((float(spawn_i % 16) - 7.5) * 0.60 + randf_range(-0.12, 0.12), -4.0, 4.0)
	if open_side and l < 0.4:
		# part of the refill goes to the far kerb so the near rank reaches it
		l = randf_range(0.4, 4.5)
	elif not open_side and l > -0.4:
		l = randf_range(-4.5, -0.4)
	e["lat"] = l
	e["deck"] = deck if randf() < 0.88 else (1 - deck)
	var line := _any_barricade()
	if not line.is_empty() and float(e["lat"]) > -BARD_PLANK_END:
		e["d"] = maxf(float(e["d"]), float(line["d"]) + 0.7)
	var n: Node3D = e["node"]
	n.visible = true
	n.scale = Vector3.ONE * n.scale.x
	var ap: AnimationPlayer = e["ap"]
	if ap != null:
		ap.play(enemy_clip)
	_place_enemy(e)

func _kill(e: Dictionary, by_fire: bool) -> void:
	e["alive"] = false
	if not bool(e.get("giant", false)):
		wave_left = maxi(0, wave_left - 1)
	e["dying"] = 0.7
	var n: Node3D = e["node"]
	var ap: AnimationPlayer = e["ap"]
	if ap != null:
		ap.play("Death")
	kills += 1
	coin_frac += (2.0 if e.get("giant", false) else 0.06) * revenue
	var whole := int(coin_frac)
	if whole > 0:
		coins += whole
		coin_frac -= float(whole)
	var tw := create_tween()
	tw.tween_interval(0.55)
	tw.tween_property(n, "position:y", -1.2, 0.15)
	tw.tween_callback(func(): n.visible = false)

# ---------------- fire ----------------
func _tick_fire(dt: float) -> void:
	fire_acc += dt
	var period := 1.0 / maxf(fire_rate, 1.0)
	var guard := 0
	while fire_acc >= period and guard < 6:
		fire_acc -= period
		_volley()
		guard += 1

func _volley() -> void:
	var targets := []
	for g in giants:
		if g["alive"] and int(g["deck"]) == deck and float(g["d"]) > 2.0 and float(g["d"]) < 48.0:
			targets.append(g)
	for e in horde:
		if not e["alive"]:
			continue
		var d: float = e["d"]
		if d > 2.0 and d < 48.0:
			targets.append(e)
	# the fence holds one half and the squad fights the other: fire takes the open
	# half first, so the wall pressing the fence is not shot out from under it
	# the preference only applies inside 26 m: further out both halves are left alone,
	# so the wall stays visible across the road instead of being shot away at range
	# a giant is what the squad shoots at: it is the threat at the line, and leaving
	# it to the end of the queue turned every giant stage into a two-minute grind
	var score := func(t):
		var dd := float(t["d"])
		if bool(t.get("giant", false)):
			return -1000.0 + dd
		return dd + (14.0 if (float(t.get("lat", 1.0)) > -BARD_PLANK_END and dd < 26.0) else 0.0)
	targets.sort_custom(func(a, b): return float(score.call(a)) < float(score.call(b)))
	if soldiers.is_empty():
		return
	var n := mini(targets.size(), clampi(1 + soldiers.size() / 14, 1, 6))
	if n == 0:
		return
	_fire_gate(maxf(3.0, float(n)) * dmg * 0.07)
	# a giant takes the whole volley: everyone at the line shoots the big thing, so a
	# giant stage is a burst of concentrated fire, not a slow drip of one bullet each
	if bool(targets[0].get("giant", false)):
		var g0: Dictionary = targets[0]
		for i in range(n):
			if not bool(g0["alive"]):
				break
			var gs: Node3D = soldiers[randi() % maxi(1, soldiers.size())]
			_shoot(gs, g0)
		return
	for i in range(n):
		var e: Dictionary = targets[i]
		var shooter: Node3D = soldiers[randi() % maxi(1, soldiers.size())]
		_shoot(shooter, e)

func _fire_gate(amount: float) -> void:
	var best: Dictionary = {}
	var bestd := 1.0e9
	for g in gates:
		if g["done"]:
			continue
		var gd: float = g["d"]
		if gd > 3.0 and gd < 40.0 and gd < bestd:
			best = g
			bestd = gd
	if best.is_empty():
		return
	var lane: Dictionary = best["lanes"][deck]
	if String(lane["kind"]) == "mul":
		return
	# gates used to absorb stray fire and climb to a +99 panel; fire goes at enemies
	# now, so the gate keeps the value it was placed with
	var v: float = float(lane["val"])
	lane["val"] = v
	# a gate that climbs past zero becomes a gain gate: it used to stay a loss gate
	# and take the whole squad on the way out
	lane["kind"] = "add" if v >= 0.0 else "sub"
	lane["label"] = ("+" if v >= 0.0 else "") + str(int(round(v)))
	var node: Node3D = best["nodes"][deck]
	var l: Label3D = node.get_meta("label_node", null)
	if l != null:
		l.text = String(lane["label"])
		l.modulate = Color("d8ffe0") if v >= 0.0 else Color("ffd9d6")
	var cm: StandardMaterial3D = node.get_meta("curtain", null)
	if cm != null:
		var col := Color("37d84a") if v >= 0.0 else Color("e8362c")
		cm.albedo_color = Color(col.r, col.g, col.b, cm.albedo_color.a)

func _shoot(shooter: Node3D, e: Dictionary) -> void:
	var from := shooter.position + Vector3(0, 1.15, 0)
	var to: Vector3 = e["node"].position + Vector3(0, 1.05, 0)
	_muzzle(from)
	_bullet(from, to)
	e["hp"] -= dmg
	e["dacc"] = float(e.get("dacc", 0.0)) + dmg
	e["dt_t"] = 0.22
	e["dnod"] = e["node"]
	if e["hp"] <= 0.0:
		_flush_dmg(e, to)
		_kill(e, true)
		_impact(to, true)
		shake = minf(1.0, shake + 0.1)
	else:
		_impact(to, false)

func _bullet(a: Vector3, b: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.075, 0.075, 0.62)
	mi.mesh = bm
	mi.material_override = _flat(Color("ffd34d"))
	fx_root.add_child(mi)
	mi.look_at_from_position(a, b, Vector3.UP)
	var tw := create_tween()
	tw.tween_property(mi, "position", b, 0.055)
	tw.tween_callback(mi.queue_free)

func _muzzle(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	mi.mesh = sm
	mi.material_override = _flat(Color("fff1a8"))
	mi.position = p + Vector3(randf_range(-0.1, 0.1), 0.05, 0)
	fx_root.add_child(mi)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3(0.15, 0.15, 0.15), 0.06)
	tw.tween_callback(mi.queue_free)

func _impact(p: Vector3, big: bool) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16 if big else 0.1
	sm.height = 0.32 if big else 0.2
	mi.mesh = sm
	mi.material_override = _flat(Color("ff8a2b") if not big else Color("fff0a0"))
	mi.position = p
	fx_root.add_child(mi)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3(0.2, 0.2, 0.2), 0.14)
	tw.tween_callback(mi.queue_free)

func _flat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _flat_a(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _flush_dmg(e: Dictionary, at: Vector3) -> void:
	var acc: float = float(e.get("dacc", 0.0))
	e["dacc"] = 0.0
	if acc <= 0.0:
		return
	_dmg_number(at, int(round(acc)), Color("ffe066"), true)

func _tick_numbers(dt: float) -> void:
	for e in horde:
		var acc: float = float(e.get("dacc", 0.0))
		if acc <= 0.0:
			continue
		e["dt_t"] = float(e.get("dt_t", 0.0)) - dt
		if float(e["dt_t"]) <= 0.0:
			var n: Node3D = e.get("dnod", null)
			if n != null:
				_flush_dmg(e, n.position + Vector3(0, 1.05, 0))
			else:
				e["dacc"] = 0.0

func _dmg_number(p: Vector3, v: int, col: Color, big: bool) -> void:
	# capped hard: past six on screen the numbers stop reading and start noise
	if live_numbers >= 6 or randf() > 0.5:
		return
	p.x = clampf(p.x, -RunConveyor.ROAD_W * 0.5 + 0.4, RunConveyor.ROAD_W * 0.5 - 0.4)
	live_numbers += 1
	var l := Label3D.new()
	l.text = str(v)
	l.font_size = 72 if big else 40
	l.pixel_size = 0.005
	l.modulate = col
	l.outline_size = 16
	l.outline_modulate = Color("2a1200")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var lim := RunConveyor.ROAD_W * 0.5 - 1.5
	l.position = p + Vector3(randf_range(-0.6, 0.6), randf_range(0.1, 1.2), randf_range(-0.4, 0.4))
	l.position.x = clampf(l.position.x, -lim, lim)
	fx_root.add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 1.5, 0.4)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.chain().tween_callback(func():
		live_numbers -= 1
		l.queue_free())

# ---------------- gates ----------------
func _spawn_gates() -> void:
	# one row per stage, waiting exactly where the step lands: the squad always
	# steps through a gate, and the row it steps through is the stage's reward
	var adds := ["+10", "+15"]
	for k in range(STAGES):
		var d: float = STEP_LEN * float(k + 1)
		var left: Dictionary
		var right: Dictionary
		if k % 2 == 1:
			# the recovery row after a cluster: both lanes are good and the player who
			# steered into the better one is paid in soldiers, which is what lets a run
			# survive a bad fight and what a player who never moves does not get
			var lo := {"kind": "add", "val": 10.0, "label": "+10"}
			var hi := {"kind": "mul", "val": 6.0, "label": "x6", "gold": true}
			left = lo
			right = hi
		else:
			var good := {"kind": "add", "val": float(adds[k % 2].substr(1)), "label": adds[k % 2]}
			var gold := {"kind": "mul", "val": 2.0, "label": "x2", "gold": true}
			if k % 4 == 0:
				left = gold
				right = good
			else:
				left = good
				right = gold
		var hi_lane: Dictionary = left
		var lo_lane: Dictionary = right
		if String(right["kind"]) == "mul" and String(left["kind"]) != "mul":
			hi_lane = right
			lo_lane = left
		elif String(left["kind"]) == "mul" and String(right["kind"]) == "mul" and float(right["val"]) > float(left["val"]):
			hi_lane = right
			lo_lane = left
		var row := {"d": d, "done": false, "nodes": [], "lanes": [left, right],
			"hi": hi_lane, "lo": lo_lane, "recov": true, "side_set": false, "k": k}
		for i in range(2):
			var node := _gate_visual(row["lanes"][i], d, _gate_off(-DECK_OFF if i == 0 else DECK_OFF))
			gate_root.add_child(node)
			row["nodes"].append(node)
		gates.append(row)

func _gate_off(off: float) -> float:
	# a gate must sit inside the kerb, never hanging off the road edge
	var lim: float = RunConveyor.ROAD_W * 0.5 - GATE_W * 0.5 - 0.15
	return clampf(off, -lim, lim)

func _gate_visual(lane: Dictionary, d: float, off: float) -> Node3D:
	var g := Node3D.new()
	g.position = conv.wpos(d, off, 0.0)
	g.rotation.y = conv.wyaw(d) + PI
	var big: bool = lane.get("gold", false)
	# one lane, not the road: slim legs, thin rail, as in the reference
	var w := GATE_W
	var h := 2.35 * (1.15 if big else 1.0)
	var col: Color = Color("2fa8ff")
	match String(lane["kind"]):
		"add":
			col = Color("37d84a")
		"sub":
			col = Color("e8362c")
		"mul":
			col = Color("ffc21a")
	var frame_mats: Array = []
	g.set_meta("frame_mats", frame_mats)
	for sgn in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.10, h, 0.10)
		post.mesh = bm
		var pmat0 := _flat_a(col)
		frame_mats.append(pmat0)
		post.material_override = pmat0
		post.position = Vector3(w * 0.5 * sgn, h * 0.5, 0)
		g.add_child(post)
		var foot := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.30, 0.12, 0.42)
		foot.mesh = fm
		var fmat := _flat_a(col)
		frame_mats.append(fmat)
		foot.material_override = fmat
		foot.position = Vector3(w * 0.5 * sgn, 0.11, 0)
		g.add_child(foot)
	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(w + 0.10, 0.12, 0.10)
	lintel.mesh = lm
	var lmat := _flat_a(col)
	frame_mats.append(lmat)
	lintel.material_override = lmat
	lintel.position = Vector3(0, h, 0)
	g.add_child(lintel)
	var curtain := MeshInstance3D.new()
	var qm := BoxMesh.new()
	qm.size = Vector3(w, h, 0.16)
	curtain.mesh = qm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(col.r, col.g, col.b, 0.45)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	curtain.material_override = cm
	curtain.position = Vector3(0, h * 0.5, 0)
	g.add_child(curtain)
	# dark inner plate so the number has something to sit on, as in the reference
	var plate := MeshInstance3D.new()
	var pl := BoxMesh.new()
	pl.size = Vector3(w * 0.52, h * 0.30, 0.2)
	plate.mesh = pl
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.10, 0.12, 0.20, 0.92)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plate.material_override = pmat
	plate.position = Vector3(0, h * 0.5, 0.0)
	g.add_child(plate)
	# the slab fades as it reaches the squad so it does not black out the road
	g.set_meta("curtain", cm)
	g.set_meta("plate", pmat)
	var l := Label3D.new()
	l.text = String(lane["label"])
	l.font_size = 120 if big else 108
	l.pixel_size = 0.0042 * (1.15 if big else 1.0)
	l.modulate = Color("ffffff")
	l.outline_size = 26
	l.outline_modulate = Color(0.06, 0.08, 0.14, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 2
	l.position = Vector3(0, h * 0.55, 0)
	l.double_sided = true
	g.add_child(l)
	g.set_meta("label_node", l)
	return g

func _tick_gates(dt: float) -> void:
	for g in gates:
		var dd: float = float(g["d"]) - scroll * dt
		g["d"] = dd
		# a recovery row puts its x6 on the lane the squad is not in, decided while
		# the player can still see it coming and swipe: the prize is crossed for, never
		# handed to whoever happens to be standing there
		if bool(g.get("recov", false)) and not bool(g.get("side_set", false)) and dd < STEP_LEN * 1.5 and dd > 2.0:
			g["side_set"] = true
			var high: Dictionary = g["hi"]
			var low: Dictionary = g["lo"]
			var lanes: Array = [low, high]
			if deck == 1:
				lanes = [high, low]
			g["lanes"] = lanes
			for i in range(2):
				var old_node: Node3D = g["nodes"][i]
				if old_node != null:
					old_node.queue_free()
				var fresh := _gate_visual(lanes[i], dd, _gate_off(-DECK_OFF if i == 0 else DECK_OFF))
				gate_root.add_child(fresh)
				g["nodes"][i] = fresh
		# a hair of tolerance: the step lands the row on exactly zero, and a float
		# that stops a millionth short left the gate standing there, unopened
		if not g["done"] and dd <= 0.4:
			# the squad walks through: the gate is taken once, then it is spent
			g["done"] = true
			_apply_gate(g["lanes"][deck], g["nodes"][deck])
		if g.get("gone", false):
			continue
		if dd < -9.0:
			# taken and now behind the squad: the row stays spent, there is one per stage
			g["gone"] = true
			for i in range(2):
				var dead: Node3D = g["nodes"][i]
				if dead != null:
					dead.visible = false
			continue
		# fade out as it passes the squad so a spent gate never sits in the camera
		var pass_fade: float = clampf((dd + 7.0) / 7.0, 0.0, 1.0)
		# only the row the squad will step through next is drawn: with one row per
		# stage the old four-deep stack of plates stood between the camera and the
		# wave, and a giant could not be seen behind it
		var is_next: bool = true
		for o in gates:
			if o == g or bool(o.get("done", false)) or bool(o.get("gone", false)):
				continue
			if float(o["d"]) < dd:
				is_next = false
				break
		for i in range(2):
			var nd: Node3D = g["nodes"][i]
			nd.visible = is_next and dd < 150.0
			var cm: StandardMaterial3D = nd.get_meta("curtain", null)
			if cm != null:
				cm.albedo_color = Color(cm.albedo_color.r, cm.albedo_color.g, cm.albedo_color.b,
					clampf((dd - 10.0) / 13.0, 0.0, 0.45) * pass_fade)
			var pm: StandardMaterial3D = nd.get_meta("plate", null)
			if pm != null:
				pm.albedo_color = Color(pm.albedo_color.r, pm.albedo_color.g, pm.albedo_color.b,
					clampf((dd - 9.5) / 12.0, 0.0, 0.9) * pass_fade)
			var fmats: Array = nd.get_meta("frame_mats", [])
			for fmi in fmats:
				var fmat2: StandardMaterial3D = fmi
				fmat2.albedo_color = Color(fmat2.albedo_color.r, fmat2.albedo_color.g, fmat2.albedo_color.b,
					clampf((dd - 12.0) / 10.0, 0.0, 1.0) * pass_fade)
			var lb: Label3D = nd.get_meta("label_node", null)
			if lb != null:
				# a number never sits over the squad: it is gone before the gate reaches them
				lb.visible = dd > 10.5
				var lm2: Color = lb.modulate
				lb.modulate = Color(lm2.r, lm2.g, lm2.b, clampf((dd - 9.5) / 11.0, 0.0, 1.0) * pass_fade)
			var off := _gate_off(-DECK_OFF if i == 0 else DECK_OFF)
			nd.position = conv.wpos(dd, off, 0.0)
			nd.rotation.y = conv.wyaw(dd) + PI

func _rearm_gate(g: Dictionary) -> void:
	var far := 0.0
	for o in gates:
		if o != g and not bool(o.get("gone", false)):
			far = maxf(far, float(o["d"]))
	var nd := maxf(far + GATE_GAP, 60.0)
	var k := int(g.get("k", 0)) + 1
	g["k"] = k
	var adds := ["+10", "+15"]
	var good := {"kind": "add", "val": float(adds[k % 2].substr(1)), "label": adds[k % 2]}
	var big := (k % 5 == 2)
	var gold := {"kind": "mul", "val": 10.0 if big else 2.0, "label": "x10" if big else "x2", "gold": true}
	var left: Dictionary = good.duplicate()
	var right: Dictionary = gold.duplicate()
	if k % 2 == 1:
		left = gold.duplicate()
		right = good.duplicate()
	if k % 6 == 5:
		if k % 2 == 1:
			left = {"kind": "sub", "val": 15.0, "label": "-15"}
		else:
			right = {"kind": "sub", "val": 15.0, "label": "-15"}
	g["lanes"] = [left, right]
	g["d"] = nd
	g["done"] = false
	g["gone"] = false
	for i in range(2):
		var old: Node3D = g["nodes"][i]
		var node := _gate_visual(g["lanes"][i], nd, _gate_off(-DECK_OFF if i == 0 else DECK_OFF))
		gate_root.add_child(node)
		g["nodes"][i] = node
		old.queue_free()

func _apply_gate(lane: Dictionary, node: Node3D) -> void:
	var k := String(lane["kind"])
	var v: float = lane["val"]
	if k == "add":
		for i in range(int(v)):
			_add_soldier()
	elif k == "mul":
		var want := mini(MAX_SOLDIERS, soldiers.size() * int(maxf(2.0, v)))
		for i in range(want - soldiers.size()):
			_add_soldier()
	elif k == "sub":
		for i in range(int(v)):
			_drop_soldier()
	shake = 1.0
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3(1.3, 1.3, 1.3), 0.1)
	tw.tween_property(node, "scale", Vector3.ONE, 0.2)

# ---------------- flags ----------------
# Arab League plus Turkey, ordered by the Arabic country name with the article
# dropped, so no ranking reads into the order. Artwork is the public-domain flag
# set from flagcdn, flat and correct rather than a hi-res original.
const FLAG_CODES := ["jo","ae","bh","tr","tn","dz","km","dj","sa","sd","sy","so","iq","om","ps","qa","kw","lb","ly","eg","ma","mr","ye"]
const FLAG_GAP := 13.0
const FLAG_FIRST := 24.0
var flags: Array = []
var flag_mats: Array = []
var mult_badge: Label3D = null
var mult_t := 0.0

func _spawn_flags() -> void:
	var sh: Shader = load("res://assets/flags/flutter.gdshader")
	for i in range(FLAG_CODES.size()):
		var code: String = FLAG_CODES[i]
		var side := 1.0 if i % 2 == 0 else -1.0
		var root := Node3D.new()
		add_child(root)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.07
		cm.height = 2.35
		pole.mesh = cm
		pole.material_override = _flat(Color("c9ccd2"))
		pole.position = Vector3(0, 1.18, 0)
		root.add_child(pole)
		var cloth := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.30, 0.80)
		cloth.mesh = q
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", load("res://assets/flags/%s.png" % code))
		mat.set_shader_parameter("t", 0.0)
		cloth.material_override = mat
		# the cloth hangs from the pole toward the road
		cloth.position = Vector3(-side * 0.68, 1.86, 0)
		root.add_child(cloth)
		flag_mats.append(mat)
		var f := {"node": root, "d": FLAG_FIRST + float(i) * FLAG_GAP, "lat": side * (ROAD_W * 0.5 + 1.35)}
		flags.append(f)
		_place_flag(f)

func _place_flag(f: Dictionary) -> void:
	var n: Node3D = f["node"]
	n.position = conv.wpos(float(f["d"]), float(f["lat"]), 0.16)
	n.rotation.y = conv.wyaw(float(f["d"]))

func _tick_flags(dt: float) -> void:
	var span := FLAG_GAP * float(FLAG_CODES.size())
	for f in flags:
		f["d"] = float(f["d"]) - scroll * dt
		if float(f["d"]) < -14.0:
			f["d"] = float(f["d"]) + span
		_place_flag(f)
	for m in flag_mats:
		m.set_shader_parameter("t", run_time)

# ---------------- barricade ----------------
func _bard_ram_t() -> float:
	var v := OS.get_environment("VORTX_BARD_RAMT")
	return float(v) if v != "" else BARD_RAM_T

func _bard_rams() -> int:
	var v := OS.get_environment("VORTX_BARD_RAMS")
	return int(v) if v != "" else BARD_RAMS

func _bard_hit() -> float:
	var v := OS.get_environment("VORTX_BARD_HIT")
	return float(v) if v != "" else BARRICADE_HIT

func _bard_hp() -> float:
	var v := OS.get_environment("VORTX_BARD_HP")
	return float(v) if v != "" else BARRICADE_HP

func _spawn_barricade() -> void:
	# the fence is a timed power window, not an obstacle: it has a clock, no health
	# the fence sits just beyond the squad's back rank: any closer and the block hides
	# the barrier and the bar that pays the player
	# the fence stands 3.2 m beyond the horde's stop line: far enough that the open
	# half can walk past it toward the squad, close enough to read over the horde
	var b := {"d": FRONT + 3.2, "t": BARD_TIME, "max": BARD_TIME, "alive": true, "deck": deck, "node": null, "ui": null}
	var n := Node3D.new()
	add_child(n)
	# a striped barrier with posts and a pale top rail, as in the reference: at this
	# camera the fence is the thing paying the player, so it has to be unmistakable
	# against the red horde without being tall enough to hide it
	var dark := Color("3a2415")
	var light := Color("e9dfc9")
	# the fence covers the road's left half whatever the road's width is, so its
	# length comes from ROAD_W rather than from a number typed for the old width
	var span := _bard_span()
	var fx0: float = span.x
	var fx1: float = span.y
	var fhalf: float = RunConveyor.ROAD_W * 0.5
	var planks: int = int(round((fx1 - fx0) / 0.39)) + 1
	for i in range(planks):
		var m := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.34, 0.78, 0.13)
		m.mesh = bx
		m.material_override = _flat(light if i % 3 != 1 else dark)
		m.position = Vector3(fx0 + float(i) * 0.39, 0.39, 0.0)
		n.add_child(m)
	for i in range(6):
		var p := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.16, 1.02, 0.18)
		p.mesh = pb
		p.material_override = _flat(Color("2b1d12"))
		p.position = Vector3(lerpf(fx0, 0.70, float(i) / 5.0), 0.51, 0.03)
		n.add_child(p)
	var rail := MeshInstance3D.new()
	var rb := BoxMesh.new()
	var rl: float = -(fhalf + 0.10)
	var rr: float = 0.93
	rb.size = Vector3(rr - rl, 0.11, 0.19)
	rail.mesh = rb
	rail.material_override = _flat(Color("2b1d12"))
	rail.position = Vector3((rl + rr) * 0.5, 0.84, 0.04)
	n.add_child(rail)
	b["node"] = n
	# health bar: parented to the fence so it sits on the barrier and travels with it
	var ui := Node3D.new()
	n.add_child(ui)
	for pair in [["bg", Color(0.07, 0.06, 0.06, 0.86), Vector2(3.4, 0.40)], ["fill", Color(0.30, 0.95, 0.35), Vector2(3.2, 0.26)]]:
		var m2 := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = pair[2]
		m2.mesh = q
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = pair[1]
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# drawn after the scene with no depth test: the bar is a timed window the player
		# has to read, so a soldier standing in front of the fence must not hide it
		mat.no_depth_test = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.render_priority = 2 if pair[0] == "fill" else 1
		m2.material_override = mat
		m2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if pair[0] == "fill":
			m2.position = Vector3(0, 0, 0.01)
		ui.add_child(m2)
		ui.set_meta(pair[0], m2)
	b["ui"] = ui
	barricades.append(b)
	_place_barricade(b)
	# a new fence closes the road behind whatever already got through: anything on the
	# fenced half is pushed back to the line, so the block holds from the first frame
	for e in horde:
		if float(e["lat"]) > -BARD_PLANK_END and float(e["d"]) < float(b["d"]) + 0.7:
			e["d"] = float(b["d"]) + 0.7
			_place_enemy(e)

# the fence's own local x span: the planks are built from this and the bar is
# mounted from it, so the timer cannot drift off the barrier it belongs to
func _bard_span() -> Vector2:
	var fhalf: float = RunConveyor.ROAD_W * 0.5
	return Vector2(-(fhalf - 0.22), BARD_PLANK_END)

func _place_barricade(b: Dictionary) -> void:
	var n: Node3D = b["node"]
	n.position = conv.wpos(float(b["d"]), 0.0, 0.0)
	n.rotation.y = conv.wyaw(float(b["d"])) + PI
	var ui: Node3D = b["ui"]
	ui.visible = b["alive"] and float(b["d"]) < 60.0
	# the fence occupies the left half of the road (posts -4.32 to 0): the bar sits on
	# its centre line, just above the chevrons, so it reads as the fence's own health
	# the bar is mounted on the fence's top rail, not floating above the horde
	var span := _bard_span()
	ui.position = Vector3((span.x + span.y) * 0.5, 0.90, 0)
	ui.scale = Vector3.ONE * clampf(float(b["d"]) / 26.0, 0.80, 1.7)
	var fill: MeshInstance3D = ui.get_meta("fill", null)
	if fill != null:
		var f: float = clampf(float(b["t"]) / float(b["max"]), 0.0, 1.0)
		# the fill runs green to amber to red so the player sees it about to break
		var fm: StandardMaterial3D = fill.material_override
		if fm != null:
			# it is a clock, so it reads green for most of its life and only turns at the end
			if f > 0.40:
				fm.albedo_color = Color(0.30, 0.95, 0.35)
			elif f > 0.15:
				fm.albedo_color = Color(0.30, 0.95, 0.35).lerp(Color(0.98, 0.74, 0.16), (0.40 - f) / 0.25)
			else:
				fm.albedo_color = Color(0.98, 0.74, 0.16).lerp(Color(0.94, 0.15, 0.10), (0.15 - f) / 0.15)
		# the fence faces the camera rotated a half turn, so local +x is screen left:
		# anchoring there makes the green drain from the left edge toward the right
		fill.scale = Vector3(maxf(f, 0.001), 1.0, 1.0)
		fill.position = Vector3(1.6 - 1.6 * f, 0, 0.01)

func _build_mult_badge() -> void:
	mult_badge = Label3D.new()
	mult_badge.text = "x10"
	mult_badge.font_size = 128
	mult_badge.pixel_size = 0.006
	mult_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mult_badge.no_depth_test = true
	mult_badge.modulate = Color(1.0, 0.86, 0.25)
	mult_badge.outline_size = 22
	mult_badge.outline_modulate = Color(0.16, 0.10, 0.02)
	mult_badge.position = Vector3(0.0, 3.5, -3.4)
	add_child(mult_badge)

func _mult() -> float:
	for b in barricades:
		if b["alive"]:
			return 10.0
	return 1.0

func _squad_x10() -> void:
	# the reward for the fence standing is a squad ten times its size: real figures,
	# real shooters, capped so a big army does not lock the frame rate
	var want: int = mini(soldiers.size() * 10, SQUAD_MAX)
	while soldiers.size() < want:
		_add_soldier()
	_layout_squad(0.0)
	mult_badge.visible = true
	mult_t = 1.4

func _squad_back() -> void:
	var target: int = maxi(1, int(round(float(soldiers.size()) / 10.0)))
	while soldiers.size() > target:
		_drop_soldier()
	_layout_squad(0.0)

func _any_barricade() -> Dictionary:
	for b in barricades:
		if b["alive"]:
			return b
	return {}

func _barricade_on(dk: int) -> Dictionary:
	for b in barricades:
		if b["alive"] and int(b["deck"]) == dk:
			return b
	return {}

func _tick_barricades(dt: float) -> void:
	for b in barricades:
		if not b["alive"]:
			continue
		b["t"] = float(b["t"]) - dt
		if float(b["t"]) <= 0.0:
			_drop_barricade(b)
			continue
		# the barricade travels with the squad: it is their shield, not a roadside prop
		_place_barricade(b)

func _tick_mult_badge(dt: float) -> void:
	if mult_badge == null:
		return
	if mult_t > 0.0:
		mult_t -= dt
		var k: float = 1.0 + 0.10 * sin(run_time * 14.0)
		mult_badge.scale = Vector3(k, k, k)
		mult_badge.position = Vector3(0.0, 3.5 + 0.5 * (1.4 - mult_t), -3.4)
		if mult_t <= 0.0:
			mult_badge.visible = false

func _drop_barricade(b: Dictionary) -> void:
	b["alive"] = false
	b["t"] = 0.0
	var n: Node3D = b["node"]
	var ui: Node3D = b["ui"]
	if ui != null:
		ui.visible = false
	# the fall is the drama: the planks go down and the road opens
	var tw := create_tween()
	tw.tween_property(n, "position:y", -0.75, 0.45)
	tw.parallel().tween_property(n, "rotation:z", 0.35, 0.45)
	shake = maxf(shake, 0.5)
	# the road stays open for a while before the next fence arrives, so the fall is
	# a moment the player feels rather than a one-frame swap
	barricade_at = conv.travel + 55.0

func _hit_barricade(b: Dictionary, amount: float) -> void:
	b["hp"] = float(b["hp"]) - amount
	shake = maxf(shake, 0.35)
	if float(b["hp"]) <= 0.0:
		b["alive"] = false
		var n: Node3D = b["node"]
		(b["ui"] as Node3D).visible = false
		var tw := create_tween()
		tw.tween_property(n, "rotation:z", 0.9, 0.25)
		tw.parallel().tween_property(n, "position:y", -1.6, 0.35)
		tw.tween_callback(func(): n.visible = false)

# ---------------- giants ----------------
func _giant_t() -> float:
	var v := OS.get_environment("VORTX_GIANT_T")
	return float(v) if v != "" else GIANT_T

func _spawn_stage_giant(stage_i: int) -> void:
	# one giant per stage that has one. Every appearance is a different creature:
	# a different model, its own tint and its own bulk, cycled so no two looks repeat
	# back to back and a player who plays long enough sees all of them
	var slot: int = giant_n % GIANT_MODELS.size()
	giant_n += 1
	var scn: PackedScene = load(GIANT_MODELS[slot])
	var nd: Node3D = scn.instantiate()
	horde_root.add_child(nd)
	var tall: float = 5.6 + 0.9 * float(slot % 3)
	_fit(nd, tall)
	nd.scale = Vector3(nd.scale.x * (1.28 if slot % 2 == 0 else 1.05), nd.scale.y * 1.05,
		nd.scale.z * (1.28 if slot % 2 == 0 else 1.05))
	var gm := StandardMaterial3D.new()
	gm.albedo_color = GIANT_TINTS[slot]
	gm.roughness = 0.62
	gm.metallic = 0.0
	for mi in nd.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = gm
	var ap := _anim(nd)
	if ap != null:
		var clips := ap.get_animation_list()
		ap.play("Walk" if clips.has("Walk") else (String(clips[0]) if clips.size() > 0 else ""))
		ap.speed_scale = 0.75
	var hp: float = GIANT_HP0 * (1.0 + GIANT_HP_GROW * float(stage_i))
	var g := {
		"node": nd, "d": WAVE_SPAWN_D + 6.0, "lat": randf_range(-1.7, 1.7),
		"hp": hp, "max": hp, "alive": true, "deck": deck, "ap": ap,
		"atk": 0.0, "giant": true, "dying": 0.0, "type": slot,
	}
	g["ui"] = _giant_ui()
	giants.append(g)
	_place_giant(g)
	shake = 1.0

func _giant_ui() -> Node3D:
	var ui := Node3D.new()
	add_child(ui)
	var tag := Label3D.new()
	tag.text = App.t("run_giant")
	# a 3D label draws with Godot's own font unless told otherwise, and that font
	# has no Arabic: the tag would come out as empty boxes
	tag.font = UI.font_hand(App.lang)
	tag.font_size = 110
	tag.pixel_size = 0.0085
	tag.modulate = Color(1.0, 0.22, 0.18)
	tag.outline_size = 26
	tag.outline_modulate = Color(0, 0, 0, 0.85)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = false
	tag.position = Vector3(0, 0.62, 0)
	ui.add_child(tag)
	ui.set_meta("tag", tag)
	for pair in [["bg", Color(0.05, 0.03, 0.03, 0.85), Vector2(3.5, 0.42)], ["fill", Color(0.92, 0.16, 0.12), Vector2(3.3, 0.28)]]:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = pair[2]
		m.mesh = q
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = pair[1]
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = false
		m.material_override = mat
		m.position = Vector3(0, 0.0 if pair[0] == "bg" else 0.0, 0)
		if pair[0] == "fill":
			m.position = Vector3(0, 0, 0.01)
		ui.add_child(m)
		ui.set_meta(pair[0], m)
	return ui

func _place_giant(g: Dictionary) -> void:
	var n: Node3D = g["node"]
	var d: float = g["d"]
	var off: float = (-DECK_OFF if int(g["deck"]) == 0 else DECK_OFF) + float(g["lat"])
	n.position = conv.wpos(d, off, 0.0)
	n.rotation.y = conv.wyaw(d) + PI
	var ui: Node3D = g.get("ui", null)
	if ui == null:
		return
	ui.visible = g["alive"] and d < 70.0
	ui.position = n.position + Vector3(0, 3.7, 0)
	ui.scale = Vector3.ONE * clampf(d / 26.0, 0.25, 1.7)
	var fill: MeshInstance3D = ui.get_meta("fill", null)
	if fill != null:
		var f: float = clampf(float(g["hp"]) / maxf(float(g["max"]), 1.0), 0.0, 1.0)
		var w := 3.3 * f
		fill.scale = Vector3(maxf(f, 0.001), 1.0, 1.0)
		fill.position = Vector3(-1.65 + w * 0.5, 0, 0.01)

func _tick_giants(dt: float) -> void:
	for g in giants:
		if not g["alive"]:
			continue
		g["d"] = float(g["d"]) - (WAVE_WALK * 0.8) * dt
		# giants stay in the player's path: they change deck with the squad while far off
		if int(g["deck"]) != deck and float(g["d"]) > 8.0:
			g["deck"] = deck
			g["lat"] = randf_range(-1.6, 1.6)
		if int(g["deck"]) == deck and float(g["d"]) < FRONT + 1.6:
			g["d"] = FRONT + 1.6
			g["atk"] = float(g["atk"]) + dt
			if float(g["atk"]) >= 3.5:
				g["atk"] = 0.0
				_drop_soldier()
				_drop_soldier()
		_place_giant(g)

# ---------------- boss ----------------
func _spawn_boss() -> void:
	var scn: PackedScene = load(BOSS_MODEL)
	var n: Node3D = scn.instantiate()
	horde_root.add_child(n)
	_fit(n, 7.6)
	# bulky, not just tall: a wider body reads as a different creature at a glance
	n.scale = Vector3(n.scale.x * 1.35, n.scale.y, n.scale.z * 1.35)
	_tint(n, Color(0.55, 0.06, 0.42))
	var ap := _anim(n)
	if ap != null:
		ap.play("Walk")
	boss = {"node": n, "d": 46.0, "hp": BOSS_HP, "max": BOSS_HP, "alive": true, "ap": ap, "deck": deck}
	_place_boss()

func _place_boss() -> void:
	var n: Node3D = boss["node"]
	var off := -DECK_OFF if int(boss["deck"]) == 0 else DECK_OFF
	n.position = conv.wpos(float(boss["d"]), off, 0.0)
	n.rotation.y = conv.wyaw(float(boss["d"])) + PI

func _tick_boss(dt: float) -> void:
	if boss.is_empty() or not boss.get("alive", false):
		return
	var d: float = boss["d"]
	d -= (scroll + 3.0) * dt
	boss["d"] = maxf(d, 6.5)
	# the fence is a wall for the boss as well: on its covered half the boss cannot
	# stand in front of the line while the barrier is up
	var b2 := _any_barricade()
	if not b2.is_empty() and bool(b2["alive"]):
		var bl: float = (-DECK_OFF if int(boss["deck"]) == 0 else DECK_OFF) + float(boss.get("lat", 0.0))
		if bl > -BARD_PLANK_END and float(boss["d"]) < float(b2["d"]) + 0.7:
			boss["d"] = float(b2["d"]) + 0.7
	# the boss follows the squad's deck: it cannot be dodged by switching
	if float(boss["d"]) < 34.0:
		boss["deck"] = deck
	_place_boss()
	if int(boss["deck"]) != deck:
		return
	if boss["d"] < 46.0:
		_hit_boss()

func _hit_boss() -> void:
	if float(boss["d"]) <= 6.6:
		boss["atk"] = float(boss.get("atk", 0.0)) + SIM
		if float(boss["atk"]) >= 3.0:
			boss["atk"] = 0.0
			_drop_soldier()
	var n: Node3D = boss["node"]
	var to := n.position + Vector3(0, 2.2, 0)
	var shooter: Node3D = soldiers[randi() % maxi(1, soldiers.size())]
	var from := shooter.position + Vector3(0, 1.15, 0)
	_muzzle(from)
	_bullet(from, to)
	_impact(to, false)
	boss["hp"] -= dmg * 0.6
	if boss["hp"] <= 0.0:
		boss["alive"] = false
		hitstop = 0.35
		shake = 1.0
		var ap: AnimationPlayer = boss["ap"]
		if ap != null:
			ap.play("Death")
		boss_die = 1.0
		var tw := create_tween()
		tw.tween_interval(1.0)

# ---------------- anim budget ----------------
func _tick_anims() -> void:
	for e in horde:
		if not e["alive"]:
			continue
		var ap: AnimationPlayer = e["ap"]
		if ap == null:
			continue
		var near: bool = float(e["d"]) < 52.0
		if near and not ap.is_playing():
			ap.play(enemy_clip)
		elif not near and ap.is_playing():
			ap.pause()

# ---------------- input ----------------
func _unhandled_input(e: InputEvent) -> void:
	if state != "run":
		return
	if e is InputEventScreenDrag:
		if absf(e.relative.x) > 6.0:
			_switch(1 if e.relative.x > 0.0 else -1)
	elif e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if absf(e.relative.x) > 6.0:
			_switch(1 if e.relative.x > 0.0 else -1)
	elif e is InputEventMouseButton and e.pressed:
		if e.position.x > 360.0:
			_switch(1)
		else:
			_switch(-1)
	elif e is InputEventKey and e.pressed:
		if e.keycode == KEY_RIGHT:
			_switch(1)
		elif e.keycode == KEY_LEFT:
			_switch(-1)

func _switch(dir: int) -> void:
	var nd := clampi(deck + dir, 0, 1)
	if nd == deck:
		return
	deck = nd
	lat_target = -DECK_OFF if deck == 0 else DECK_OFF

# ---------------- upgrades ----------------
func buy(kind: String) -> bool:
	var p: int = price[kind]
	if coins < p or state != "run":
		return false
	coins -= p
	price[kind] = int(round(float(p) * 1.35))
	match kind:
		"fire":
			fire_rate += 1.6
		"dmg":
			dmg += 8.0
		"rev":
			revenue += 0.6
	return true

# ---------------- end ----------------
func _end(win: bool) -> void:
	if state != "run":
		return
	print("END win=", win, " t=%.2f sold=%d drops=%d contacts=%d" % [run_time, soldiers.size(), drops, contacts])
	state = "win" if win else "lose"
	if hud != null:
		hud.show_end(win, coins, kills)
	# one of the three ad placements: the lose screen, after the run is over and
	# the result is on screen, never before it
	if not win:
		Ads.maybe_show("lose")

func collect() -> void:
	# gold is paid for distance run, in time at the wall; coins are what the run
	# collected. Both go through the account when there is a signed-in session,
	# and only fall back to the local cache when there is not.
	# gold is paid for kills; coins are what the run collected
	var gold_earned := App.gold_for_kills(kills)
	var slot := "run%d" % int(Time.get_unix_time_from_system())
	if not App.pay_cloud(0, float(coins), gold_earned, slot):
		App.coins += float(coins)
		App.gold += gold_earned
	App.save_prefs()
	get_tree().change_scene_to_file("res://main.tscn")

func quit_run() -> void:
	# the back action out of a run is one of the three ad placements. The surface
	# is parented to the tree root, so it outlives the scene change that follows.
	Ads.maybe_show("back")
	get_tree().change_scene_to_file("res://main.tscn")

func toggle_pause() -> void:
	if state == "run":
		state = "paused"
		get_tree().paused = true
	elif state == "paused":
		state = "run"
		get_tree().paused = false
		if hud != null:
			hud.paused_overlay.visible = false
