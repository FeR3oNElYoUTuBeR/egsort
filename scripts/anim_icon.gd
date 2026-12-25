extends Node

# ==============================================================
#  The two icons that say "you are not playing right now".
#  Drawn in code, not sprited: nothing added to the APK, sharp at
#  any size, and the loop is a pure function of t so a still frame
#  can be reproduced exactly for a screenshot.
# ==============================================================

# A cog that turns slowly. One revolution in eleven seconds reads as work
# being done; anything faster reads as a spinner waiting for a timeout.
class GearSpin extends Control:
	var s := 58.0
	var col := Color.WHITE
	var t := 0.0
	var turn_secs := 11.0

	func _init(size_px: float = 58.0, c: Color = Color.WHITE) -> void:
		s = size_px
		col = c
		custom_minimum_size = Vector2(s, s)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t = fmod(t + delta / turn_secs, 1.0)
		queue_redraw()

	func _draw() -> void:
		var w := s / 22.0
		var c := Vector2(s * 0.5, s * 0.5)
		var a0 := t * TAU
		# eight teeth, drawn as trapezoids so the rim stays the same weight
		for i in range(8):
			var a := a0 + TAU * float(i) / 8.0
			var d := Vector2(cos(a), sin(a))
			var n := Vector2(-sin(a), cos(a))
			var p1 := c + d * 6.0 * w + n * 2.0 * w
			var p2 := c + d * 6.0 * w - n * 2.0 * w
			var p3 := c + d * 9.1 * w - n * 1.4 * w
			var p4 := c + d * 9.1 * w + n * 1.4 * w
			draw_colored_polygon(PackedVector2Array([p1, p2, p3, p4]), col)
		# the body is a stroked ring, so the hole is the disc behind it and the
		# gear turns against the screen instead of carrying its own background
		draw_arc(c, 4.9 * w, 0.0, TAU, 48, col, 3.5 * w, true)
		# one shaded quarter, turning with the body: that is what makes the
		# rotation legible on a flat colour
		draw_arc(c, 4.9 * w, a0 + 0.6 * PI, a0 + 1.4 * PI, 20, Color(0, 0, 0, 0.13), 3.5 * w, true)
		draw_arc(c, 6.7 * w, a0, a0 + TAU, 40, Color(1, 1, 1, 0.16), 1.2 * w, true)


# A signal that reaches for the network, does not get it, and starts again.
# The origin dot is steady on purpose: a pulsing dot would read as a spinner.
class NetSignal extends Control:
	var s := 58.0
	var col := Color.WHITE
	var t := 0.0
	var cycle := 2.4

	func _init(size_px: float = 58.0, c: Color = Color.WHITE) -> void:
		s = size_px
		col = c
		custom_minimum_size = Vector2(s, s)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t = fmod(t + delta / cycle, 1.0)
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(s * 0.5, s * 0.74)
		var lw := maxf(2.0, s * 0.062)
		var fail_at := 0.62
		# the crossed-out state: it arrives when the outer arc has been reached
		# and left again, holds long enough to be seen, and leaves before the loop
		var slash := 0.0
		if t >= fail_at:
			slash = minf(clampf((t - fail_at) / 0.08, 0.0, 1.0), clampf((1.0 - t) / 0.14, 0.0, 1.0))
		for i in range(3):
			var reach := 0.05 + float(i) * 0.16
			var a := 0.15 + 0.85 * clampf((t - reach) / 0.18, 0.0, 1.0)
			if t >= fail_at:
				a = 0.10
			# a crossed-out signal stays readable behind the cross
			a = maxf(a * (1.0 - 0.55 * slash), 0.10 + 0.16 * slash)
			var r := (0.30 + 0.20 * float(i)) * s
			draw_arc(c, r, -PI * 0.79, -PI * 0.21, 26, Color(col.r, col.g, col.b, a), lw, true)
		draw_circle(c, s * 0.055, Color(col.r, col.g, col.b, 0.9))
		if slash > 0.0:
			draw_line(c + Vector2(-0.24, -0.05) * s, c + Vector2(0.24, -0.53) * s,
				Color(col.r, col.g, col.b, slash), lw * 1.7, true)
