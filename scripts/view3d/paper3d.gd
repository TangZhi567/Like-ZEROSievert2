class_name Paper3D
extends RefCounted
## Thin things that lie on walls: posters (shaders/hd/poster.gdshader), and what was painted on them or ran down them
## (shaders/hd/wallmark.gdshader). Both atlases come from tools/gen_posters.py. Gathered into one mesh per neighbourhood;
## every sheet knows the wall cell it goes down with (own: its index, -1: none).

const POSTERS := 40          # 0.. : posters, from here on leaflets
const LEAFLETS := 16
# cells of the marks' atlas (8 x 8), x y w h
const OFF := [Rect2(0, 0, 2, 2), Rect2(2, 0, 2, 2)]              # skin gone: a wide field, a smaller one
const OFF_FOOT := Rect2(4, 0, 2, 2)                             # from the ground up
const OFF_TOP := Rect2(6, 0, 2, 2)                              # below the eaves
const STREAKS := [Rect2(0, 2, 1, 1), Rect2(1, 2, 1, 1), Rect2(2, 2, 1, 1), Rect2(3, 2, 1, 1)]
const RUSTY := [Rect2(4, 2, 1, 1), Rect2(5, 2, 1, 1)]
const DAMP := [Rect2(6, 2, 1, 1), Rect2(7, 2, 1, 1)]
const CRACKS := [Rect2(0, 3, 1, 1), Rect2(1, 3, 1, 1), Rect2(2, 3, 1, 1), Rect2(3, 3, 1, 1)]
const SOOT := [Rect2(4, 3, 1, 1), Rect2(5, 3, 1, 1)]
const BLOTS := [Rect2(6, 3, 1, 1), Rect2(7, 3, 1, 1)]
const CHAI := Rect2(0, 4, 1, 1)          # "to be pulled down"
const WORDS := [Rect2(2, 4, 1, 1), Rect2(3, 4, 1, 1), Rect2(4, 4, 1, 1), Rect2(5, 4, 1, 1), Rect2(6, 4, 1, 1), Rect2(7, 4, 1, 1), Rect2(1, 4, 1, 1)]
const ADS := [Rect2(0, 5, 4, 1), Rect2(4, 5, 4, 1), Rect2(0, 6, 4, 1), Rect2(4, 6, 4, 1), Rect2(0, 7, 4, 1)]
const BOTTLE := Rect2(4, 7, 1, 1)
const PAINTED := Rect2(5, 7, 1, 1)       # a field of old paint
const POINTER := Rect2(6, 7, 1, 1)
const TOWER := Rect2(7, 7, 1, 1)

static var _m := {}
static var _count := 0

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var c := PackedColorArray()
var cu := PackedByteArray()
var ix := PackedInt32Array()


## Materials of one map: they read which walls are down.
static func poster_mat(cut_tex: Texture2D) -> ShaderMaterial:
	if not _m.has("p"):
		var m := Mats._new("poster")
		m.set_shader_parameter("posters", Mats.tex("posters"))
		m.set_shader_parameter("noise_tex", Mats.tex("noise"))
		_m["p"] = m
	_m["p"].set_shader_parameter("cut_tex", cut_tex)
	return _m["p"]


static func mark_mat(cut_tex: Texture2D) -> ShaderMaterial:
	if not _m.has("m"):
		var m := Mats._new("wallmark")
		m.render_priority = -30
		m.set_shader_parameter("marks", Mats.tex("wallmarks"))
		m.set_shader_parameter("mat_a", Mats.tex("mat_a"))
		m.set_shader_parameter("mat_n", Mats.tex("mat_n"))
		_m["m"] = m
	_m["m"].set_shader_parameter("cut_tex", cut_tex)
	return _m["m"]


func _p(p: Vector3, nn: Vector3, t: Vector2, s: Vector2, col: Color, flap := 0) -> void:
	v.append(p)
	n.append(nn)
	uv.append(t)
	uv2.append(s)
	c.append(col)
	cu.append(flap)
	cu.append(0)
	cu.append(0)
	cu.append(0)


## A poster on the plane z = p.z of the frame xf, p: middle of its lower edge, h: height (two thirds as wide; leaflets are
## square). tear 0..1, age 0..1. loose: how far a lower corner stands off (m). bend > 0: around a pole of that radius,
## p then is the axis and turn the side it looks to.
func poster(xf: Transform3D, id: int, p: Vector3, h: float, own: int, tear := 0.2, age := 0.3, roll := 0.0, loose := 0.0, bend := 0.0, turn := 0.0, tint := Color(0.5, 0.5, 0.5)) -> void:
	_count += 1
	var small := id >= POSTERS
	var w := h if small else h / 1.5
	var r := Rect2((id - POSTERS) / 16.0, 0.9375, 0.0625, 0.0625) if small else Rect2((id % 8) / 8.0, (id / 8) * 0.1875, 0.125, 0.1875)
	r = r.grow(-0.0012)
	var s := Vector2((_count * 37) % 251 + clampf(tear, 0.0, 0.98), -2.0 - own if own >= 0 else 0.0)
	var col := Color(tint.r, tint.g, tint.b, clampf(age, 0.0, 1.0))
	var i0 := v.size()
	var side := 1 if _count % 2 == 0 else -1
	var cr := cos(roll)
	var sr := sin(roll)
	for j in 4:
		for i in 3:
			var l := Vector2(i * 0.5, j / 3.0)
			var q := Vector2((l.x - 0.5) * w, l.y * h)
			q = Vector2(q.x * cr - q.y * sr, q.x * sr + q.y * cr)
			var pt := p + Vector3(q.x, q.y, 0)
			var nn := Vector3(0, 0, 1)
			var flap := 0
			if bend > 0.0:
				var a := turn + q.x / bend
				nn = Vector3(sin(a), 0, cos(a))
				pt = p + nn * bend + Vector3(0, q.y, 0)
			if loose > 0.0 and j == 0 and i == 1 + side:
				pt += nn * loose + Vector3(-side * loose * 0.35, loose * 0.45, 0)
				flap = 255
			elif loose > 0.0 and ((j == 1 and i == 1 + side) or (j == 0 and i == 1)):
				pt += nn * loose * 0.16
				flap = 60
			_p(xf * pt, (xf.basis * nn).normalized(), r.position + Vector2(l.x, 1.0 - l.y) * r.size, s, col, flap)
	for j in 3:
		for i in 2:
			var a := i0 + j * 3 + i
			ix.append_array([a, a + 4, a + 1, a, a + 3, a + 4])


## A mark on the plane z of the frame xf: lower left corner x, y, size w, h. cell: its place in the atlas (see above).
## layer: what comes to light under it (MB.BRICK ...), -1: it is paint. part: only this piece of it along x (0..1).
func mark(xf: Transform3D, cell: Rect2, x: float, y: float, w: float, h: float, z: float, col: Color, own: int, layer := -1, flip := false, part := Vector2(0, 1)) -> void:
	var r := Rect2(cell.position / 8.0, cell.size / 8.0).grow(-0.001)
	var s := Vector2(layer + 1.0, -2.0 - own if own >= 0 else 0.0)
	var nn := (xf.basis * Vector3(0, 0, 1)).normalized()
	var i := v.size()
	for q: Vector2 in [Vector2(part.x, 0), Vector2(part.y, 0), Vector2(part.y, 1), Vector2(part.x, 1)]:
		var t := Vector2(1.0 - q.x if flip else q.x, 1.0 - q.y)
		_p(xf * Vector3(x + q.x * w, y + q.y * h, z), nn, r.position + t * r.size, s, col)
	ix.append_array([i, i + 2, i + 1, i, i + 3, i + 2])


## The same on something that lies flat, turned by yaw around its middle p.
func flat(cell: Rect2, p: Vector3, w: float, h: float, yaw: float, col: Color, layer := -1) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)
	mark(Transform3D(b, p), cell, -w * 0.5, -h * 0.5, w, h, 0.0, col, -1, layer)


func commit() -> ArrayMesh:
	var am := ArrayMesh.new()
	if v.is_empty():
		return am
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_CUSTOM0] = cu
	arr[Mesh.ARRAY_INDEX] = ix
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return am


## Into the scene: no shadows of their own.
static func put(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	return Mats.put(parent, mesh, mat, Vector3.ZERO, 0.0, false)
