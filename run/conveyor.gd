class_name RunConveyor
extends Node3D

# The world under the conveyor model: the squad and the camera are planted and the
# road comes at them. Every surface is a tile carrying its own absolute distance `u`
# along a swaying ribbon; a tile slides toward the camera and wraps to the back.
#
#   sway(u)  lateral offset of the road centre at distance u
#   d        metres ahead of the squad (the squad sits at d = 0, camera behind at +z)

const ROAD_W := 11.0           # one wide road, widened from 9.6 at his request
const DECK_W := 11.0
const DECK_OFF := 2.69         # lane centre offset, scaled with the road so the
                               # lanes, gates and squad keep their place within it
const DECK_GAP := 0.0
const TILE := 6.0
const TILES := 40              # per deck; the ribbon covers TILE * TILES metres
const TOTAL := TILE * TILES
const KERB_H := 0.22
const KERB_T := 0.34
const PAVE_W := 2.8             # pavement width each side of the road
const PAVE_H := 0.16            # pavement sits proud of the road, below the kerb top
const FAR := -8.0              # a tile this far behind the squad wraps to the back

const A1 := 0.0             # straight road, by his call: no curve, nothing to gap
const K1 := TAU / 130.0
const A2 := 0.0
const K2 := TAU / 47.0

var travel := 0.0
var tiles: Array = []
var vines: Array = []
var pillars: Array = []

static func sway(u: float) -> float:
	return A1 * sin(u * K1) + A2 * sin(u * K2 + 1.7)

static func slope(u: float) -> float:
	return A1 * K1 * cos(u * K1) + A2 * K2 * cos(u * K2 + 1.7)

static func yaw(u: float) -> float:
	return -atan(slope(u))

func u_at(d: float) -> float:
	return travel + d

func wpos(d: float, lat: float, up: float) -> Vector3:
	var u := u_at(d)
	return Vector3(sway(u) + lat, up, -d)

func wyaw(d: float) -> float:
	return yaw(u_at(d))

func build() -> void:
	name = "Conveyor"
	add_child(_env())
	add_child(_void())
	add_child(_lights())
	var deck_root := Node3D.new()
	deck_root.name = "Decks"
	add_child(deck_root)
	for i in range(TILES):
		var d := float(i) * TILE
		var tile := _tile()
		tile.position = wpos(d, 0.0, 0.0)
		tile.rotation.y = wyaw(d)
		deck_root.add_child(tile)
		tiles.append({"node": tile, "d": d})
	# red vine structures rising out of the water on both sides, as in the reference
	var vine_root := Node3D.new()
	vine_root.name = "Vines"
	add_child(vine_root)
	for i in range(TILES):
		if i % 3 != 0 or OS.get_environment("VORTX_VINE") != "1":
			continue
		var d := float(i) * TILE + 3.0
		for sgn in [-1.0, 1.0]:
			var v := _vine(sgn, d, float(i))
			v.position = wpos(d, sgn * (ROAD_W * 0.5 + 2.8), 0.0)
			v.rotation.y = wyaw(d)
			vine_root.add_child(v)
			vines.append({"node": v, "d": d, "side": sgn})
	# no supports: the road rides over the water

func step(dt: float, scroll: float) -> void:
	travel += scroll * dt
	for v in vines:
		v["d"] = float(v["d"]) - scroll * dt
		if v["d"] < FAR - 10.0:
			v["d"] = float(v["d"]) + TOTAL
		var vd: float = v["d"]
		var vn: Node3D = v["node"]
		vn.position = wpos(vd, float(v["side"]) * (ROAD_W * 0.5 + 2.8), 0.0)
		vn.rotation.y = wyaw(vd)
	for t in tiles:
		t["d"] -= scroll * dt
		if t["d"] < FAR:
			t["d"] += TOTAL
		var d: float = t["d"]
		var n: Node3D = t["node"]
		n.position = wpos(d, 0.0, 0.0)
		n.rotation.y = wyaw(d)

# ---------------- pieces ----------------
var _tex_cache: ImageTexture
var _pave_cache: ImageTexture

func _road_tex() -> ImageTexture:
	if _tex_cache != null:
		return _tex_cache
	# asphalt with a dashed centre line and solid edge lines, one tile long
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color("5d6673"))
	for x in range(w):
		var edge: bool = x < 4 or x >= w - 4
		for y in range(h):
			var dash: bool = (x >= w / 2 - 5 and x <= w / 2 + 5) and y < h / 2
			if dash or edge:
				img.set_pixel(x, y, Color("eef3f8"))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache = tex
	return tex

func _tile() -> Node3D:
	var g := Node3D.new()
	var road := MeshInstance3D.new()
	var bm := BoxMesh.new()
	# each tile overlaps its neighbour by 8 cm: butted exactly, the seam shows as a
	# pale line across the road every six metres
	bm.size = Vector3(ROAD_W, 0.5, TILE + 0.08)
	road.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _road_tex()
	m.uv1_scale = Vector3(1, 1, 1)
	m.roughness = 0.95
	# no specular: a flat road reflects the sun as a bright streak that sits fixed in
	# screen space as the tiles scroll, which reads as a stray band across the asphalt
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	road.material_override = m
	road.position = Vector3(0, -0.25, 0)
	g.add_child(road)
	# centre dashes as geometry: the texture mapping on a box face does not read
	for dz in [-2.0, 0.0, 2.0]:
		var dash := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.2, 0.04, 1.7)
		dash.mesh = dm
		var dmat := StandardMaterial3D.new()
		dmat.albedo_color = Color("f7fbff")
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dash.material_override = dmat
		dash.position = Vector3(0, 0.02, dz)
		g.add_child(dash)
	for sgn in [-1.0, 1.0]:
		var k := MeshInstance3D.new()
		var km := BoxMesh.new()
		km.size = Vector3(KERB_T, KERB_H, TILE)
		k.mesh = km
		var kmat := StandardMaterial3D.new()
		kmat.albedo_color = Color("f2f6fb")
		kmat.roughness = 0.9
		kmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		k.material_override = kmat
		k.position = Vector3(sgn * (ROAD_W * 0.5 - KERB_T * 0.5), KERB_H * 0.5, 0)
		g.add_child(k)
		# raised pavement outside the kerb, paved in interlock brick
		var pv := MeshInstance3D.new()
		var pvm := BoxMesh.new()
		pvm.size = Vector3(PAVE_W, PAVE_H, TILE)
		pv.mesh = pvm
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color.WHITE
		pmat.albedo_texture = _pave_tex()
		pmat.uv1_triplanar = true
		pmat.uv1_scale = Vector3(2.4, 2.4, 2.4)
		pmat.roughness = 0.93
		pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		pv.material_override = pmat
		pv.position = Vector3(sgn * (ROAD_W * 0.5 + PAVE_W * 0.5), PAVE_H * 0.5, 0)
		g.add_child(pv)
		# ground behind the pavement: without it the street ends in a hard edge over
		# water and reads as a shelf, not a road
		var gr := MeshInstance3D.new()
		var grm := BoxMesh.new()
		grm.size = Vector3(5.0, 0.10, TILE)
		gr.mesh = grm
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color("4a4535")
		gmat.roughness = 1.0
		gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		gr.material_override = gmat
		gr.position = Vector3(sgn * (ROAD_W * 0.5 + PAVE_W + 2.5), 0.06, 0)
		g.add_child(gr)
	return g

func _pave_tex() -> ImageTexture:
	if _pave_cache != null:
		return _pave_cache
	# interlock brick in running bond: small rectangles, mortar lines between them and
	# a slight shade difference per block so it reads as paving rather than a colour
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color("6f6b63"))
	var bh := 8
	var bw := 16
	for row in range(h / bh):
		var off := (bw / 2) if row % 2 == 1 else 0
		for bx in range(-1, w / bw + 1):
			var x0: int = bx * bw + off
			var k: int = (row * 7 + bx * 5) % 6
			var shade: float = 0.86 + 0.028 * float(k)
			var c := Color(0.66 * shade, 0.63 * shade, 0.60 * shade)
			for y in range(row * bh, row * bh + bh - 1):
				for x in range(x0, x0 + bw - 1):
					if x < 0 or x >= w:
						continue
					img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_pave_cache = tex
	return tex

func _vine(sgn: float, d: float, seedf: float) -> Node3D:
	var g := Node3D.new()
	var col := Color("e01f2a") if int(seedf) % 4 == 0 else Color("d81b26")
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seedf * 7919.0 + sgn * 13.0)
	var seg := 4 + int(seedf) % 3          # varied heights
	var y := -2.2
	var x := 0.0
	var z := 0.0
	var tilt := deg_to_rad(-8.0) * sgn      # leans away from the road first
	for i in range(seg):
		var len := 2.1 - float(i) * 0.12
		var r0 := 0.30 - float(i) * 0.035
		var r1 := r0 - 0.045
		var cyl := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = maxf(0.06, r1)
		cm.bottom_radius = maxf(0.08, r0)
		cm.height = len
		cyl.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.72
		cyl.material_override = m
		var dir := Vector3(sin(tilt), cos(tilt), sin(z))
		cyl.position = Vector3(x, y, 0) + dir * (len * 0.5)
		cyl.rotation.z = -tilt
		cyl.rotation.x = -z * 0.6
		g.add_child(cyl)
		x += dir.x * len
		y += dir.y * len
		z += rng.randf_range(-0.10, 0.10)
		# the trunk curls back over itself toward the top, like a tentacle
		tilt += deg_to_rad(9.0) * sgn * (1.0 if i < seg - 2 else -1.4)
		if i >= 1 and i <= 3:
			var drop := MeshInstance3D.new()
			var dm := CylinderMesh.new()
			dm.top_radius = 0.11
			dm.bottom_radius = 0.04
			dm.height = rng.randf_range(0.8, 2.0)
			drop.mesh = dm
			var dm2 := StandardMaterial3D.new()
			dm2.albedo_color = Color("b0121c")
			dm2.roughness = 0.8
			drop.material_override = dm2
			drop.position = Vector3(x + sgn * 0.24, y - dm.height * 0.5 + 0.2, rng.randf_range(-0.35, 0.35))
			g.add_child(drop)
	return g

func _pillar() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.45, 26.0, 0.45)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("d8e2ee")
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = -13.0
	return mi

func _void() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("1f8bff")
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.position = Vector3(0, -2.4, -200.0)
	mi.name = "Void"
	return mi

func _env() -> WorldEnvironment:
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
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.02
	env.fog_enabled = true
	env.fog_light_color = Color("b9e6ff")
	env.fog_light_energy = 0.9
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	return we

func _lights() -> Node3D:
	var n := Node3D.new()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -34, 0)
	sun.light_energy = 1.15
	sun.light_color = Color("fff4e0")
	sun.shadow_enabled = false
	n.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, 148, 0)
	fill.light_energy = 0.55
	fill.light_color = Color("9fd0ff")
	n.add_child(fill)
	return n
