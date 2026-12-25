extends SceneTree
var f
var stage := 0
var n := 0
var langs := ["ar", "zh", "hi"]
var labels: Array = []

func _spawn() -> void:
	if f != null:
		f.queue_free()
	f = load("res://scripts/fight.gd").new()
	f.size = Vector2(720, 1280)
	f.driven = true
	f.entrance = 0.0
	f.intro = 0.0
	App.lang = langs[stage]
	get_root().add_child(f)
	labels.clear()

func _init():
	_spawn()

func _collect() -> void:
	labels.clear()
	var root = get_root()
	var stack := [root]
	while stack.size() > 0:
		var nd = stack.pop_back()
		if nd is Label3D and nd.font != null and nd.modulate.r < 0.2 and nd.modulate.g < 0.2:
			labels.append(nd)
		for c in nd.get_children():
			stack.append(c)

func _process(_d: float) -> bool:
	var DT := 1.0 / 20.0
	f.step(DT, Vector2.ZERO, "", false)
	n += 1
	if n == 40:
		_collect()
		var cam: Camera3D = f._cam
		var vp: Vector2 = Vector2(720, 1280)
		print("=== LANG ", langs[stage], " labels=", labels.size())
		for lb in labels:
			var p0: Vector2 = cam.unproject_position(lb.global_position + Vector3(0, -0.5 * lb.font.get_height(lb.font_size) * lb.pixel_size, 0))
			var p1: Vector2 = cam.unproject_position(lb.global_position + Vector3(0, 0.5 * lb.font.get_height(lb.font_size) * lb.pixel_size, 0))
			var rows: PackedStringArray = lb.text.split("\n")
			var wmax := 0.0
			var rowinfo := ""
			for rw in rows:
				var ww: float = lb.font.get_string_size(rw, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.font_size).x * lb.pixel_size
				var a: Vector2 = cam.unproject_position(lb.global_position + Vector3(-ww * 0.5, 0, 0))
				var b: Vector2 = cam.unproject_position(lb.global_position + Vector3(ww * 0.5, 0, 0))
				var px: float = absf(b.x - a.x)
				wmax = maxf(wmax, px)
				rowinfo += "[%.0f:%.0f..%.0f]" % [px, minf(a.x, b.x), maxf(a.x, b.x)]
			print("  rows=%d h_row=%.0f wmax=%.0f y=%.0f size=%d dist=%.1f %s %s" % [
				rows.size(), absf(p1.y - p0.y), wmax, p0.y, lb.font_size,
				cam.global_position.distance_to(lb.global_position), rowinfo, lb.text.substr(0, 16)])
		var img: Image = get_root().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_png("/downloads/wall_%s.png" % langs[stage])
		stage += 1
		n = 0
		if stage >= langs.size():
			return true
		_spawn()
	return false
