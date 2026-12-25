extends Node3D
# The squad's vehicle. Built here from primitives with the game's own palette,
# because there is no free model of one that matches the soldier and nothing is
# to be spent on art. Proportions are metres, taken against the soldier: 1.8 m
# tall in the run, so the hull is 1.35 m at the roof and 4.2 m long.
#
# It rides beside the squad, its wheels turn with the road, and its gun fires on
# a timer. Everything is a tunable at the top so the look can be changed without
# touching the run.

const OLIVE := Color("4d5a33")        # hull, close to the soldier's jacket
const OLIVE_DARK := Color("39422a")   # shadowed panels
const TAN := Color("b9a678")          # canvas and the cab roof
const STEEL := Color("2b2b2b")        # wheels and the gun
const GLASS := Color("1d2a33")

const HULL_L := 4.2
const HULL_W := 1.66
const HULL_H := 0.72
const HULL_Y := 1.06                  # underside clearance plus half the hull
const CAB_L := 1.7
const CAB_H := 0.62
const WHEEL_R := 0.50
const WHEEL_W := 0.30

# The whole vehicle at one scale. It is built in real metres (2.49 m to the top
# of the cab), but the run draws the soldier 1.8 m tall and at this camera a
# true-scale carrier towered over the squad. This is the knob for that: measured
# against the soldier, so the vehicle stands about as tall as the man beside it.
const SIZE := 0.72

var wheels: Array[Node3D] = []
var flash: MeshInstance3D = null
var flash_light: OmniLight3D = null
var gun_pivot: Node3D = null

var fire_every := 0.42                # seconds between shots
var _fire_t := 0.0
var _flash_t := 0.0
var rolling := true                   # the road moves under it in the run
var roll_speed := 9.0                 # m/s of road, for the wheel spin

func _ready() -> void:
	scale = Vector3.ONE * SIZE
	_build()

func _mat(c: Color, rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = 0.0
	return m

func _box(size: Vector3, pos: Vector3, c: Color, rough: float = 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c, rough)
	mi.position = pos
	add_child(mi)
	return mi

func _cyl(r: float, h: float, pos: Vector3, c: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = _mat(c, 0.9)
	mi.position = pos
	mi.rotation = rot
	add_child(mi)
	return mi

func _build() -> void:
	# hull, with a sloped nose suggested by a shorter box in front
	_box(Vector3(HULL_W, HULL_H, HULL_L), Vector3(0, HULL_Y, 0), OLIVE)
	_box(Vector3(HULL_W * 0.98, HULL_H * 0.55, 0.9), Vector3(0, HULL_Y + HULL_H * 0.30, -HULL_L * 0.5 + 0.3), OLIVE_DARK)
	# cab: a box with a lighter roof, sitting toward the front
	_box(Vector3(HULL_W * 0.92, CAB_H, CAB_L), Vector3(0, HULL_Y + HULL_H * 0.5 + CAB_H * 0.5, -0.15), OLIVE_DARK)
	_box(Vector3(HULL_W * 0.90, 0.08, CAB_L + 0.04), Vector3(0, HULL_Y + HULL_H * 0.5 + CAB_H + 0.04, -0.15), TAN.darkened(0.15))
	# windscreen: a thin dark slab on the cab's front face
	var screen := _box(Vector3(HULL_W * 0.78, CAB_H * 0.66, 0.05), Vector3(0, HULL_Y + HULL_H * 0.5 + CAB_H * 0.55, -0.15 - CAB_L * 0.5 + 0.06), GLASS, 0.25)
	# raked back, so the cab is not a box
	screen.rotation.x = -0.34
	# a hatch ring on the cab roof: anything but another flat panel
	var ring := _cyl(0.30, 0.10, Vector3(0, HULL_Y + HULL_H * 0.5 + CAB_H + 0.10, -0.15), STEEL)
	ring.rotation.x = 0.0
	var ring_hole := _cyl(0.22, 0.12, Vector3(0, HULL_Y + HULL_H * 0.5 + CAB_H + 0.11, -0.15), OLIVE_DARK)
	# the open back: a bed with low sides
	_box(Vector3(HULL_W * 0.9, 0.22, 1.15), Vector3(0, HULL_Y + HULL_H * 0.5 + 0.11, 1.05), OLIVE_DARK)
	# canvas tilt over the bed: the one shape that says "troop carrier" from behind.
	# Raked forward slightly, so the silhouette is not a rectangle.
	var tilt := _box(Vector3(HULL_W * 0.86, 0.52, 1.15), Vector3(0, HULL_Y + HULL_H * 0.5 + 0.44, 1.05), OLIVE_DARK)
	tilt.rotation.x = -0.07
	# ribs across the tilt: the run camera looks down at the roof, so the roof is
	# what has to read as canvas rather than as a lid
	# contrast, not geometry: at this camera the only thing that reads is light
	# and shadow, so each tan rib stands 9 cm proud and a dark recess sits between
	# every pair of them
	for i in range(5):
		var z := 0.52 + float(i) * 0.26
		_box(Vector3(HULL_W * 0.90, 0.09, 0.10), Vector3(0, HULL_Y + HULL_H * 0.5 + 0.73, z), TAN)
		if i < 4:
			_box(Vector3(HULL_W * 0.86, 0.04, 0.12), Vector3(0, HULL_Y + HULL_H * 0.5 + 0.68, z + 0.13), OLIVE_DARK.darkened(0.35))
	# a spare wheel lying on the roof, the cheapest way to break a flat top face
	# the spare stands upright against the tilt, hub facing back at the camera:
	# lying flat it read as a hole, because the camera sees into its dark inside
	var spare := _cyl(WHEEL_R * 0.90, 0.24, Vector3(0.0, HULL_Y + HULL_H * 0.5 + 0.62, 1.42), STEEL, Vector3(PI * 0.5, 0, 0))
	var spare_hub := _cyl(WHEEL_R * 0.40, 0.26, Vector3(0.0, HULL_Y + HULL_H * 0.5 + 0.62, 1.45), TAN, Vector3(PI * 0.5, 0, 0))
	# stowage: two boxes along the roof edge, one either side
	for x in [-0.52, 0.52]:
		_box(Vector3(0.26, 0.18, 0.62), Vector3(x, HULL_Y + HULL_H * 0.5 + 0.78, 0.62), TAN.darkened(0.25))
	# tail lights, and a step under the tailgate
	for x in [-0.62, 0.62]:
		_box(Vector3(0.16, 0.12, 0.06), Vector3(x, HULL_Y + 0.12, HULL_L * 0.5 + 0.02), Color("8c1c1c"))
	_box(Vector3(0.9, 0.08, 0.28), Vector3(0, HULL_Y - HULL_H * 0.5 + 0.02, HULL_L * 0.5 + 0.10), STEEL)
	# wheels
	var wx := HULL_W * 0.5 + 0.14
	for z in [-HULL_L * 0.36, HULL_L * 0.36]:
		for x in [-wx, wx]:
			var holder := Node3D.new()
			holder.position = Vector3(x, WHEEL_R, z)
			add_child(holder)
			var w := _cyl(WHEEL_R, WHEEL_W, Vector3.ZERO, STEEL, Vector3(0, 0, PI * 0.5))
			w.reparent(holder, false)
			# hub, so the spin is visible
			var hub := _cyl(WHEEL_R * 0.42, WHEEL_W + 0.02, Vector3.ZERO, TAN, Vector3(0, 0, PI * 0.5))
			hub.reparent(holder, false)
			wheels.append(holder)
	# mudguards: a flat lip over each wheel, which is what makes the silhouette
	# read as a vehicle from the game's high, behind-the-squad camera
	for z in [-HULL_L * 0.36, HULL_L * 0.36]:
		for x in [-1.0, 1.0]:
			_box(Vector3(0.42, 0.10, 1.18), Vector3(x * (HULL_W * 0.5 + 0.10), HULL_Y - 0.06, z), OLIVE_DARK)
	for x in [-(HULL_W * 0.5 + 0.14), (HULL_W * 0.5 + 0.14)]:
		_add_dust(x)
	# the gun on the bed, aimed forward
	gun_pivot = Node3D.new()
	# on the cab roof, in front of the canvas tilt, so the gun reads from behind
	gun_pivot.position = Vector3(0, HULL_Y + HULL_H * 0.5 + CAB_H + 0.16, -0.15)
	add_child(gun_pivot)
	var mount := _cyl(0.11, 0.22, Vector3(0, 0, 0), STEEL)
	mount.reparent(gun_pivot, false)
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.055
	barrel.bottom_radius = 0.065
	barrel.height = 1.25
	barrel.radial_segments = 12
	var bmi := MeshInstance3D.new()
	bmi.mesh = barrel
	bmi.material_override = _mat(STEEL, 0.6)
	bmi.rotation = Vector3(PI * 0.5, 0, 0)
	bmi.position = Vector3(0, 0.10, -0.62)
	gun_pivot.add_child(bmi)
	# muzzle flash, hidden until a shot
	flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	flash.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.86, 0.45)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.72, 0.25)
	fm.emission_energy_multiplier = 3.0
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.material_override = fm
	flash.position = Vector3(0, 0.10, -1.28)
	flash.visible = false
	gun_pivot.add_child(flash)
	flash_light = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.78, 0.42)
	flash_light.omni_range = 4.5
	flash_light.light_energy = 0.0
	flash_light.position = flash.position
	gun_pivot.add_child(flash_light)

var _t := 0.0

# dust off the rear wheels: the wheels themselves are under the body from this
# camera, so the dust is what says the vehicle is moving with the squad
func _add_dust(x: float) -> void:
	var d := CPUParticles3D.new()
	d.amount = 26
	d.lifetime = 0.95
	d.preprocess = 0.6
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	d.emission_sphere_radius = 0.16
	d.direction = Vector3(0, 0.7, 1)
	d.spread = 32.0
	d.initial_velocity_min = 0.7
	d.initial_velocity_max = 1.8
	d.gravity = Vector3(0, 0.9, 0)
	d.scale_amount_min = 0.3
	d.scale_amount_max = 0.8
	d.color = Color(0.80, 0.77, 0.70, 0.42)
	var sm := SphereMesh.new()
	sm.radius = 0.10
	sm.height = 0.20
	d.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 0.5)
	d.material_override = m
	d.position = Vector3(x, 0.18, HULL_L * 0.36)
	add_child(d)


func _process(dt: float) -> void:
	_t += dt
	if rolling:
		for w in wheels:
			w.rotation.x -= (roll_speed / WHEEL_R) * dt
		# the body rides the surface: a small, slow pitch so the vehicle reads as
		# moving with the squad instead of being a box parked beside them
		rotation.x = sin(_t * 5.2) * 0.009 + sin(_t * 2.1) * 0.004
		position.y = absf(sin(_t * 5.2)) * 0.012
		# the gun tracks across the horde instead of staring straight ahead
		if gun_pivot != null:
			gun_pivot.rotation.y = sin(_t * 0.55) * 0.22
	_fire_t += dt
	if _fire_t >= fire_every:
		_fire_t = 0.0
		_fire()
	if _flash_t > 0.0:
		_flash_t -= dt
		if _flash_t <= 0.0 and flash != null:
			flash.visible = false
			flash_light.light_energy = 0.0

func _fire() -> void:
	if flash == null:
		return
	flash.visible = true
	flash_light.light_energy = 3.2
	_flash_t = 0.055
	# the barrel kicks up a little on each shot
	if gun_pivot != null:
		gun_pivot.position.y += 0.008
		var tw := create_tween()
		tw.tween_property(gun_pivot, "position:y", gun_pivot.position.y - 0.008, 0.12)
