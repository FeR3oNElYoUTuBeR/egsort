class_name RunTrack
extends RefCounted

# Elevated winding track. Built as an arc-length polyline in 2D (x,z) with a
# gentle y rise, so everything else in the game can live in "path space":
# s = metres along the road, x = metres across it.

const STEP := 1.5
const WIDTH := 7.6
const KERB_H := 0.62
const KERB_T := 0.42

var pts: PackedVector3Array = PackedVector3Array()
var tans: PackedVector3Array = PackedVector3Array()
var length := 0.0

# ---- turtle spec: ("straight", metres) / ("arc", radius, degrees) / ("loop", radius, rise) ----
const SPEC := [
	["straight", 46.0],
	["arc", 34.0, 55.0],
	["straight", 30.0],
	["arc", 26.0, -95.0],
	["straight", 26.0],
	["loop", 15.0, 2.6],
	["straight", 24.0],
	["arc", 30.0, 80.0],
	["straight", 40.0],
	["arc", 22.0, -70.0],
	["straight", 34.0],
	["arc", 40.0, 45.0],
	["straight", 120.0],
]

func build() -> void:
	var p := Vector3.ZERO
	var dir := Vector3(0, 0, -1)
	pts.append(p)
	for seg in SPEC:
		var kind: String = seg[0]
		if kind == "straight":
			var d: float = seg[1]
			var n := int(ceil(d / STEP))
			for i in range(n):
				p += dir * (d / float(n))
				pts.append(p)
		elif kind == "arc":
			var r: float = seg[1]
			var deg: float = seg[2]
			var arc := absf(deg_to_rad(deg)) * r
			var n := int(ceil(arc / STEP))
			var per := deg_to_rad(deg) / float(n)
			for i in range(n):
				dir = dir.rotated(Vector3.UP, per)
				p += dir * (arc / float(n))
				pts.append(p)
		elif kind == "loop":
			var r: float = seg[1]
			var rise: float = seg[2]
			var arc := TAU * r
			var n := int(ceil(arc / STEP))
			var per := TAU / float(n)
			var y0 := p.y
			for i in range(n + 1):
				dir = dir.rotated(Vector3.UP, per)
				p += dir * (arc / float(n))
				var t := float(i) / float(n)
				p.y = y0 + sin(t * PI) * rise
				pts.append(p)
	# tangents per point
	for i in range(pts.size()):
		var a := pts[max(i - 1, 0)]
		var b := pts[min(i + 1, pts.size() - 1)]
		tans.append((b - a).normalized())
	length = 0.0
	for i in range(1, pts.size()):
		length += pts[i].distance_to(pts[i - 1])

func _idx(s: float) -> int:
	var f := clampf(s / STEP, 0.0, float(pts.size() - 2))
	return int(f)

func pos_at(s: float) -> Vector3:
	var sc := clampf(s, 0.0, length)
	var i := _idx(sc)
	if i >= pts.size() - 1:
		return pts[pts.size() - 1]
	var t := (sc - float(i) * STEP) / STEP
	return pts[i].lerp(pts[i + 1], clampf(t, 0.0, 1.0))

func tan_at(s: float) -> Vector3:
	var i := _idx(s)
	return tans[clampi(i, 0, tans.size() - 1)]

func side_at(s: float) -> Vector3:
	return tan_at(s).cross(Vector3.UP).normalized()

# world point for path coordinates
func at(s: float, lateral: float, up: float = 0.0) -> Vector3:
	return pos_at(s) + side_at(s) * lateral + Vector3(0, up, 0)
