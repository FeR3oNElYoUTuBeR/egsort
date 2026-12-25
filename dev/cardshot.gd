extends SceneTree

# ==============================================================
#  The upgrade-card pictures, rendered inside the run itself: the
#  same world, the same sky, the same two lights, and a camera in
#  the same family as the one the player looks through. Nothing is
#  posed in a studio; the pictures are crops of the game.
#  Output: assets/new/cards/<id>.png with rounded corners baked in.
# ==============================================================

const OUT_DIR := "res://assets/new/cards"

var _vp: SubViewport
var _run: Node3D
var _cam: Camera3D


func _init() -> void:
	_run_shots()


func _round(img: Image, radius_frac: float) -> Image:
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var r := int(float(mini(w, h)) * radius_frac)
	for y in h:
		for x in w:
			var dx := 0
			var dy := 0
			if x < r:
				dx = r - x
			elif x > w - 1 - r:
				dx = x - (w - 1 - r)
			if y < r:
				dy = r - y
			elif y > h - 1 - r:
				dy = y - (h - 1 - r)
			if dx > 0 and dy > 0 and float(dx * dx + dy * dy) > float(r * r):
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return img


func _shoot(name: String, eye: Vector3, look: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(eye, look, Vector3.UP)
	_cam.current = true
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = _vp.get_texture().get_image()
	img = _round(img, 0.17)
	img.save_png("%s/%s.png" % [OUT_DIR, name])
	print("wrote %s.png %dx%d" % [name, img.get_width(), img.get_height()])


func _run_shots() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_vp = SubViewport.new()
	_vp.size = Vector2i(440, 178)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_vp)

	var scn: PackedScene = load("res://run/run.tscn")
	_run = scn.instantiate()
	_vp.add_child(_run)
	await process_frame
	await process_frame
	_run.set_process(false)
	# the HUD is not part of a picture
	for c in _run.get_children():
		if c is CanvasLayer or c is Control:
			c.visible = false

	# The cards get their own key light. The run's lighting is built to be read at
	# speed from ten metres up, and at portrait distance it flattens a figure into
	# one colour. The sky and the ground stay the run's; only the subject is lit.
	var key := DirectionalLight3D.new()
	key.light_color = Color("fff2e0")
	key.light_energy = 2.6
	key.rotation_degrees = Vector3(-34, -40, 0)
	_run.add_child(key)
	var card_fill := DirectionalLight3D.new()
	card_fill.light_color = Color("c6e2ff")
	card_fill.light_energy = 0.6
	card_fill.rotation_degrees = Vector3(-6, 152, 0)
	_run.add_child(card_fill)

	_cam = Camera3D.new()
	_cam.fov = 42.0
	_cam.near = 0.05
	_cam.far = 640.0
	_vp.add_child(_cam)
	_cam.current = true

	var squad: Array = _run.soldiers
	var c0 := Vector3(0, 0, 0)
	if squad.size() > 0:
		c0 = (squad[0] as Node3D).global_position
	print("squad=%d at %s" % [squad.size(), str(c0)])

	var s2 := c0
	if squad.size() >= 3:
		s2 = (squad[2] as Node3D).global_position

	# ---- weapons: the rifle itself, as an item portrait ----
	# It stays exactly where the run holds it, and the body is hidden, so the
	# picture is of the weapon and still belongs to this world.
	var man: Node3D = squad[2] if squad.size() >= 3 else null
	var body: Node3D = null
	var rifle: MeshInstance3D = null
	var rf := s2 + Vector3(0, 0.86, 0)
	if man != null:
		body = man.find_child("Body", true, false) as Node3D
		rifle = man.find_child("Rifle", true, false) as MeshInstance3D
		if rifle != null:
			rf = rifle.global_transform * rifle.get_aabb().get_center()
	# every other man steps out of the shot: a neighbour's shoulder in the corner
	# makes it a crowd photo again
	var hidden: Array = []
	for i in range(squad.size()):
		if i == 2:
			continue
		var b2 := (squad[i] as Node3D).find_child("Body", true, false) as Node3D
		if b2 != null:
			b2.visible = false
			hidden.append(b2)
		var r2 := (squad[i] as Node3D).find_child("Rifle", true, false) as Node3D
		if r2 != null:
			r2.visible = false
			hidden.append(r2)
	if body != null:
		body.visible = false
	# the weapon's own material is near black; a small light at the lens gives it
	# an edge without washing the sky out
	var lens := OmniLight3D.new()
	lens.light_color = Color("fff0d8")
	lens.light_energy = 4.0
	lens.omni_range = 3.2
	_run.add_child(lens)
	lens.position = rf + Vector3(0.35, 0.55, -0.85)
	await _shoot("weapons", rf + Vector3(0.50, 0.20, -1.05), rf, 30.0)
	lens.queue_free()
	if body != null:
		body.visible = true
	for b3 in hidden:
		(b3 as Node3D).visible = true

	# ---- power: one man firing, the flash doing the work ----
	var muzzle := s2 + Vector3(0, 0.86, -0.62)
	if rifle != null:
		muzzle = (rifle.global_transform * rifle.get_aabb().get_center()) + Vector3(0, 0, -0.48)
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	flash.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color("ffe1a0")
	fm.emission_enabled = true
	fm.emission = Color("ffb54d")
	fm.emission_energy_multiplier = 7.0
	flash.material_override = fm
	flash.position = muzzle
	_run.add_child(flash)
	var fl := OmniLight3D.new()
	fl.position = muzzle
	fl.light_color = Color("ffc266")
	fl.light_energy = 6.0
	fl.omni_range = 4.0
	_run.add_child(fl)
	# side on, so the flash is not hidden by the man's own body, and the horde
	# behind him fills the rest of the band
	await _shoot("power", s2 + Vector3(2.65, 1.52, -0.50), s2 + Vector3(0.0, 1.16, -0.70), 36.0)
	flash.queue_free()
	fl.queue_free()

	# ---- squad: the line as the player sees it ----
	await _shoot("squad", c0 + Vector3(-3.40, 3.90, 6.00), c0 + Vector3(0.80, 0.85, -2.40), 34.0)

	quit()
