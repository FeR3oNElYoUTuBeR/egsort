class_name UI
extends RefCounted

# ---------- palette ----------
const BG      := Color("0b0e14")
const CARD    := Color("161c28")
const CARD2   := Color("1d2532")
const LINE    := Color("28323f")
const TXT     := Color("eef2f8")
const MUTED   := Color("8a97ab")
const GEM     := Color("5b8cff")
const GEM2    := Color("8f6bff")
const COIN    := Color("2ad07a")
const GOLD    := Color("f5c451")
# arena palette: the hall, the signage, the ropes, the brick
const ARENA_BG    := Color("100c0a")
const ARENA_CARD  := Color("241a14")
const ARENA_CARD2 := Color("2f221a")
const ARENA_LINE  := Color("4a3227")
const ARENA_GOLD  := Color("f2b52e")
const ARENA_RED   := Color("c0392b")
const ARENA_BRICK := Color("7a4a34")
const ARENA_GO    := Color("3f9e5a")
const ARENA_CLAIM := Color("e08a2a")
const DANGER  := Color("ff6b6b")
const WHITE   := Color("ffffff")

static var _reg: Font = null
static var _bold: Font = null

static func _fallbacks() -> Array:
	var out: Array = []
	# the SC subset only holds the glyphs that existed when it was cut, so a new
	# Chinese string came out as empty boxes. Hand-Chinese is the full face and is
	# already in the build, so it backs the subset up.
	for p in ["res://fonts/NotoSansDevanagari-Regular.ttf", "res://fonts/NotoSansSC-Subset.ttf", "res://fonts/Hand-Chinese.ttf", "res://fonts/Signage-Bold.ttf"]:
		if ResourceLoader.exists(p) or FileAccess.file_exists(p):
			var f := _load_font(p)
			if f != null:
				out.append(f)
	return out

# the player asked for the phone's own font, not a face shipped inside the app:
# every screen draws in the system sans, and the bundled faces sit behind it as
# fallbacks, so a script the phone's font does not carry - Arabic first of all -
# still has a face to land on
static func _system_font(weight: int, fallback_path: String) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["sans-serif", "Roboto", "Noto Sans", "Noto Sans Arabic"])
	f.font_weight = weight
	f.allow_system_fallback = true
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	var fb: Array = []
	var own := _load_font(fallback_path)
	if own != null:
		fb.append(own)
	for extra in _fallbacks():
		if extra != own:
			fb.append(extra)
	if fb.size() > 0:
		f.fallbacks = fb
	return f

static func font_regular() -> Font:
	if _reg == null:
		_reg = _system_font(500, "res://fonts/NotoSansArabic-Regular.ttf")
	return _reg

static func font_bold() -> Font:
	if _bold == null:
		_bold = _system_font(800, "res://fonts/NotoSansArabic-Bold.ttf")
	return _bold

static func _load_font(path: String) -> Font:
	# ResourceLoader first: in an exported build the raw .ttf is not in the pack,
	# only its imported form behind a remap, so load_dynamic_font (which reads
	# the file itself) fails there while ResourceLoader resolves the remap.
	var res = ResourceLoader.load(path)
	if res is Font:
		return res
	var ff = FontFile.new()
	if ff.has_method("load_dynamic_font"):
		var err: int = ff.load_dynamic_font(path)
		if err == OK:
			return ff
	push_warning("VORTX: missing font " + path)
	return null

static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_regular()
	t.default_font_size = 16
	return t

# ---------- layout ----------
static func vbox(sep: int = 12) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b

static func hbox(sep: int = 10) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b

static func margin(all: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", all)
	m.add_theme_constant_override("margin_right", all)
	m.add_theme_constant_override("margin_top", all)
	m.add_theme_constant_override("margin_bottom", all)
	return m

static func spacer(h: float = 0.0) -> Control:
	var c := Control.new()
	if h > 0.0:
		c.custom_minimum_size = Vector2(0, h)
	return c

static func grow() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func lab(txt: String, size: int = 16, col: Color = TXT, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	# always pin the font, so Arabic/Hindi/Chinese render the same whether or not
	# a theme is inherited (the fight scene runs without one in captures)
	l.add_theme_font_override("font", font_bold() if bold else font_regular())
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

static func wrap_lab(txt: String, size: int = 15, col: Color = MUTED, bold: bool = false) -> Label:
	var l := lab(txt, size, col, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

# ---------- styles ----------
static func flat(bg: Color, radius: int = 18, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	return sb

static func card(bg: Color = CARD, radius: int = 18, border: Color = Color(0, 0, 0, 0), border_w: int = 0, pad: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(bg, radius, border, border_w))
	p.add_child(margin(pad))
	return p

static func card_body(p: PanelContainer) -> MarginContainer:
	return p.get_child(0) as MarginContainer

static func button(txt: String, bg: Color, fg: Color = TXT, size: int = 18, height: int = 54, radius: int = 16, bold: bool = true) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_focus_color", fg)
	b.add_theme_color_override("font_disabled_color", Color(fg.r, fg.g, fg.b, 0.4))
	if bold:
		b.add_theme_font_override("font", font_bold())
	b.add_theme_stylebox_override("normal", flat(bg, radius))
	b.add_theme_stylebox_override("hover", flat(bg.lightened(0.06), radius))
	b.add_theme_stylebox_override("pressed", flat(bg.darkened(0.10), radius))
	b.add_theme_stylebox_override("disabled", flat(Color(bg.r, bg.g, bg.b, 0.32), radius))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b

static func ghost_button(txt: String, size: int = 15, col: Color = MUTED) -> Button:
	var b := button(txt, CARD2, col, size, 38, 12, false)
	return b

# Khurdbeen Flat Casual UI (CC0): the real icon art, used instead of drawing
const TEX_ICONS := {
	"gem": preload("res://assets/khur/item-gem.png"),
	"coin": preload("res://assets/khur/item-coin.png"),
	"chest": preload("res://assets/khur/item-chest.png"),
	"gift": preload("res://assets/khur/item-gift.png"),
	"star": preload("res://assets/khur/star-full.png"),
	"star_empty": preload("res://assets/khur/star-empty.png"),
	"energy": preload("res://assets/khur/item-energy.png"),
	"heart": preload("res://assets/khur/item-heart.png"),
	"key": preload("res://assets/khur/item-key.png"),
	"back": preload("res://assets/khur/i_back.png"),
	"next": preload("res://assets/khur/i_arrow-right.png"),
	"prev": preload("res://assets/khur/i_arrow-left.png"),
	"bolt": preload("res://assets/khur/i_bolt.png"),
	"calendar": preload("res://assets/khur/i_calendar.png"),
	"chat": preload("res://assets/khur/i_chat.png"),
	"check": preload("res://assets/khur/i_check.png"),
	"close": preload("res://assets/khur/i_close.png"),
	"clock": preload("res://assets/khur/i_clock.png"),
	"crown": preload("res://assets/khur/i_crown.png"),
	"dice": preload("res://assets/khur/i_dice.png"),
	"edit": preload("res://assets/khur/i_edit.png"),
	"eye": preload("res://assets/khur/i_eye.png"),
	"fire": preload("res://assets/khur/i_fire.png"),
	"flag": preload("res://assets/khur/i_flag.png"),
	"cart": preload("res://assets/khur/i_cart.png"),
	"download": preload("res://assets/khur/i_download.png"),
	"bulb": preload("res://assets/khur/i_bulb.png"),
	"camera": preload("res://assets/khur/i_camera.png"),
	"bomb": preload("res://assets/khur/i_bomb.png"),
}

# old kind names -> the pack's icon
const TEX_ALIAS := {
	"trophy": "crown",
	# the bar's icons have to mean what their screens are: a checklist for the
	# daily tasks, a chart for the upgrades. The gift for referrals was already
	# right. A calendar said "schedule" and a flag said "goal", which is not what
	# either screen is.
	"referrals": "gift",
	"play": "eye",
	"videos": "camera",
}

static func icon_button(kind: String, dim: int = 42, active: bool = false, col: Color = MUTED, size: float = 22.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(dim, dim)
	b.add_theme_stylebox_override("normal", flat(Color("1b2440") if active else CARD2, int(dim / 2)))
	b.add_theme_stylebox_override("hover", flat(Color("243050"), int(dim / 2)))
	b.add_theme_stylebox_override("pressed", flat(Color("17203a"), int(dim / 2)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(Icon.new(kind, size, COIN if active else col))
	b.add_child(c)
	return b

static func pill(txt: String, bg: Color, fg: Color, size: int = 14, icon_kind: String = "", icon_col: Color = Color(1, 1, 1, 1)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(bg, 14))
	var m := margin(0)
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	var h := hbox(6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_kind != "":
		h.add_child(Icon.new(icon_kind, 15.0, icon_col))
	h.add_child(lab(txt, size, fg, true))
	m.add_child(h)
	p.add_child(m)
	return p

static func field(placeholder: String, text: String = "", size: int = 16) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.text = text
	le.custom_minimum_size = Vector2(0, 48)
	le.add_theme_font_size_override("font_size", size)
	le.add_theme_color_override("font_color", TXT)
	le.add_theme_color_override("font_placeholder_color", Color(MUTED.r, MUTED.g, MUTED.b, 0.7))
	le.add_theme_color_override("caret_color", COIN)
	var sb := flat(CARD2, 12, LINE, 1)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	le.add_theme_stylebox_override("normal", sb)
	var sb2 := flat(CARD2, 12, GEM, 1)
	sb2.content_margin_left = 12
	sb2.content_margin_right = 12
	sb2.content_margin_top = 8
	sb2.content_margin_bottom = 8
	le.add_theme_stylebox_override("focus", sb2)
	return le

static func progress(value: float, maxv: float, fill: Color, height: int = 12) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = maxv
	pb.value = value
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height)
	# a recessed warm rail, not a blue track: dark stone with a lip, gold fill
	pb.add_theme_stylebox_override("background", flat(Color("1a120e"), int(height / 2)))
	pb.add_theme_stylebox_override("fill", flat(fill, int(height / 2)))
	if App.is_rtl():
		# in Arabic the rail fills from the right, the way the language reads
		pb.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	return pb

static func circle(col: Color, d: float = 40.0, child: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(d, d)
	p.add_theme_stylebox_override("panel", flat(col, int(d / 2)))
	if child != null:
		var c := CenterContainer.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(child)
		p.add_child(c)
	return p

# ---------- drawn vector icons ----------
class Icon:
	extends Control
	var kind := "tasks"
	var col := Color("8a97ab")
	var s := 22.0

	func _init(k: String = "tasks", size: float = 22.0, c: Color = Color("8a97ab")) -> void:
		kind = k
		s = size
		col = c
		custom_minimum_size = Vector2(s, s)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := s / 22.0
		var lw := maxf(1.4, 2.4 * w)
		var k: String = kind
		if TEX_ALIAS.has(k):
			k = TEX_ALIAS[k]
		if TEX_ICONS.has(k):
			draw_texture_rect(TEX_ICONS[k], Rect2(0, 0, s, s), false, Color(1, 1, 1, 1))
			return
		match kind:
			"gem":
				var c := Vector2(s * 0.5, s * 0.5)
				var r := s * 0.48
				var pts := PackedVector2Array([
					c + Vector2(0, -r), c + Vector2(r * 0.9, -r * 0.2),
					c + Vector2(r * 0.5, r), c + Vector2(-r * 0.5, r),
					c + Vector2(-r * 0.9, -r * 0.2),
				])
				draw_colored_polygon(pts, Color("6f8dff") if col == MUTED else col)
				draw_line(c + Vector2(0, -r), c + Vector2(-r * 0.9, -r * 0.2), Color(1, 1, 1, 0.45), lw)
				draw_line(c + Vector2(0, -r), c + Vector2(r * 0.9, -r * 0.2), Color(1, 1, 1, 0.3), lw)
			"star":
				var sc := Vector2(s * 0.5, s * 0.52)
				var ro := s * 0.46
				var ri := s * 0.19
				var pts := PackedVector2Array()
				for i in range(10):
					var ang := -PI * 0.5 + TAU * float(i) / 10.0
					var rr := ro if i % 2 == 0 else ri
					pts.append(sc + Vector2(cos(ang), sin(ang)) * rr)
				draw_colored_polygon(pts, col)
				draw_polyline(pts + PackedVector2Array([pts[0]]), col.darkened(0.35), lw)
			"coin":
				var c2 := Vector2(s * 0.5, s * 0.5)
				var base: Color = Color("2ad07a") if col == MUTED else col
				draw_circle(c2, s * 0.48, base.darkened(0.18))
				draw_circle(c2, s * 0.40, base)
				draw_circle(c2, s * 0.28, base.lightened(0.22))
				draw_arc(c2, s * 0.40, 0.0, TAU, 28, Color(1, 1, 1, 0.35), lw)
			"tasks":
				for i in range(3):
					var y := 4.0 + float(i) * 7.0
					draw_rect(Rect2(Vector2(2.0, y - 2.0) * w, Vector2(5, 5) * w), col, false, lw)
					draw_line(Vector2(10.0, y) * w, Vector2(20.0, y) * w, col, lw)
			"referrals":
				draw_circle(Vector2(7.5, 6.5) * w, 3.1 * w, col)
				draw_arc(Vector2(7.5, 16.0) * w, 5.2 * w, 0.08 * PI, 0.92 * PI, 18, col, lw)
				draw_circle(Vector2(16.5, 8.5) * w, 2.5 * w, col)
				draw_arc(Vector2(16.5, 16.0) * w, 4.0 * w, 0.08 * PI, 0.92 * PI, 16, col, lw)
			"levels":
				draw_rect(Rect2(Vector2(3.0, 13.0) * w, Vector2(4.5, 7.0) * w), col)
				draw_rect(Rect2(Vector2(9.0, 8.0) * w, Vector2(4.5, 12.0) * w), col)
				draw_rect(Rect2(Vector2(15.0, 3.0) * w, Vector2(4.5, 17.0) * w), col)
			"trophy":
				draw_line(Vector2(5.5, 5.0) * w, Vector2(16.5, 5.0) * w, col, lw)
				draw_line(Vector2(5.5, 5.0) * w, Vector2(5.5, 8.0) * w, col, lw)
				draw_line(Vector2(16.5, 5.0) * w, Vector2(16.5, 8.0) * w, col, lw)
				draw_arc(Vector2(11.0, 8.0) * w, 5.5 * w, 0.0, PI, 20, col, lw)
				draw_line(Vector2(11.0, 13.5) * w, Vector2(11.0, 18.0) * w, col, lw)
				draw_line(Vector2(6.5, 19.0) * w, Vector2(15.5, 19.0) * w, col, lw)
			"gear":
				# chunky filled cog so it sits at the same weight as the pack icons
				var cc := Vector2(11.0, 11.0) * w
				for i in range(8):
					var a := TAU * float(i) / 8.0
					var d := Vector2(cos(a), sin(a))
					var nrm := Vector2(-sin(a), cos(a))
					var p1: Vector2 = cc + d * 6.2 * w + nrm * 2.1 * w
					var p2: Vector2 = cc + d * 6.2 * w - nrm * 2.1 * w
					var p3: Vector2 = cc + d * 9.4 * w - nrm * 1.5 * w
					var p4: Vector2 = cc + d * 9.4 * w + nrm * 1.5 * w
					draw_colored_polygon(PackedVector2Array([p1, p2, p3, p4]), col)
				draw_circle(cc, 6.6 * w, col)
				draw_circle(cc, 2.7 * w, Color(1, 1, 1, 1))
			"chest":
				var bw := 15.0 * w
				var bh := 11.0 * w
				var bx := (s - bw) * 0.5
				var by := s * 0.42
				draw_rect(Rect2(Vector2(bx, by), Vector2(bw, bh)), col, true)
				draw_rect(Rect2(Vector2(bx, by - 4.0 * w), Vector2(bw, 4.0 * w)), col.lightened(0.18), true)
				draw_rect(Rect2(Vector2(bx + bw * 0.5 - 1.6 * w, by - 2.0 * w), Vector2(3.2 * w, 5.5 * w)), Color(0, 0, 0, 0.55), true)
			"bolt":
				var pts2 := PackedVector2Array([
					Vector2(s * 0.56, s * 0.06), Vector2(s * 0.30, s * 0.52),
					Vector2(s * 0.48, s * 0.52), Vector2(s * 0.40, s * 0.94),
					Vector2(s * 0.72, s * 0.42), Vector2(s * 0.52, s * 0.42),
				])
				draw_colored_polygon(pts2, col)
			"clock":
				var c3 := Vector2(s * 0.5, s * 0.52)
				draw_arc(c3, s * 0.40, 0.0, TAU, 26, col, lw)
				draw_line(c3, c3 + Vector2(0, -s * 0.24), col, lw)
				draw_line(c3, c3 + Vector2(s * 0.18, 0), col, lw)
			"play":
				var pts3 := PackedVector2Array([
					Vector2(s * 0.34, s * 0.20), Vector2(s * 0.34, s * 0.80), Vector2(s * 0.80, s * 0.50),
				])
				draw_colored_polygon(pts3, col)
			"gift":
				var gw := 13.0 * w
				var gx := (s - gw) * 0.5
				draw_rect(Rect2(Vector2(gx, s * 0.42), Vector2(gw, gw * 0.72)), col, true)
				draw_rect(Rect2(Vector2(gx - 2.0 * w, s * 0.34), Vector2(gw + 4.0 * w, 4.0 * w)), col.lightened(0.2), true)
				draw_rect(Rect2(Vector2(s * 0.5 - 1.6 * w, s * 0.34), Vector2(3.2 * w, gw * 0.80)), Color(0, 0, 0, 0.4), true)
			"crown":
				var pts4 := PackedVector2Array([
					Vector2(s * 0.18, s * 0.72), Vector2(s * 0.18, s * 0.34), Vector2(s * 0.34, s * 0.50),
					Vector2(s * 0.50, s * 0.24), Vector2(s * 0.66, s * 0.50), Vector2(s * 0.82, s * 0.34),
					Vector2(s * 0.82, s * 0.72),
				])
				draw_colored_polygon(pts4, col)
			"back":
				var back_pts := PackedVector2Array([Vector2(13.5, 4.0) * w, Vector2(6.0, 11.0) * w, Vector2(13.5, 18.0) * w])
				if App.is_rtl():
					for i in range(back_pts.size()):
						back_pts[i].x = s - back_pts[i].x
				draw_polyline(back_pts, col, lw)
			"globe":
				var c3 := Vector2(11.0, 11.0) * w
				draw_arc(c3, 8.0 * w, 0.0, TAU, 26, col, lw)
				draw_line(Vector2(3.0, 11.0) * w, Vector2(19.0, 11.0) * w, col, lw)
				draw_arc(c3, 4.2 * w, 0.0, TAU, 20, col, lw)
			"next":
				var n_pts := PackedVector2Array([Vector2(8.5, 4.0) * w, Vector2(16.0, 11.0) * w, Vector2(8.5, 18.0) * w])
				if App.is_rtl():
					for i in range(n_pts.size()):
						n_pts[i].x = s - n_pts[i].x
				draw_polyline(n_pts, col, lw)
			"check":
				draw_polyline(PackedVector2Array([Vector2(4.5, 11.0) * w, Vector2(9.0, 16.5) * w, Vector2(17.5, 5.5) * w]), col, lw + 0.6)
			"lock":
				draw_rect(Rect2(Vector2(5.0, 10.0) * w, Vector2(12.0, 9.0) * w), col, false, lw)
				draw_arc(Vector2(11.0, 10.0) * w, 3.5 * w, PI, TAU, 16, col, lw)
			"copy":
				draw_rect(Rect2(Vector2(3.0, 3.0) * w, Vector2(11.0, 11.0) * w), col, false, lw)
				draw_rect(Rect2(Vector2(8.0, 8.0) * w, Vector2(11.0, 11.0) * w), col, false, lw)
			_:
				draw_circle(Vector2(11.0, 11.0) * w, 5.0 * w, col)

static func font_hand(lang_code: String = "") -> Font:
	var l := lang_code
	if l == "":
		l = App.lang
	var path := "res://fonts/Hand-Latin.ttf"
	if l == "ar":
		path = "res://fonts/Hand-Arabic.ttf"
	elif l == "hi":
		path = "res://fonts/Hand-Hindi.ttf"
	elif l == "zh":
		path = "res://fonts/Hand-Chinese.ttf"
	var f: Font = load(path)
	return f if f != null else font_bold()


# Grow the type and the touch targets of a finished screen in one pass: every
# theme font size on every control, and the height of anything a finger hits.
# One pass rather than hundreds of call sites, so no screen is left behind.
# Grow the type and the touch targets of a finished screen in one pass: every
# theme font size on every control, and the height of anything a finger hits.
# One pass rather than hundreds of call sites, so no screen is left behind.
static func scale_type(n: Node) -> void:
	if n.has_meta("ts_done"):
		return
	for c in n.get_children():
		scale_type(c)
	if n is Control:
		var ctl := n as Control
		ctl.set_meta("ts_done", true)
		if ctl.has_theme_font_size_override("font_size"):
			var fs := ctl.get_theme_font_size("font_size")
			if fs > 0:
				ctl.add_theme_font_size_override("font_size", App.ts(fs))
		if ctl is Button or ctl is LineEdit or ctl is OptionButton or ctl is TextEdit:
			if ctl.custom_minimum_size.y > 0.0:
				ctl.custom_minimum_size.y = ctl.custom_minimum_size.y * App.TYPE_SCALE
		if ctl.has_method("scale_type"):
			ctl.scale_type(App.TYPE_SCALE)
