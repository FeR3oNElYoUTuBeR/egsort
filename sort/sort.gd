extends Control
# Eg Sort - the play mode. Shelves of goods, a seven slot tray, match three.
# The reward logic is VORTX's own: green coins earned by playing, settled
# through the account when there is a session and to the local cache when
# there is not, and a smart link ad placement after the result is on screen.

const ICONS := ["burger", "coffee", "pizza", "cake", "juice", "icecream", "donut", "cola"]
const ICON_DIR := "res://assets/sort/"
const SLOTS := 7
const SHELF_CAP := 12
const COLS := 4
const GAP := 10.0
const PAD := 12.0
# one coin per item taken, at the same rate the run paid per kill
const COIN_PER_ITEM := 0.06
const SAVE_PATH := "user://egsort.cfg"

var level := 1
var best_level := 1
var score := 0
var cleared := 0
var coins := 0
var coin_frac := 0.0
var revenue := 1.0

var shelves: Array = []
var tray: Array = []
# the nodes of the tiles that are on screen, parallel to shelves, so taking one
# item removes one node instead of rebuilding the whole board on every tap
var tile_nodes: Array = []
var shelf_nodes: Array = []

# the eight icons, loaded once: a tap must never touch the filesystem
static var _tex: Dictionary = {}

var busy := false
var over := true

var board: VBoxContainer
var tray_row: HBoxContainer
var top_bar: HBoxContainer
var tray_panel: PanelContainer
var level_lab: Label
var score_lab: Label
var coin_lab: Label
var overlay: ColorRect
var overlay_box: VBoxContainer
var tile := 110.0
var tray_tile := 74.0
# the shelf area's height, measured once with the board still empty: once the
# shelves are in, the board can only report the height it was squeezed into
var board_h := 0.0


func _ready() -> void:
	theme = UI.build_theme()
	layout_direction = Control.LAYOUT_DIRECTION_RTL if App.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	revenue = 1.0 + App.upgrade_bonus("rev")
	_load_progress()
	_build()
	await get_tree().process_frame
	await get_tree().process_frame
	_measure_tray()
	start_level(level)


# ---------------- chrome ----------------

func _build() -> void:
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color("6fbfe8"), Color("bfe6f7"), Color("eefaff")])
	gt.gradient = g
	gt.width = 64
	gt.height = 512
	gt.fill_from = Vector2(0.0, 0.0)
	gt.fill_to = Vector2(0.0, 1.0)
	var bg := TextureRect.new()
	bg.texture = gt
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 16)
	add_child(m)

	var col := UI.vbox(12)
	m.add_child(col)

	# top bar: back, level, score, coins
	var top := UI.hbox(8)
	top_bar = top
	var back := _round_icon("back", CargoUI.INK, _go_home)
	top.add_child(back)

	var lp := CargoUI.panel(Color("ffffff"), 16, 7, Color("e2d8ef"), 2)
	level_lab = CargoUI.label("", 21, CargoUI.INK, true)
	CargoUI.body(lp).add_child(level_lab)
	top.add_child(lp)

	top.add_child(UI.grow())

	var sp := CargoUI.panel(Color("ffffff"), 16, 7, Color("e2d8ef"), 2)
	score_lab = CargoUI.label("", 21, CargoUI.INK, true)
	CargoUI.body(sp).add_child(score_lab)
	top.add_child(sp)

	var cp := CargoUI.panel(Color("e9f7e2"), 16, 7, Color("b6dcaa"), 2)
	var ch := UI.hbox(4)
	ch.add_child(UI.Icon.new("coin", 22, Color("3f9c35")))
	coin_lab = CargoUI.label("", 21, Color("2f6b22"), true)
	ch.add_child(coin_lab)
	CargoUI.body(cp).add_child(ch)
	top.add_child(cp)

	col.add_child(top)

	board = UI.vbox(12)
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(board)

	tray_panel = CargoUI.panel(Color("f6f1fb"), 24, 10, Color("ffffff"), 3)
	tray_row = UI.hbox(8)
	tray_row.alignment = BoxContainer.ALIGNMENT_CENTER
	CargoUI.body(tray_panel).add_child(tray_row)
	col.add_child(tray_panel)

	# result overlay, above everything, so a tap on the result never reaches the
	# board behind it
	overlay = ColorRect.new()
	overlay.color = Color(0.05, 0.07, 0.13, 0.6)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	add_child(overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)

	var card := CargoUI.panel(Color("ffffff"), 28, 22, Color("e2d8ef"), 3)
	card.custom_minimum_size = Vector2(620, 0)
	cc.add_child(card)
	overlay_box = UI.vbox(12)
	CargoUI.body(card).add_child(overlay_box)


func _round_icon(kind: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(54, 54)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("ffffff")
	sb.set_corner_radius_all(27)
	sb.set_border_width_all(2)
	sb.border_color = Color("e2d8ef")
	sb.shadow_color = Color(0, 0, 0, 0.18)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(UI.Icon.new(kind, 26, col))
	b.add_child(cc)
	return b


func _measure_tray() -> void:
	var w: float = size.x - 32.0
	if w <= 1.0:
		w = 700.0
	tray_tile = clampf((w - 24.0 - float(SLOTS - 1) * 8.0) / float(SLOTS), 38.0, 92.0)


# ---------------- level ----------------

func start_level(n: int) -> void:
	level = n
	score = 0
	cleared = 0
	coins = 0
	coin_frac = 0.0
	busy = false
	over = false
	overlay.visible = false
	tray.clear()
	shelves.clear()

	var total := mini(12 + (n - 1) * 3, 30)
	total = int(ceil(float(total) / 3.0)) * 3
	var kinds := mini(4 + int((n - 1) / 2), ICONS.size())
	var pool: Array = ICONS.slice(0, kinds)
	pool.shuffle()

	var counts := {}
	var triples := int(total / 3)
	for i in range(triples):
		var k: String = str(pool[i % pool.size()])
		counts[k] = int(counts.get(k, 0)) + 3

	var items: Array = []
	for k in counts:
		for i in range(int(counts[k])):
			items.append(k)
	items.shuffle()

	var i2 := 0
	while i2 < items.size():
		var chunk: Array = []
		var take: int = mini(SHELF_CAP, items.size() - i2)
		for j in range(take):
			chunk.append(items[i2 + j])
		shelves.append(chunk)
		i2 += take

	_render_board()
	_render_tray()
	_hud()


func _hud() -> void:
	level_lab.text = App.t("sort_level") % level
	score_lab.text = "%s %d" % [App.t("sort_score"), score]
	coin_lab.text = App.count(coins)


func _render_board() -> void:
	for c in board.get_children():
		board.remove_child(c)
		c.queue_free()
	tile_nodes.clear()
	shelf_nodes.clear()

	var rows := 0
	for s in shelves:
		rows += int(ceil(float((s as Array).size()) / float(COLS)))
	if rows <= 0:
		rows = 1
	var shelves_n: int = maxi(shelves.size(), 1)

	var bw: float = board.size.x
	# the height the shelves can use: the screen, less the margins, the bar and
	# the tray. Read from the laid out parts at render time, because the board
	# itself only ever reports the height it was squeezed into.
	var bh: float = size.y - 30.0 - top_bar.size.y - tray_panel.size.y - 24.0
	if bh <= 1.0:
		bh = board_h
	if bw <= 1.0:
		bw = size.x - 32.0
	if bh <= 1.0:
		bh = size.y * 0.62

	var avail_h: float = bh - float(shelves_n - 1) * 12.0 - float(shelves_n) * PAD * 2.0 - float(rows - shelves_n) * GAP
	var t_h: float = avail_h / float(rows)
	var t_w: float = (bw - PAD * 2.0 - float(COLS - 1) * GAP) / float(COLS)
	tile = clampf(min(t_h, t_w), 44.0, 168.0)

	for si in range(shelves.size()):
		if (shelves[si] as Array).is_empty():
			shelf_nodes.append(null)
			tile_nodes.append([])
			continue
		var shelf := PanelContainer.new()
		var sb := UI.flat(Color("c98f5e"), 20, Color("8a5326"), 3)
		sb.shadow_color = Color(0, 0, 0, 0.22)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 3)
		shelf.add_theme_stylebox_override("panel", sb)
		var mm := UI.margin(int(PAD))
		shelf.add_child(mm)
		# the shelf is as wide as the board, but the grid is only as wide as its
		# columns: centred, so a deep level's narrower tiles never leave one wide
		# empty band down the side of the wood
		var mid := CenterContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mm.add_child(mid)
		var grid := GridContainer.new()
		grid.columns = COLS
		grid.add_theme_constant_override("h_separation", int(GAP))
		grid.add_theme_constant_override("v_separation", int(GAP))
		mid.add_child(grid)
		var items: Array = shelves[si]
		var row: Array = []
		for ii in range(items.size()):
			var tn := _tile_node(str(items[ii]), si, ii)
			grid.add_child(tn)
			row.append(tn)
		tile_nodes.append(row)
		shelf_nodes.append(shelf)
		board.add_child(shelf)


func _icon(kind: String) -> Texture2D:
	if not _tex.has(kind):
		_tex[kind] = load(ICON_DIR + kind + ".svg")
	return _tex[kind]


func _tile_node(kind: String, si: int, ii: int) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(tile, tile)
	var sb := UI.flat(Color("fffdf7"), 16, Color("e2d5bd"), 2)
	sb.shadow_color = Color(0, 0, 0, 0.14)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	p.add_theme_stylebox_override("panel", sb)
	var tex := TextureRect.new()
	tex.texture = _icon(kind)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.custom_minimum_size = Vector2(tile * 0.68, tile * 0.68)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(tex)
	p.gui_input.connect(_on_tile_input.bind(si, ii))
	return p


func _render_tray() -> void:
	for c in tray_row.get_children():
		tray_row.remove_child(c)
		c.queue_free()
	for i in range(SLOTS):
		var filled := i < tray.size()
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(tray_tile, tray_tile)
		var sb := UI.flat(Color("fffdf7") if filled else Color(1, 1, 1, 0.5), 14,
			Color("e2d5bd") if filled else Color("a9cfe2"), 2)
		slot.add_theme_stylebox_override("panel", sb)
		if filled:
			var tex := TextureRect.new()
			tex.texture = _icon(str(tray[i]))
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tex.custom_minimum_size = Vector2(tray_tile * 0.66, tray_tile * 0.66)
			slot.add_child(tex)
			slot.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_property(slot, "modulate:a", 1.0, 0.12)
		tray_row.add_child(slot)


# ---------------- play ----------------

func _on_tile_input(e: InputEvent, si: int, ii: int) -> void:
	if busy or over:
		return
	if not (e is InputEventMouseButton):
		return
	var mb := e as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if si < 0 or si >= shelves.size():
		return
	var items: Array = shelves[si]
	if ii < 0 or ii >= items.size():
		return
	_take(si, ii)


func _take(si: int, ii: int) -> void:
	busy = true
	var items: Array = shelves[si]
	var kind := str(items[ii])
	items.remove_at(ii)
	# one node leaves the shelf, the rest of the board stays as it is: a tap is
	# never allowed to rebuild thirty nodes on the frame the player touched one
	if si < tile_nodes.size():
		var row: Array = tile_nodes[si]
		if ii < row.size():
			var tn = row[ii]
			row.remove_at(ii)
			if tn != null and is_instance_valid(tn):
				if tn.get_parent() != null:
					tn.get_parent().remove_child(tn)
				tn.queue_free()
	if items.is_empty() and si < shelf_nodes.size():
		var sh = shelf_nodes[si]
		if sh != null and is_instance_valid(sh):
			sh.visible = false
	tray.append(kind)
	cleared += 1
	coin_frac += COIN_PER_ITEM * revenue
	var whole := int(coin_frac)
	if whole > 0:
		coins += whole
		coin_frac -= float(whole)
	_resolve()
	_render_tray()
	_hud()
	busy = false
	_check()


func _resolve() -> void:
	while true:
		var counts := {}
		for k in tray:
			counts[k] = int(counts.get(k, 0)) + 1
		var hit := ""
		for k in counts:
			if int(counts[k]) >= 3:
				hit = str(k)
				break
		if hit == "":
			return
		var n := 0
		var i := 0
		while i < tray.size() and n < 3:
			if str(tray[i]) == hit:
				tray.remove_at(i)
				n += 1
			else:
				i += 1
		score += 30


func _check() -> void:
	var left := 0
	for s in shelves:
		left += (s as Array).size()
	if left == 0 and tray.size() == 0:
		_finish(true)
	elif tray.size() >= SLOTS:
		_finish(false)


func _finish(win: bool) -> void:
	if over:
		return
	over = true
	busy = false
	# coins are what the level collected, paid through the account when there is
	# a signed in session and to the local cache when there is not
	var slot := "sort%d_%d" % [int(Time.get_unix_time_from_system()), level]
	if not App.pay_cloud(0, float(coins), 0, slot):
		App.coins += float(coins)
	App.save_prefs()
	if win and level + 1 > best_level:
		best_level = level + 1
		_save_progress()
	# one of the placements, after the result is on screen, never before it. It
	# is deferred: the in-app browser is opened on the frame after the result is
	# drawn, not inside the tap that ended the level
	Ads.maybe_show.call_deferred("win" if win else "lose")
	_show_result(win)


func _show_result(win: bool) -> void:
	for c in overlay_box.get_children():
		overlay_box.remove_child(c)
		c.queue_free()

	var title := UI.lab(App.t("sort_win") if win else App.t("sort_lose"), 38,
		Color("2f6b22") if win else Color("b03a6a"), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(520, 0)
	overlay_box.add_child(title)

	var sub := UI.lab(App.t("sort_score") + " " + str(score), 24, Color("6b5a7d"), true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_box.add_child(sub)

	var crow := UI.hbox(6)
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_child(UI.Icon.new("coin", 26, Color("3f9c35")))
	crow.add_child(CargoUI.label("+%s" % App.count(coins), 26, Color("2f6b22"), true))
	overlay_box.add_child(crow)

	overlay_box.add_child(UI.spacer(4))

	var go := UI.button(App.t("sort_next") if win else App.t("sort_again"),
		Color("3f9c35"), CargoUI.WHITE, 27, 96, 20, true)
	go.pressed.connect(func():
		if win:
			start_level(level + 1)
		else:
			start_level(level))
	overlay_box.add_child(go)

	var home := UI.button(App.t("sort_home"), Color("efe9f5"), Color("6b5a7d"), 21, 74, 18, true)
	home.pressed.connect(_go_home)
	overlay_box.add_child(home)

	overlay.visible = true
	overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(overlay, "modulate:a", 1.0, 0.16)


func _go_home() -> void:
	# the back action out of a level is one of the placements; the surface lives
	# on the tree root, so it outlives the scene change
	Ads.maybe_show("back")
	get_tree().change_scene_to_file("res://main.tscn")


# ---------------- progress ----------------

func _load_progress() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		level = maxi(1, int(cf.get_value("sort", "level", 1)))
		best_level = maxi(level, int(cf.get_value("sort", "best", level)))


func _save_progress() -> void:
	var cf := ConfigFile.new()
	cf.set_value("sort", "level", best_level)
	cf.set_value("sort", "best", best_level)
	cf.save(SAVE_PATH)
