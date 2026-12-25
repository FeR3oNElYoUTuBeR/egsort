class_name RunHUD
extends CanvasLayer

# Run HUD, dressed with the Flat Casual UI kit (Khurdbeen, CC0).
# Pause, progress-to-boss bar with flag, coin panel, boss bar, upgrade cards.

const KIT := "res://assets/uiflat/"

var run: Node
var root: Control
var pct: Label
var coin_label: Label
var bar_fill: Control
var bar_w := 340.0
var boss_root: Control
var boss_fill: ColorRect
var cards := {}
var end_root: Control
var paused_overlay: Control

var font_disp: FontFile
var font_body: FontFile

static func build(r: Node) -> CanvasLayer:
	var h := RunHUD.new()
	h.run = r
	h.layer = 10
	return h

func _ready() -> void:
	# the HUD is the player's screen too, so it speaks his language: the display
	# face is kept for Latin, and every other language gets its own script font
	# Signage only for Latin. Every other language gets Noto, which is what the
	# rest of the app uses: the handwriting face is for short words on a card, not
	# for a 64 px headline or a number.
	font_body = UI.font_bold()
	font_disp = load("res://fonts/Signage-Bold.ttf") if App.lang == "en" else UI.font_bold()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_top()
	_boss_bar()
	_cards()
	_chevrons()
	_end_panel()
	_pause_overlay()

func _tex(path: String, pos: Vector2, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(KIT + path)
	t.position = pos
	t.size = size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(t)
	return t

func _label(txt: String, size: int, col: Color, pos: Vector2, sz: Vector2, disp: bool = true) -> Label:
	var l := Label.new()
	l.text = txt
	l.position = pos
	l.size = sz
	l.add_theme_font_override("font", font_disp if disp else font_body)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.14, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l

var squad_label: Label
var stage_label: Label = null

func _top() -> void:
	# pause
	var pb := TextureRect.new()
	pb.texture = load(KIT + "buttons/button-round-blue.png")
	pb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pb.stretch_mode = TextureRect.STRETCH_SCALE
	pb.position = Vector2(16, 24)
	pb.size = Vector2(76, 76)
	pb.mouse_filter = Control.MOUSE_FILTER_STOP
	pb.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			run.toggle_pause())
	root.add_child(pb)
	for i in range(2):
		var bar := ColorRect.new()
		bar.color = Color("ffffff")
		bar.position = Vector2(43 + i * 13, 46)
		bar.size = Vector2(9, 32)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bar)
	# the squad count, on screen and ticking: the player has to see the trade
	squad_label = _label("5", 30, Color("ffffff"), Vector2(104, 122), Vector2(352, 40))
	squad_label.add_theme_color_override("font_color", Color("ffe066"))
	# which stage of the level this is: the bar shows how far, this says where
	stage_label = _label("", 17, Color("ffffff"), Vector2(104, 92), Vector2(352, 26))
	stage_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))

	# progress frame
	var frame := ColorRect.new()
	frame.color = Color("0f3b2a")
	frame.position = Vector2(104, 26)
	frame.size = Vector2(352, 64)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	var inner := ColorRect.new()
	inner.color = Color("17603f")
	inner.position = Vector2(110, 32)
	inner.size = Vector2(340, 52)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(inner)
	bar_fill = ColorRect.new()
	bar_fill.color = Color("37d84a")
	bar_fill.position = Vector2(110, 32)
	bar_fill.size = Vector2(0, 52)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_fill)
	pct = _label("0%", 38, Color("ffffff"), Vector2(104, 26), Vector2(352, 64))
	var flag := TextureRect.new()
	flag.texture = load(KIT + "icons/ink/flag.png")
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flag.position = Vector2(462, 24)
	flag.size = Vector2(58, 58)
	flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flag)
	# coins
	var cp := TextureRect.new()
	cp.texture = load(KIT + "panels/panel-dark.png")
	cp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cp.stretch_mode = TextureRect.STRETCH_SCALE
	cp.position = Vector2(528, 26)
	cp.size = Vector2(180, 64)
	cp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cp)
	var coin := TextureRect.new()
	coin.texture = load(KIT + "items/item-coin.png")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.position = Vector2(536, 38)
	coin.size = Vector2(40, 40)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(coin)
	coin_label = _label("0", 28, Color("ffe066"), Vector2(578, 30), Vector2(122, 56))
	coin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _boss_bar() -> void:
	# drawn on root, same pattern as the progress bar, with the same safe margins
	boss_root = Control.new()
	boss_root.size = Vector2(720, 1280)
	boss_root.visible = false
	boss_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(boss_root)
	var bg := ColorRect.new()
	bg.color = Color("2a0d0d")
	bg.position = Vector2(60, 100)
	bg.size = Vector2(600, 48)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_root.add_child(bg)
	boss_fill = ColorRect.new()
	boss_fill.color = Color("e8362c")
	boss_fill.position = Vector2(64, 104)
	boss_fill.size = Vector2(592, 40)
	boss_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_root.add_child(boss_fill)
	var l := Label.new()
	l.text = App.t("hud_boss")
	l.position = Vector2(60, 100)
	l.size = Vector2(600, 48)
	l.add_theme_font_override("font", font_disp)
	l.add_theme_font_size_override("font_size", 28)
	l.add_theme_color_override("font_color", Color("ffffff"))
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.02, 0.02, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_root.add_child(l)

func _cards() -> void:
	var defs := [
		{"k": "fire", "t": App.t("hud_fire"), "icon": "icons/ink/bolt.png"},
		{"k": "dmg", "t": App.t("hud_dmg"), "icon": "icons/ink/bomb.png"},
		{"k": "rev", "t": App.t("hud_rev"), "icon": "items/item-coin.png"},
	]
	for i in range(3):
		var d: Dictionary = defs[i]
		var x := 14.0 + float(i) * 236.0
		var card := TextureRect.new()
		card.texture = load(KIT + "panels/card-dark.png")
		card.position = Vector2(x, 1036)
		card.size = Vector2(222, 140)
		card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card.stretch_mode = TextureRect.STRETCH_SCALE
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(card)
		# set the size again after entering the tree: the control clamps to the
		# texture's minimum size on add, which is what pushed the cards off screen
		card.size = Vector2(222, 140)
		# the icon that used to sit here was half outside the card's top edge, and the
		# title under it already says which upgrade the card is
		var t := _label(d["t"], 18, Color("ffffff"), Vector2(x, 1072), Vector2(222, 26))
		# the number gets its own box with room under it, so the pill below cannot
		# cut its bottom edge
		var pr := _label("0", 19, Color("ffe066"), Vector2(x, 1096), Vector2(222, 28))
		var k: String = d["k"]
		var b: Button = null
		b = _flat_pill(Vector2(x + 14, 1128), Vector2(194, 40), Color("2f6fe0"), App.t("hud_upgrade"), 17,
			func():
				if run.buy(k):
					_pop(b))
		cards[k] = {"price": pr, "btn": b}

# The pill control: one flat fill, no texture, and the word drawn by the Button
# itself so it is centred by the font's own ascent and descent. The kit's pill
# textures carried a lighter band across the top, and a separate label placed by
# hand sat low enough to clip Arabic descenders and Devanagari matras.
func _flat_pill(pos: Vector2, size: Vector2, col: Color, txt: String, fs: int, cb: Callable = Callable()) -> Button:
	var b := Button.new()
	b.position = pos
	b.size = size
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font_disp)
	b.add_theme_font_size_override("font_size", fs)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color("ffffff"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(size.y * 0.5))
	sb.set_border_width_all(0)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	if cb.is_valid():
		b.pressed.connect(cb)
	root.add_child(b)
	return b


func _pop(n: Control) -> void:
	var tw := create_tween()
	tw.tween_property(n, "modulate", Color(1.6, 1.6, 1.6), 0.06)
	tw.tween_property(n, "modulate", Color.WHITE, 0.12)

func _chevrons() -> void:
	var l := _label(">>>", 54, Color(0.35, 0.72, 1.0, 0.85), Vector2(560, 640), Vector2(150, 70))
	l.modulate = Color(1, 1, 1, 0.9)
	var tw := create_tween().set_loops()
	tw.tween_property(l, "position:x", 580.0, 0.6)
	tw.tween_property(l, "position:x", 560.0, 0.6)

func _end_panel() -> void:
	end_root = Control.new()
	end_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_root.visible = false
	root.add_child(end_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.06, 0.12, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_root.add_child(dim)
	var p := TextureRect.new()
	p.texture = load(KIT + "panels/window-dark.png")
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_SCALE
	p.position = Vector2(56, 400)
	p.size = Vector2(608, 460)
	end_root.add_child(p)
	var title := Label.new()
	title.name = "Title"
	title.text = App.t("hud_clear")
	title.position = Vector2(56, 424)
	title.size = Vector2(608, 100)
	title.add_theme_font_override("font", font_disp)
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("ffe066"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_root.add_child(title)
	var sub := Label.new()
	sub.name = "Sub"
	sub.text = ""
	sub.position = Vector2(56, 552)
	sub.size = Vector2(608, 136)
	# the scaled font needs the room: two lines at 36 need more than the old 100,
	# and a line that does not fit pushes a stray glyph out of the box
	sub.add_theme_constant_override("line_spacing", 6)
	sub.add_theme_font_override("font", font_body)
	sub.add_theme_font_size_override("font_size", 30)
	sub.add_theme_color_override("font_color", Color("ffffff"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_root.add_child(sub)
	var b := Button.new()
	b.text = App.t("hud_collect")
	b.position = Vector2(180, 700)
	b.size = Vector2(360, 96)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font_disp)
	b.add_theme_font_size_override("font_size", 40)
	for k2 in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k2, Color("ffffff"))
	var sb2 := StyleBoxFlat.new()
	# the app's own primary: nothing else in the game is that blue
	sb2.bg_color = Color("6b3fb0")
	sb2.set_corner_radius_all(48)
	sb2.set_border_width_all(0)
	sb2.content_margin_left = 10
	sb2.content_margin_right = 10
	b.add_theme_stylebox_override("normal", sb2)
	b.add_theme_stylebox_override("hover", sb2)
	b.add_theme_stylebox_override("pressed", sb2)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.pressed.connect(func(): run.collect())
	end_root.add_child(b)

func _pause_overlay() -> void:
	paused_overlay = Control.new()
	paused_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	paused_overlay.visible = false
	root.add_child(paused_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.06, 0.12, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	paused_overlay.add_child(dim)
	var l := Label.new()
	l.text = App.t("hud_paused")
	l.position = Vector2(0, 560)
	l.size = Vector2(720, 100)
	l.add_theme_font_override("font", font_disp)
	l.add_theme_font_size_override("font_size", 70)
	l.add_theme_color_override("font_color", Color("ffffff"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paused_overlay.add_child(l)
	var b := TextureRect.new()
	b.texture = load(KIT + "buttons/button-large-blue.png")
	b.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	b.stretch_mode = TextureRect.STRETCH_SCALE
	b.position = Vector2(200, 700)
	b.size = Vector2(320, 90)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			paused_overlay.visible = false
			run.toggle_pause())
	paused_overlay.add_child(b)
	var bl := Label.new()
	bl.text = App.t("hud_resume")
	bl.position = Vector2(200, 700)
	bl.size = Vector2(320, 90)
	bl.add_theme_font_override("font", font_disp)
	bl.add_theme_font_size_override("font_size", 38)
	bl.add_theme_color_override("font_color", Color("ffffff"))
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	paused_overlay.add_child(bl)

func tick(r: Node) -> void:
	if r == null:
		return
	var p: float = r._progress()
	pct.text = "%d%%" % int(round(p * 100.0))
	bar_fill.size = Vector2(bar_w * p, 54)
	coin_label.text = _short(r.coins)
	if squad_label != null:
		squad_label.text = str(r.soldiers.size())
	if stage_label != null:
		var st: int = int(r.wave_i) + 1
		var total: int = int(r.STAGES)
		stage_label.text = App.t("run_stage") % [mini(st, total), total]
	for k in cards:
		cards[k]["price"].text = _short(r.price[k])
	if not r.boss.is_empty() and r.boss.get("alive", false):
		boss_root.visible = true
		var f: float = clampf(float(r.boss["hp"]) / float(r.boss["max"]), 0.0, 1.0)
		boss_fill.size = Vector2(592, 40)
		boss_fill.scale = Vector2(maxf(f, 0.001), 1.0)
	if r.state == "paused":
		paused_overlay.visible = true

func show_end(win: bool, coins: int, kills: int) -> void:
	end_root.visible = true
	var t: Label = end_root.get_node("Title")
	var s: Label = end_root.get_node("Sub")
	t.text = App.t("hud_clear") if win else App.t("hud_lost")
	t.add_theme_color_override("font_color", Color("ffe066") if win else Color("ff6b5e"))
	# two lines, one direction each: a single line of "+5.0k coins 42 kills" in
	# Arabic comes out scrambled, because the runs run opposite ways
	s.text = "%s\n%s" % [App.t("hud_end_coins") % App.count(coins), App.t("hud_end_kills") % kills]

func _short(v) -> String:
	var n := int(v)
	if n >= 1000000:
		return "%.1fM" % (float(n) / 1000000.0)
	if n >= 1000:
		return "%.1fk" % (float(n) / 1000.0)
	return str(n)
