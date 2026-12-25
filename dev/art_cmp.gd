extends SceneTree

# Fair art comparison: one world, one light rig, one camera, real density.
# Each candidate = a squad model tinted blue + an enemy model tinted red,
# spawned as real animated instances so poses, skinning and textures are the pack's own.

var world: Node3D
var cam: Camera3D
var units: Node3D
var fx: Node3D
var mat_cache := {}
var cands := [
	{"key": "gobkit", "squad": "res://assets/cmp/gob_squad.glb", "enemy": "res://assets/cmp/gob_enemy.glb", "lum": true, "blue": Color(0.16, 0.34, 0.98), "red": Color(0.98, 0.20, 0.12), "sq_clips": ["Attack", "Idle"], "en_clips": ["Walk", "Run"]},
	{"key": "quaternius", "squad": "res://assets/cmp/quat_squad.glb", "enemy": "res://assets/cmp/quat_enemy.glb", "lum": true, "blue": Color(0.16, 0.34, 0.98), "red": Color(0.98, 0.20, 0.12), "sq_clips": ["CharacterArmature|Gun_Shoot", "CharacterArmature|Idle"], "en_clips": ["Run", "Walk"]},
	{"key": "kaykit", "squad": "res://assets/cmp/kay_squad.glb", "enemy": "res://assets/cmp/kay_enemy.glb", "lum": false, "blue": Color(0.42, 0.62, 1.0), "red": Color(1.0, 0.36, 0.26), "sq_clips": ["1H_Ranged_Shoot", "Idle"], "en_clips": ["Idle", "Walking_B"]},
]
const BLUE := Color(0.55, 0.72, 1.0)
const RED := Color(1.0, 0.52, 0.46)

func _init() -> void:
	_run()

func _run() -> void:
	lum_shader = load("res://dev/tint.gdshader")
	_build_world()
	for c in cands:
		lum_mode = bool(c.get("lum", false))
		await _shoot(c)
	quit()

# ---------------- world ----------------
func _build_world() -> void:
	world = Node3D.new()
	get_root().add_child(world)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("141026")
	sky_mat.sky_horizon_color = Color("ff9d5c")
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color("150f26")
	sky_mat.ground_horizon_color = Color("8a5a3c")
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.28
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.28
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color("c98a5a")
	env.fog_light_energy = 0.5
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(-40), 0)
	sun.light_energy = 2.6
	sun.light_color = Color("ffd9a8")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_bias = 0.03
	world.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-14), deg_to_rad(140), 0)
	fill.light_energy = 0.35
	fill.light_color = Color("7f9dff")
	world.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-12), deg_to_rad(15), 0)
	rim.light_energy = 0.9
	rim.light_color = Color("9fb4ff")
	world.add_child(rim)

	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color("1e1e26")
	road_mat.roughness = 0.95
	_add_box(Vector3(16.0, 0.3, 80.0), Vector3(0, -0.15, -16), road_mat)
	var dash_mat := StandardMaterial3D.new()
	dash_mat.albedo_color = Color("e6e2d6")
	dash_mat.roughness = 0.8
	for i in range(26):
		_add_box(Vector3(0.26, 0.02, 1.4), Vector3(-1.6, 0.02, 18.0 - float(i) * 3.0), dash_mat)
		_add_box(Vector3(0.26, 0.02, 1.4), Vector3(1.6, 0.02, 18.0 - float(i) * 3.0), dash_mat)
	var kerb_mat := StandardMaterial3D.new()
	kerb_mat.albedo_color = Color("b9b1a2")
	kerb_mat.roughness = 0.85
	_add_box(Vector3(1.0, 0.5, 80.0), Vector3(-8.3, 0.18, -16), kerb_mat)
	_add_box(Vector3(1.0, 0.5, 80.0), Vector3(8.3, 0.18, -16), kerb_mat)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("382d52")
	wall_mat.roughness = 0.95
	_add_box(Vector3(1.6, 3.4, 80.0), Vector3(-10.2, 1.6, -16), wall_mat)
	_add_box(Vector3(1.6, 3.4, 80.0), Vector3(10.2, 1.6, -16), wall_mat)

	units = Node3D.new()
	world.add_child(units)
	fx = Node3D.new()
	world.add_child(fx)

	cam = Camera3D.new()
	cam.fov = 45.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 4.6, 12.0), Vector3(0.0, 1.3, -11.0), Vector3.UP)

func _add_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	world.add_child(mi)

# ---------------- candidate shot ----------------
func _shoot(c: Dictionary) -> void:
	for ch in units.get_children():
		ch.queue_free()
	for ch in fx.get_children():
		ch.queue_free()
	mat_cache.clear()
	await process_frame

	var sq_fit: Array = await _measure(c["squad"])
	var en_fit: Array = await _measure(c["enemy"])
	print("  ", c["key"], " squad h=", sq_fit[0], " enemy h=", en_fit[0])
	var ok1 := await _spawn(c["squad"], c.get("sq_clips", ["shoot", "attack", "idle"]), 0.35, 9, 7, 0.86, 0.92, Vector3(0, 0, 2.0), 0.0, c.get("blue", BLUE), float(sq_fit[1]), float(sq_fit[2]))
	var ok2 := await _spawn(c["enemy"], c.get("en_clips", ["walk", "idle", "attack"]), 0.45, 12, 9, 0.80, 0.86, Vector3(0, 0, -9.5), PI, c.get("red", RED), float(en_fit[1]), float(en_fit[2]))
	print("cand ", c["key"], " squad=", ok1, " enemy=", ok2)
	_decorate()
	for i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("/downloads/cmp_%s.png" % c["key"])
	print("saved cmp_", c["key"])

func _measure(path: String) -> Array:
	var scn: PackedScene = load(path)
	if scn == null:
		return [0.0, 1.0, 0.0]
	var inst: Node3D = scn.instantiate()
	units.add_child(inst)
	await process_frame
	await process_frame
	var sk := _skeleton(inst)
	var h := 0.0
	var base := 0.0
	if sk != null and sk.get_bone_count() > 0:
		var lo := 1e9
		var hi := -1e9
		for b in range(sk.get_bone_count()):
			var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(b).origin
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		h = maxf((hi - lo) * 1.10, 0.0001)
		base = lo
	else:
		var box := AABB()
		var first := true
		var stack: Array = [inst]
		while stack.size() > 0:
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D and cur.mesh != null:
				var b: AABB = cur.global_transform * cur.mesh.get_aabb()
				box = b if first else box.merge(b)
				first = false
			for ch in cur.get_children():
				stack.append(ch)
		h = maxf(box.size.y, 0.0001)
		base = box.position.y
	inst.queue_free()
	await process_frame
	var scl: float = 0.58 / h
	return [h, scl, -base * scl]

func _skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _skeleton(c)
		if r != null:
			return r
	return null

func _spawn(path: String, clips: Array, t: float, cols: int, rows: int, sx: float, sz: float, origin: Vector3, yaw: float, tint: Color, scl: float, base_y: float) -> bool:
	var scn: PackedScene = load(path)
	if scn == null:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for r in range(rows):
		for c2 in range(cols):
			var inst: Node3D = scn.instantiate()
			units.add_child(inst)
			var px := (float(c2) - float(cols - 1) * 0.5) * sx + rng.randf_range(-0.05, 0.05)
			var pz := origin.z - float(r) * sz + rng.randf_range(-0.06, 0.06)
			inst.position = Vector3(origin.x + px, base_y, pz)
			inst.rotation.y = yaw + rng.randf_range(-0.12, 0.12)
			inst.scale = Vector3.ONE * scl * rng.randf_range(0.96, 1.04)
			_tint(inst, tint)
			var ap := _anim(inst)
			if ap != null:
				var want := ""
				for c in clips:
					for a in ap.get_animation_list():
						if String(a).to_lower().contains(String(c)):
							want = String(a)
							break
					if want != "":
						break
				if want == "":
					var al: Array = ap.get_animation_list()
					if al.size() > 0:
						want = String(al[0])
				if want != "":
					ap.play(want)
					ap.seek(t + rng.randf_range(0.0, 0.25), true)
					ap.speed_scale = 0.0
	return true

var lum_shader: Shader
var lum_mode := false

func _tint(n: Node, col: Color) -> void:
	var stack: Array = [n]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur
			if mi.mesh != null:
				for i in range(mi.mesh.get_surface_count()):
					var src: Material = mi.get_active_material(i)
					if src == null:
						continue
					var key := "%s|%s|%s" % [str(src.get_instance_id()), str(col), str(lum_mode)]
					if not mat_cache.has(key):
						var d: Material
						if lum_mode and lum_shader != null:
							var sh := ShaderMaterial.new()
							sh.shader = lum_shader
							sh.set_shader_parameter("tint", col)
							sh.set_shader_parameter("sat", 0.0)
							if src is StandardMaterial3D and src.albedo_texture != null:
								sh.set_shader_parameter("albedo_tex", src.albedo_texture)
							d = sh
						else:
							d = src.duplicate()
							if d is StandardMaterial3D:
								var sm: StandardMaterial3D = d
								sm.albedo_color = col
								sm.roughness = 0.9
								sm.metallic = 0.0
						mat_cache[key] = d
					mi.set_surface_override_material(i, mat_cache[key])
		for ch in cur.get_children():
			stack.append(ch)

func _anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _anim(c)
		if r != null:
			return r
	return null

# ---------------- hit feedback ----------------
func _decorate() -> void:
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1, 0.95, 0.6)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.85, 0.35)
	flash_mat.emission_energy_multiplier = 7.0
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(1, 0.9, 0.45)
	beam_mat.emission_enabled = true
	beam_mat.emission = Color(1.0, 0.8, 0.25)
	beam_mat.emission_energy_multiplier = 4.0
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1, 0.6, 0.2)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(1.0, 0.5, 0.12)
	spark_mat.emission_energy_multiplier = 6.0
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in range(11):
		var x := -2.4 + float(i) * 0.48 + rng.randf_range(-0.05, 0.05)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.055
		sm.height = 0.11
		mi.mesh = sm
		mi.material_override = flash_mat
		mi.position = Vector3(x, 1.15, 2.6)
		fx.add_child(mi)
		var a := Vector3(x, 1.15, 2.4)
		var b := Vector3(x * 1.8 + rng.randf_range(-0.6, 0.6), rng.randf_range(0.9, 1.7), -8.0 + rng.randf_range(-1.0, 1.0))
		_beam(a, b, beam_mat)
	for i in range(18):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(0.04, 0.10)
		sm.height = sm.radius * 2.0
		mi.mesh = sm
		mi.material_override = spark_mat
		mi.position = Vector3(rng.randf_range(-4.0, 4.0), rng.randf_range(0.5, 1.9), rng.randf_range(-10.0, -7.5))
		fx.add_child(mi)
	var nums := ["-12", "-21", "-8"]
	for i in range(nums.size()):
		var l := Label3D.new()
		l.text = nums[i]
		l.font_size = 90
		l.pixel_size = 0.005
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.modulate = Color(1.0, 0.9, 0.3)
		l.outline_size = 22
		l.outline_modulate = Color(0.12, 0.02, 0.05)
		l.position = Vector3(rng.randf_range(-2.4, 2.4), rng.randf_range(2.6, 3.6), rng.randf_range(-10.0, -7.5))
		fx.add_child(l)

func _beam(a: Vector3, b: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.009
	cm.bottom_radius = 0.009
	cm.height = a.distance_to(b)
	cm.radial_segments = 4
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var xa := up.cross(dir).normalized()
	var za := xa.cross(dir).normalized()
	mi.transform = Transform3D(Basis(xa, dir, za), (a + b) * 0.5)
	fx.add_child(mi)
