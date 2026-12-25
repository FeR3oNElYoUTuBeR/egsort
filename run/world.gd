class_name RunWorld
extends RefCounted

# Builds the track's surfaces and the world around it: road, kerb walls, dashes,
# pillars down into the void, red arches, sky, fog and light rig.

const RunTrack := preload("res://run/track.gd")

static func build(t: RunTrack) -> Node3D:
	var root := Node3D.new()
	root.name = "World"
	root.add_child(_env())
	root.add_child(_road(t))
	root.add_child(_dashes(t))
	root.add_child(_kerbs(t))
	root.add_child(_pillars(t))
	root.add_child(_void())
	root.add_child(_lights())
	return root

static func _env() -> WorldEnvironment:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("0a49b8")
	sky_mat.sky_horizon_color = Color("62c2ff")
	sky_mat.sky_curve = 0.18
	sky_mat.ground_bottom_color = Color("0c3f96")
	sky_mat.ground_horizon_color = Color("57b6f5")
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.02
	env.fog_enabled = true
	env.fog_light_color = Color("b9e6ff")
	env.fog_light_energy = 0.9
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	return we

static func _mat(col: Color, rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _road(t: RunTrack) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(t.length / RunTrack.STEP)
	for i in range(n):
		var s0 := float(i) * RunTrack.STEP
		var s1 := s0 + RunTrack.STEP
		var a := t.at(s0, -RunTrack.WIDTH * 0.5, 0.0)
		var b := t.at(s0, RunTrack.WIDTH * 0.5, 0.0)
		var c := t.at(s1, RunTrack.WIDTH * 0.5, 0.0)
		var d := t.at(s1, -RunTrack.WIDTH * 0.5, 0.0)
		st.set_normal(Vector3.UP)
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(d)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat(Color("7c848f"))
	mi.name = "Road"
	return mi

static func _dashes(t: RunTrack) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := 3.0
	var dash_len := 2.6
	var gap := 3.4
	for lane in [-1.27, 1.27]:
		s = 3.0
		while s < t.length - 4.0:
			var s1: float = s + dash_len
			var a := t.at(s, lane - 0.11, 0.012)
			var b := t.at(s, lane + 0.11, 0.012)
			var c := t.at(s1, lane + 0.11, 0.012)
			var d := t.at(s1, lane - 0.11, 0.012)
			st.set_normal(Vector3.UP)
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(d)
			s += dash_len + gap
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := _mat(Color("f2f4f7"))
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.name = "Dashes"
	return mi

static func _kerbs(t: RunTrack) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(t.length / RunTrack.STEP)
	for i in range(n):
		var s0 := float(i) * RunTrack.STEP
		var s1 := s0 + RunTrack.STEP
		for sgn in [-1.0, 1.0]:
			var off: float = RunTrack.WIDTH * 0.5 * sgn
			var o2: float = (RunTrack.WIDTH * 0.5 + RunTrack.KERB_T) * sgn
			# inner face, top, outer face
			_quad(st, t.at(s0, off, 0.0), t.at(s1, off, 0.0), t.at(s1, off, RunTrack.KERB_H), t.at(s0, off, RunTrack.KERB_H))
			_quad(st, t.at(s0, off, RunTrack.KERB_H), t.at(s1, off, RunTrack.KERB_H), t.at(s1, o2, RunTrack.KERB_H), t.at(s0, o2, RunTrack.KERB_H))
			_quad(st, t.at(s0, o2, RunTrack.KERB_H), t.at(s1, o2, RunTrack.KERB_H), t.at(s1, o2, 0.0), t.at(s0, o2, 0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat(Color("f4f6fa"), 0.85)
	mi.name = "Kerbs"
	return mi

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var nrm := (b - a).cross(d - a).normalized()
	if nrm.y < 0:
		nrm = -nrm
	st.set_normal(nrm)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

static func _pillars(t: RunTrack) -> Node3D:
	var root := Node3D.new()
	root.name = "Supports"
	var mat := _mat(Color("e8edf4"), 0.9)
	var s := 14.0
	var i := 0
	while s < t.length:
		var p := t.at(s, 0.0, 0.0)
		var h := 30.0
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.2, h, 2.2)
		mi.mesh = bm
		mi.material_override = mat
		mi.position = p - Vector3(0, h * 0.5 + 0.2, 0)
		root.add_child(mi)
		if i % 4 == 0:
			root.add_child(_arch(t, s))
		s += 18.0
		i += 1
	return root

# red arch pair over the road, like the reference's red ribs
static func _arch(t: RunTrack, s: float) -> Node3D:
	var g := Node3D.new()
	var mat := _mat(Color("e0362c"), 0.6)
	for sgn in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 7.0, 0.55)
		mi.mesh = bm
		mi.material_override = mat
		mi.position = t.at(s, (RunTrack.WIDTH * 0.5 + 0.9) * sgn, 3.4)
		mi.rotation.y = atan2(t.tan_at(s).x, t.tan_at(s).z)
		g.add_child(mi)
	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(RunTrack.WIDTH + 2.6, 0.55, 0.55)
	top.mesh = tm
	top.material_override = mat
	top.position = t.at(s, 0.0, 6.9)
	top.rotation.y = atan2(t.tan_at(s).x, t.tan_at(s).z)
	g.add_child(top)
	return g

static func _void() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	mi.mesh = pm
	mi.position = Vector3(0, -26, 0)
	var m := _mat(Color("1550b4"), 0.5)
	m.emission_enabled = true
	m.emission = Color("12489e")
	m.emission_energy_multiplier = 0.15
	mi.material_override = m
	mi.name = "Void"
	return mi

static func _lights() -> Node3D:
	var g := Node3D.new()
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff3dd")
	sun.light_energy = 1.5
	sun.rotation_degrees = Vector3(-52, -34, 0)
	sun.shadow_enabled = false
	sun.directional_shadow_max_distance = 90.0
	g.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("7fc4ff")
	fill.light_energy = 0.5
	fill.rotation_degrees = Vector3(-18, 140, 0)
	g.add_child(fill)
	return g
