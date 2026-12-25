class_name CargoUI
extends RefCounted

# Cartoon-casual look taken from the reference screens: purple field, cream
# cards with a thick light border and a dark outline, glossy buttons, chunky
# outlined numbers, gold and blue treasure chests.

const BG_TOP := Color("7a5fe6")
const BG_MID := Color("4a2a6b")
const BG_LOW := Color("8f6686")
const OUTLINE := Color("2a1440")
const CARD := Color("efe7f4")
const CARD2 := Color("ddd3e6")
const CREAM := Color("fdf3dc")
const NAVY := Color("2b1758")
const NAVY2 := Color("3a2170")
const GOLD := Color("ffc23c")
const GOLD_DEEP := Color("e08c14")
const GOLD_LIP := Color("b96a08")
const GREEN := Color("7ed957")
const GREEN_DEEP := Color("4fae2e")
const GREEN_LIP := Color("2f7a18")
const INK := Color("3a2352")
const WHITE := Color("ffffff")


static func _sb(bg: Color, radius: int, border: Color, bw: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if bw > 0:
		s.set_border_width_all(bw)
		s.border_color = border
	s.shadow_color = Color(0.09, 0.02, 0.16, 0.45)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 5)
	s.content_margin_left = 0
	s.content_margin_right = 0
	s.content_margin_top = 0
	s.content_margin_bottom = 0
	return s


static func panel(bg: Color, radius: int = 24, pad: int = 16, border: Color = WHITE, bw: int = 3) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _sb(bg, radius, border, bw)
	p.add_theme_stylebox_override("panel", s)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", pad)
	m.add_theme_constant_override("margin_right", pad)
	m.add_theme_constant_override("margin_top", pad)
	m.add_theme_constant_override("margin_bottom", pad)
	p.add_child(m)
	return p


static func body(p: PanelContainer) -> Control:
	return p.get_child(0)


static func label(text: String, size: int, col: Color, bold: bool = true, outline: bool = false, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if bold:
		var f := UI.font_bold()
		if f != null:
			l.add_theme_font_override("font", f)
	if font != null:
		l.add_theme_font_override("font", font)
	if outline:
		l.add_theme_constant_override("outline_size", maxi(3, int(size * 0.34)))
		l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("line_spacing", 5)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.25))
	return l


static func wrap(text: String, size: int, col: Color, bold: bool = false) -> Label:
	var l := label(text, size, col, bold)
	# label() only sets a font when bold, and the project's default theme face is
	# the handwriting one: without this every wrapped body line came out in it
	var f := UI.font_bold() if bold else UI.font_regular()
	if f != null:
		l.add_theme_font_override("font", f)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


# ---- glossy button -------------------------------------------------------

class Gloss extends Control:
	var text := ""
	var base := Color("ffc23c")
	var deep := Color("e08c14")
	var lip := Color("b96a08")
	var fg := Color("4a2a06")
	var fs := 18
	var radius := 18
	var pressed_cb: Callable

	# the type pass reaches every other control through its theme font size; this
	# one carries its own, so it takes the same factor here
	func scale_type(k: float) -> void:
		fs = int(round(fs * k))
		custom_minimum_size.y = custom_minimum_size.y * k
		radius = int(round(radius * k))
		queue_redraw()

	func _init(t: String, b: Color, d: Color, l: Color, f: Color, size: int = 18) -> void:
		text = t
		base = b
		deep = d
		lip = l
		fg = f
		fs = size
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(0, 56)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# drop shadow
		var sh := StyleBoxFlat.new()
		sh.bg_color = Color(0.09, 0.02, 0.16, 0.5)
		sh.set_corner_radius_all(radius)
		draw_style_box(sh, Rect2(0, 6, w, h - 6))
		# lip
		var ls := StyleBoxFlat.new()
		ls.bg_color = lip
		ls.set_corner_radius_all(radius)
		draw_style_box(ls, Rect2(0, 4, w, h - 4))
		# body
		var bs := StyleBoxFlat.new()
		bs.bg_color = deep
		bs.set_corner_radius_all(radius)
		draw_style_box(bs, Rect2(0, 0, w, h - 8))
		var bs2 := StyleBoxFlat.new()
		bs2.bg_color = base
		bs2.set_corner_radius_all(radius)
		bs2.border_width_top = 2
		bs2.border_width_left = 2
		bs2.border_width_right = 2
		bs2.border_color = base.lightened(0.35)
		draw_style_box(bs2, Rect2(0, 0, w, h - 14))
		# top highlight
		var hs := StyleBoxFlat.new()
		hs.bg_color = Color(1, 1, 1, 0.35)
		hs.set_corner_radius_all(int(radius * 0.8))
		draw_style_box(hs, Rect2(w * 0.06, 5, w * 0.88, maxf(6.0, (h - 14) * 0.34)))
		# text
		var f: Font = UI.font_bold()
		if f == null:
			f = ThemeDB.fallback_font
		var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tp := Vector2((w - ts.x) * 0.5, (h - 14 + ts.y * 0.62) * 0.5)
		draw_string_outline(f, tp + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(1, 1, 1, 0.55))
		draw_string(f, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if pressed_cb.is_valid():
				pressed_cb.call()
			accept_event()


static func gold_button(text: String, size: int = 18, height: int = 56, cb: Callable = Callable()) -> Control:
	var b := Gloss.new(text, GOLD, GOLD_DEEP, GOLD_LIP, Color("4a2a06"), size)
	b.custom_minimum_size = Vector2(0, height)
	b.pressed_cb = cb
	return b


static func tex_button(text: String, tex_path: String, height: int = 58, fcol: Color = Color("4a2a06"), fs: int = 19, cb: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tex: Texture2D = load(tex_path)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = 26
	sb.texture_margin_right = 26
	sb.texture_margin_top = 15
	sb.texture_margin_bottom = 17
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", fcol)
	b.add_theme_color_override("font_hover_color", fcol)
	b.add_theme_color_override("font_pressed_color", fcol)
	var f: Font = UI.font_bold()
	if f != null:
		b.add_theme_font_override("font", f)
	b.add_theme_constant_override("outline_size", 5)
	b.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.65))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func blue_button(text: String, size: int = 18, height: int = 52, cb: Callable = Callable()) -> Control:
	var b := Gloss.new(text, Color("4aa8f0"), Color("2f7fc4"), Color("1d5c93"), Color("ffffff"), size)
	b.custom_minimum_size = Vector2(0, height)
	b.pressed_cb = cb
	return b


static func grey_button(text: String, size: int = 15, height: int = 50, cb: Callable = Callable()) -> Control:
	var b := Gloss.new(text, Color("cfc7d8"), Color("a89dbb"), Color("7d7291"), Color("2b2140"), size)
	b.custom_minimum_size = Vector2(0, height)
	b.pressed_cb = cb
	return b


static func green_button(text: String, size: int = 16, height: int = 50, cb: Callable = Callable()) -> Control:
	var b := Gloss.new(text, GREEN, GREEN_DEEP, GREEN_LIP, Color("0f3a06"), size)
	b.custom_minimum_size = Vector2(0, height)
	b.pressed_cb = cb
	return b


# ---- progress track ------------------------------------------------------

class Track extends Control:
	var ratio := 0.0
	var rtl := true
	var h := 18.0

	func _init(r: float = 0.0, height: float = 18.0) -> void:
		ratio = r
		h = height
		custom_minimum_size = Vector2(0, h)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var hh := size.y
		# a light track: an empty bar has to read as empty, not as a solid fill
		var back := StyleBoxFlat.new()
		back.bg_color = Color("e8e0f3")
		back.set_corner_radius_all(int(hh * 0.5))
		back.border_width_top = 2
		back.border_width_bottom = 2
		back.border_color = Color("d5c9e8")
		draw_style_box(back, Rect2(0, 0, w, hh))
		var r: float = clampf(ratio, 0.0, 1.0)
		if r > 0.0:
			var fw: float = maxf(hh, w * r)
			var fx: float = 0.0 if not rtl else w - fw
			var fill := StyleBoxFlat.new()
			fill.bg_color = CargoUI.GOLD
			fill.set_corner_radius_all(int(hh * 0.5))
			draw_style_box(fill, Rect2(fx, 0, fw, hh))
			var gl := StyleBoxFlat.new()
			gl.bg_color = Color(1, 1, 1, 0.38)
			gl.set_corner_radius_all(int(hh * 0.35))
			draw_style_box(gl, Rect2(fx + 3, 2, maxf(2.0, fw - 6), maxf(3.0, hh * 0.30)))


static func track(ratio: float, height: float = 18.0) -> Control:
	var t := Track.new(ratio, height)
	t.rtl = App.is_rtl()
	return t


# ---- chest ---------------------------------------------------------------

class Chest extends Control:
	var kind := "gold"
	var s := 40.0

	func _init(k: String = "gold", size: float = 40.0) -> void:
		kind = k
		s = size
		custom_minimum_size = Vector2(s, s)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		CargoUI.draw_chest(self, Rect2(0, 0, s, s), kind)


const OUTLINE_C := Color("2a1440")


static func _box(col: Color, radius: int, bw: int, border: Color = OUTLINE_C) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.set_border_width_all(bw)
		sb.border_color = border
	return sb


const CHEST_TEX := preload("res://assets/khur/item-chest.png")


static func draw_chest(ci: CanvasItem, rect: Rect2, kind: String = "gold", tint: Color = Color(1, 1, 1, 1)) -> void:
	# the real chest art from the Flat Casual pack; the kind argument is kept so
	# the call sites stay simple, the art carries its own colour. tint is how a
	# chest shows whether it has been reached yet.
	ci.draw_texture_rect(CHEST_TEX, rect, false, tint)


static func draw_track(ci: CanvasItem, rect: Rect2, ratio: float, rtl: bool, fill_col: Color = GOLD) -> void:
	var w := rect.size.x
	var hh := rect.size.y
	var back := StyleBoxFlat.new()
	back.bg_color = NAVY
	back.set_corner_radius_all(int(hh * 0.5))
	back.border_width_top = 2
	back.border_width_bottom = 2
	back.border_color = NAVY2
	ci.draw_style_box(back, Rect2(rect.position.x, rect.position.y, w, hh))
	var r: float = clampf(ratio, 0.0, 1.0)
	if r <= 0.0:
		return
	var fw: float = maxf(hh, w * r)
	var fx: float = rect.position.x + (0.0 if not rtl else w - fw)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(int(hh * 0.5))
	ci.draw_style_box(fill, Rect2(fx, rect.position.y, fw, hh))
	var gl := StyleBoxFlat.new()
	gl.bg_color = Color(1, 1, 1, 0.38)
	gl.set_corner_radius_all(int(hh * 0.35))
	ci.draw_style_box(gl, Rect2(fx + 3, rect.position.y + 2, maxf(2.0, fw - 6), maxf(3.0, hh * 0.30)))


static func chest(kind: String = "gold", size: float = 40.0) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(size, size)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(Chest.new(kind, size))
	return holder


class IconOn extends Control:
	var bg := Color("f6ecff")
	var d := 48.0
	var icon_kind := "tasks"
	var icon_col := Color("6b3fb0")
	var icon_size := 24.0

	func _init(diameter: float, color: Color, kind: String, ic: Color, isize: float) -> void:
		d = diameter
		bg = color
		icon_kind = kind
		icon_col = ic
		icon_size = isize
		custom_minimum_size = Vector2(d, d)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(d * 0.5, d * 0.5)
		draw_circle(c + Vector2(0, 2), d * 0.5, Color(0.09, 0.02, 0.16, 0.26))
		draw_circle(c, d * 0.5, bg)
		draw_arc(c, d * 0.5 - 1.5, 0.0, TAU, 40, Color(1, 1, 1, 0.9), 2.5)
		var ic := UI.Icon.new(icon_kind, icon_size, icon_col)
		ic.position = c - Vector2(icon_size, icon_size) * 0.5
		add_child(ic)


static func disc(diameter: float, bg: Color, icon_kind: String, icon_col: Color, icon_size: float = 24.0) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(diameter, diameter)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(IconOn.new(diameter, bg, icon_kind, icon_col, icon_size))
	return holder


# ---- background ----------------------------------------------------------

class Field extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), CargoUI.BG_MID)
		# radial glow behind the top of the screen
		var c := Vector2(w * 0.5, h * 0.22)
		var steps := 26
		for i in range(steps, 0, -1):
			var t := float(i) / float(steps)
			var r := maxf(w, h) * 0.75 * t
			var a := 0.045 * (1.0 - t) * 3.0
			draw_circle(c, r, Color(CargoUI.BG_TOP.r, CargoUI.BG_TOP.g, CargoUI.BG_TOP.b, a))
		# faint scene silhouettes: distant arches and a ground line
		var sil := Color(1, 1, 1, 0.045)
		for i in range(4):
			var cx := w * (0.12 + 0.26 * float(i))
			draw_circle(Vector2(cx, h * 0.90), w * 0.22, sil)
		draw_rect(Rect2(0, h * 0.93, w, h * 0.07), Color(0.05, 0.01, 0.12, 0.35))


static func field() -> Control:
	return Field.new()


# ---- daily chest track ---------------------------------------------------

class ChestTrack2 extends Control:
	var pct := 0.0
	var rtl := true

	func _init(p: float = 0.0) -> void:
		pct = p
		rtl = App.is_rtl()
		custom_minimum_size = Vector2(0, 112)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var pad := 30.0
		var y := 58.0
		var f: Font = UI.font_bold()
		if f == null:
			f = ThemeDB.fallback_font
		CargoUI.draw_track(self, Rect2(pad, y - 8, w - pad * 2, 16), pct / 100.0, rtl)
		# four chests, at 25, 50, 75 and 100: nothing is lit before the first one
		var marks := [25.0, 50.0, 75.0, 100.0]
		for i in range(marks.size()):
			var frac: float = marks[i] / 100.0
			var x: float = pad + (w - pad * 2) * (1.0 - frac if rtl else frac)
			var kind := "gold" if i == marks.size() - 1 else "blue"
			# a chest is lit once the bar has passed it and dim until then, so the
			# row reads as progress rather than as decoration
			var lit: bool = pct >= marks[i]
			var tint := Color(1, 1, 1, 1) if lit else Color(0.42, 0.40, 0.55, 0.55)
			CargoUI.draw_chest(self, Rect2(x - 17, y - 32, 34, 34), kind, tint)
			var txt := str(int(marks[i]))
			var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
			var tp := Vector2(x - ts.x * 0.5, y + 34)
			draw_string_outline(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, CargoUI.OUTLINE)
			draw_string(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("ffe14d"))
