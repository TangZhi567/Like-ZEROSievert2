class_name Flora3D
extends RefCounted
## Plants of the HD 3D view: spruces and pines, birches, bare and dead trees, bushes, undergrowth, stones, stumps.
## Trunks and branches are solids (Wood -> shaders/hd/bark.gdshader); needles and leaves are cards cut out of twigs that
## tools/gen_foliage.py draws needle by needle (Cards -> leaf.gdshader). Surface 0 is the wood, 1 the foliage.
## A tree has three meshes from the same dice: FULL, LEAN for weak graphics cards, SHADE: what throws its shadow (one
## surface, few cards, treeshade.gdshader). Everything sways by one field (flora.gdshaderinc), so no vertex has to know
## which branch it belongs to.

const BARK_C := Color(0.47, 0.42, 0.38)      # logs and posts built elsewhere

enum {FULL, LEAN, SHADE}

# layers of pine_bark_a / _n
const PINE_LOW := 0
const PINE_UP := 1
const SPRUCE := 2
const BIRCH := 3
const DEAD := 4
const MOSS := 5
const ROCK := 6
const RINGS := 7
const SNOW := 8
const LITTER := 9

## How many shapes there are of each.
const SHAPES := {"spruce0": 4, "spruce1": 5, "spruce2": 5, "pine0": 4, "pine1": 5, "pine2": 5, "polespruce": 3, "polepine": 4, "birch": 3, "bare": 4, "dead": 4,
	"bush": 4, "snowbush": 3, "fern": 3, "berry": 3, "heath": 2, "sapling": 3, "stone": 5, "stump": 4, "trunk": 3, "twigs": 4, "cones": 3}
## They stand stiffly from some height on and bend only with the wind; the others give way from the ground up.
const TREES := ["spruce0", "spruce1", "spruce2", "pine0", "pine1", "pine2", "polespruce", "polepine", "birch", "bare", "dead"]

static var _c := {}


# ------------------------------------------------------------------ solids
class Wood:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var cu := PackedByteArray()
	var ix := PackedInt32Array()
	var la := 0          # bark of what follows, and a second one that shows where mx says so
	var lb := 0
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()      # for what only some details have
	var _seed := 7

	func bark(a: int, b := -1) -> Wood:
		la = a
		lb = b if b >= 0 else a
		return self

	## Trunk or branch along pts with the radii rr (seg: corners around). sh: light that gets there, mx: share of the second
	## bark, lob: how uneven the outline is, all per point; end: bark of the cut face (-1: open), at which end it is.
	func stem(pts: PackedVector3Array, rr: PackedFloat32Array, seg: int, tint: Color, sh := PackedFloat32Array(), mx := PackedFloat32Array(),
			lob := PackedFloat32Array(), ph := 0.0, end := -1, both := false) -> void:
		var cnt := pts.size()
		_seed = (_seed * 73 + 41) % 251
		var big := 0.0
		for r in rr:
			big = maxf(big, r)
		var off := _seed if big < 0.2 else 0
		var turns := 1.0 if big > 0.085 else maxf(0.12, TAU * big)
		var i0 := v.size()
		var d := (pts[1] - pts[0]).normalized()
		var s := d.cross(Vector3.BACK if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
		var ln := 0.0
		for i in cnt:
			var e := (pts[mini(i + 1, cnt - 1)] - pts[maxi(i - 1, 0)])
			var el := e.length()
			d = e / maxf(el, 0.0001)
			s = (s - d * s.dot(d)).normalized()
			var t := d.cross(s)
			if i > 0:
				ln += pts[i].distance_to(pts[i - 1])
			var slope := (rr[maxi(i - 1, 0)] - rr[mini(i + 1, cnt - 1)]) / maxf(el, 0.0001)
			var col := Color(tint.r, tint.g, tint.b, sh[i] if i < sh.size() else 1.0)
			var m := int(255.0 * (mx[i] if i < mx.size() else 0.0))
			var lo := lob[i] if i < lob.size() else 0.0
			for k in seg + 1:
				var a := TAU * k / seg
				var q := s * cos(a) + t * sin(a)
				var r := rr[i] * (1.0 + (lo * (sin(a * 3.0 + ph) + 0.6 * sin(a * 5.0 + ph * 2.3)) if lo > 0.0 else 0.0))
				v.append(pts[i] + q * r)
				n.append((q + d * slope).normalized())
				c.append(col)
				uv.append(Vector2(turns * k / seg, -ln * 0.5))
				cu.append(la)
				cu.append(lb)
				cu.append(m)
				cu.append(off)
		for i in cnt - 1:
			var p := i0 + i * (seg + 1)
			var q := p + seg + 1
			for k in seg:
				ix.append_array([p + k, q + k + 1, p + k + 1, p + k, q + k, q + k + 1])
		if end >= 0:
			_cap(pts[cnt - 1], (pts[cnt - 1] - pts[cnt - 2]).normalized(), rr[cnt - 1], seg, tint, end)
			if both:
				_cap(pts[0], (pts[0] - pts[1]).normalized(), rr[0], seg, tint, end)

	func _cap(o: Vector3, d: Vector3, r: float, seg: int, tint: Color, lay: int) -> void:
		var s := d.cross(Vector3.BACK if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
		var t := d.cross(s)
		var i := v.size()
		for k in seg + 1:
			var a := TAU * (k - 1) / seg
			var e := Vector2(cos(a), sin(a)) if k > 0 else Vector2.ZERO
			v.append(o + (s * e.x + t * e.y) * r)
			n.append(d)
			c.append(Color(tint.r, tint.g, tint.b, 1.0))
			uv.append(Vector2(0.5 + e.x * 0.45, 0.25 + e.y * 0.225))
			cu.append_array([lay, lay, 0, 0])
		for k in seg:
			ix.append_array([i, i + 1 + (k + 1) % seg, i + 1 + k])

	## Something that lies on a branch or on the ground (snow, moss): a soft bulge along pts, wide and high per point. It
	## has no underside: nobody sees it.
	func pad(pts: PackedVector3Array, wide: PackedFloat32Array, high: PackedFloat32Array, side: Vector3, tint: Color, sh := 1.0) -> void:
		const X := [-1.0, -0.8, -0.35, 0.35, 0.8, 1.0]
		const Y := [-0.35, 0.45, 0.95, 1.0, 0.5, -0.35]
		const NX := [-0.95, -0.7, -0.25, 0.25, 0.7, 0.95]
		_seed = (_seed * 73 + 41) % 251
		var i0 := v.size()
		var cnt := pts.size()
		var ln := 0.0
		for i in cnt:
			if i > 0:
				ln += pts[i].distance_to(pts[i - 1])
			var e := (pts[mini(i + 1, cnt - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var o := (side - e * side.dot(e)).normalized()
			var u := o.cross(e)
			if u.y < 0.0:
				u = -u
			var slope := (high[maxi(i - 1, 0)] - high[mini(i + 1, cnt - 1)]) / maxf(pts[mini(i + 1, cnt - 1)].distance_to(pts[maxi(i - 1, 0)]), 0.01)
			for k in 6:
				v.append(pts[i] + o * X[k] * wide[i] + u * Y[k] * high[i])
				n.append((o * NX[k] + u * sqrt(1.0 - NX[k] * NX[k]) + e * slope * 1.4).normalized())
				c.append(Color(tint.r, tint.g, tint.b, sh * (0.72 if k == 0 or k == 5 else 1.0)))
				uv.append(Vector2(X[k] * wide[i], ln * 0.5))
				cu.append_array([la, lb, 0, _seed])
		var fl := (pts[cnt - 1] - pts[0]).cross(side).y > 0.0
		for i in cnt - 1:
			var p := i0 + i * 6
			for k in 5:
				if fl:
					ix.append_array([p + k, p + k + 1, p + k + 7, p + k, p + k + 7, p + k + 6])
				else:
					ix.append_array([p + k, p + k + 7, p + k + 1, p + k, p + k + 6, p + k + 7])

	## Boulder: a ball cut flat by planes from all sides.
	func rock(o: Vector3, r: Vector3, g: RandomNumberGenerator, tint: Color, rows := 7, seg := 11) -> void:
		var pl: Array[Vector4] = []
		for k in 13:
			var y := 1.0 - 2.0 * (k + 0.5) / 13.0
			var a := k * 2.39996 + g.randf_range(-0.5, 0.5)
			var h := sqrt(maxf(0.0, 1.0 - y * y))
			var e := Vector3(cos(a) * h, y + g.randf_range(-0.2, 0.2), sin(a) * h).normalized()
			pl.append(Vector4(e.x, e.y, e.z, g.randf_range(0.62, 0.95)))
		var grid: Array[PackedVector3Array] = []
		for i in rows + 1:
			var row := PackedVector3Array()
			var t := lerpf(-0.18, 0.5, float(i) / rows) * PI
			for k in seg + 1:
				var a := TAU * (k % seg) / seg
				var e := Vector3(cos(t) * cos(a), sin(t), -cos(t) * sin(a))
				var d := 1.15
				for q in pl:
					var f := e.x * q.x + e.y * q.y + e.z * q.z
					if f > 0.05:
						d = minf(d, q.w / f)
				row.append(o + e * d * r)
			grid.append(row)
		_grid(grid, tint, func(i: int, _k: int) -> float: return 0.45 + 0.55 * smoothstep(0.0, 0.5, float(i) / rows))

	## Skin over rows of points (first and last point of a row are the same), counter-clockwise seen from the last row.
	func _grid(grid: Array[PackedVector3Array], tint: Color, sh: Callable) -> void:
		_seed = (_seed * 73 + 41) % 251
		var rows := grid.size()
		var w := grid[0].size()
		var i0 := v.size()
		for i in rows:
			for k in w:
				var a := grid[mini(i + 1, rows - 1)][k] - grid[maxi(i - 1, 0)][k]
				var b := grid[i][(k + 1) % (w - 1)] - grid[i][(k + w - 2) % (w - 1)]
				if b.length_squared() < 1e-8:
					b = grid[i - 1][(k + 1) % (w - 1)] - grid[i - 1][(k + w - 2) % (w - 1)]
				var p := grid[i][k]
				v.append(p)
				n.append(b.cross(a).normalized() if i < rows - 1 else Vector3.UP)
				c.append(Color(tint.r, tint.g, tint.b, sh.call(i, k)))
				uv.append(Vector2(p.x + p.y * 0.6, (p.z - p.y * 0.5) * 0.5))
				cu.append_array([la, lb, 0, _seed])
		for i in rows - 1:
			var p := i0 + i * w
			for k in w - 1:
				ix.append_array([p + k, p + w + k + 1, p + k + 1, p + k, p + w + k, p + w + k + 1])


# ------------------------------------------------------------------ foliage
class Cards:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var cu := PackedByteArray()      # a number for each twig: in front of the player they vanish one by one
	var ix := PackedInt32Array()
	var det := 0
	var _n := 0
	var _shell := 0

	func _num(cnt: int) -> void:
		if _shell == 0:
			_n += 1
		var k := int(255.0 * fposmod(_n * 0.618034, 1.0))
		for i in cnt:
			cu.append_array([k, _shell, 0, 0])

	## A twig of the atlas along the line pts, its foot at the first point. side: across it; wide: how many metres broad; fold:
	## how far its edges hang below the middle; t0, t1: tint at the foot and at the end (alpha: how open to the sky);
	## mid: what its normals point away from, up: how much they turn to the sky.
	func twig(cell: String, pts: PackedVector3Array, side: Vector3, wide: float, fold: float, t0: Color, t1: Color, mid: Vector3, up := 0.6, flip := false) -> void:
		var r: Array = FloraCells.C[cell]
		var cnt := pts.size()
		var cols := 3 if fold != 0.0 else 2
		var i0 := v.size()
		_num(cnt * cols)
		for i in cnt:
			var t := float(i) / (cnt - 1)
			var e := (pts[mini(i + 1, cnt - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var o := (side - e * side.dot(e)).normalized()
			var u := o.cross(e)
			if u.y < 0.0:
				u = -u
			var f := fold * (0.4 + 0.6 * sin(PI * clampf(t * 0.8 + 0.15, 0.0, 1.0)))
			var col := t0.lerp(t1, t)
			var y: float = r[1] + r[3] * (1.0 - t)
			for k in cols:
				var x := float(k) / (cols - 1) * 2.0 - 1.0
				var p := pts[i] + o * x * wide * 0.5 - u * absf(x) * f
				v.append(p)
				n.append(((p - mid).normalized() + u * 0.35 + o * x * 0.2 + Vector3(0, up, 0)).normalized())
				c.append(col)
				uv.append(Vector2(r[0] + r[2] * (0.5 - x * 0.5 if flip else 0.5 + x * 0.5), y))
		for i in cnt - 1:
			var p := i0 + i * cols
			for k in cols - 1:
				ix.append_array([p + k, p + k + 1, p + cols + k + 1, p + k, p + cols + k + 1, p + cols + k])

	## The snow on the twig just made: the same card again in layers above each other, each of which shows less of the clumps
	## that are painted in the atlas. lit: how much light gets there.
	func snow(cell: String, pts: PackedVector3Array, side: Vector3, wide: float, fold: float, lit: float, mid: Vector3, flip := false, layers := 3) -> void:
		if det == SHADE:
			return
		for i in layers if det == FULL else 1:
			_shell = [46, 102, 158][i] if det == FULL else 77
			var q := pts.duplicate()
			for j in q.size():
				q[j] += Vector3(0, [0.016, 0.038, 0.056][i], 0)
			var c: float = lit * [0.86, 0.96, 1.04][i]
			twig(cell, q, side, wide, fold, Color(0.42 * c, 0.42 * c, 0.42 * c, 0.8), Color(0.5 * c, 0.5 * c, 0.5 * c, 1.0), mid, 1.1, flip)
		_shell = 0

	## What hangs down from a branch: upper edge along pts, high metres deep. from, to: part of the picture's width.
	func hang(cell: String, pts: PackedVector3Array, high: float, t0: Color, t1: Color, mid: Vector3, from := 0.0, to := 1.0) -> void:
		var r: Array = FloraCells.C[cell]
		var cnt := pts.size()
		var i0 := v.size()
		_num(cnt * 2)
		for i in cnt:
			var x: float = r[0] + r[2] * lerpf(from, to, float(i) / (cnt - 1))
			for k in 2:
				var p := pts[i] - Vector3(0, high * k, 0)
				v.append(p)
				n.append(((p - mid).normalized() + Vector3(0, 0.15, 0)).normalized())
				c.append(t0.lerp(t1, float(i) / (cnt - 1)) if k == 0 else t1)
				uv.append(Vector2(x, r[1] + r[3] * k))
		for i in cnt - 1:
			var p := i0 + i * 2
			ix.append_array([p, p + 2, p + 3, p, p + 3, p + 1])

	## A flat card around o that looks along nrm.
	func disc(cell: String, o: Vector3, nrm: Vector3, size: float, turn: float, tint: Color, mid: Vector3) -> void:
		var r: Array = FloraCells.C[cell]
		var s := nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.RIGHT).normalized()
		var t := nrm.cross(s)
		var i := v.size()
		_num(4)
		for k in 4:
			var a := turn + PI * 0.5 * k
			var p := o + (s * cos(a) + t * sin(a)) * size * 0.7071
			v.append(p)
			n.append(((p - mid).normalized() + nrm + Vector3(0, 0.4, 0)).normalized())
			c.append(tint)
			uv.append(Vector2(r[0] + r[2] * [0.0, 1.0, 1.0, 0.0][k], r[1] + r[3] * [0.0, 0.0, 1.0, 1.0][k]))
		ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


# ------------------------------------------------------------------ meshes
static func mesh(nm: String, v := 0, det := FULL) -> ArrayMesh:
	var key := "%s/%d/%d" % [nm, v, det]
	if not _c.has(key):
		var am := ModelLib.find("flora", key)
		_c[key] = am if am else _commit(_make(nm, v, det), det)
	return _c[key]


## Builds many of them, 0.1 to 0.2 s for a map. list: [name, shape, detail]
## Not on worker threads: scripts that make objects there at the same time crashed once (call of a null pointer, 2026-12-17).
static func warm(list: Array) -> void:
	var todo := list.filter(func(q: Array) -> bool: return not _c.has("%s/%d/%d" % q))
	if todo.is_empty():
		return
	for q in todo:
		mesh(q[0], q[1], q[2])


## A number 0..1 that belongs to a spot on the map (m).
static func dice(p: Vector3, k := 0.0) -> float:
	return fposmod(sin(p.x * 12.9898 + p.z * 78.233 + k * 37.719) * 43758.5453, 1.0)


static func shapes(nm: String) -> int:
	return SHAPES[nm] if SHAPES.has(nm) else SHAPES[nm.trim_prefix("snow")]


## The mesh that throws its shadow; "" when that is not worth drawing.
static func shade(nm: String) -> String:
	if nm in ["berry", "heath", "twigs", "cones"]:
		return ""
	return nm if nm == "snowbush" else nm.trim_prefix("snow")


static func _make(nm: String, v: int, det: int) -> Array:
	var g := RandomNumberGenerator.new()      # all details of a shape, with and without snow, throw the same dice
	g.seed = hash("%s %d" % [nm.trim_prefix("snow"), v])
	var w := Wood.new()
	w.dice.seed = g.seed + 1
	var l := Cards.new()
	l.det = det
	var cold := nm.begins_with("snow")
	match nm.trim_prefix("snow"):
		"spruce0", "spruce1", "spruce2":
			_spruce(w, l, g, int(nm.right(1)), v, cold)
		"pine0", "pine1", "pine2":
			_pine(w, l, g, int(nm.right(1)), v, cold)
		"polespruce":
			_spruce(w, l, g, 1, v, cold, true)
		"polepine":
			_pine(w, l, g, 1, v, cold, true)
		"birch":
			_birch(w, l, g)
		"bare":
			_bare(w, l, g, cold)
		"dead":
			_dead(w, l, g, v)
		"bush":
			if cold:
				_snowbush(w, l, g, v)
			else:
				_bush(w, l, g, v)
		"fern":
			_fern(l, g, v)
		"berry":
			_tuft(l, g, "berry", 20, 0.40, 0.36)
		"heath":
			_tuft(l, g, "heath", 17, 0.36, 0.36)
		"sapling":
			_sapling(w, l, g, v)
		"stone":
			_stone(w, g, v)
		"stump":
			_stump(w, g, v)
		"trunk":
			_fallen(w, l, g, v)
		"twigs":
			_twigs(w, l, g, v)
		"cones":
			_cones(w, g, v)
	return [w, l]


static func _commit(q: Array, det: int) -> ArrayMesh:
	var am := ArrayMesh.new()
	var w: Wood = q[0]
	var l: Cards = q[1]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	if det == SHADE:           # one surface: the wood wears a full patch of the atlas
		var r: Array = FloraCells.C.solid
		var full := PackedVector2Array()
		full.resize(w.v.size())
		full.fill(Vector2(r[0] + r[2] * 0.5, r[1] + r[3] * 0.5))
		var ix := w.ix.duplicate()
		for i in l.ix:
			ix.append(i + w.v.size())
		arr[Mesh.ARRAY_VERTEX] = w.v + l.v
		arr[Mesh.ARRAY_TEX_UV] = full + l.uv
		arr[Mesh.ARRAY_INDEX] = ix
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am
	if not w.v.is_empty():
		arr[Mesh.ARRAY_VERTEX] = w.v
		arr[Mesh.ARRAY_NORMAL] = w.n
		arr[Mesh.ARRAY_COLOR] = w.c
		arr[Mesh.ARRAY_TEX_UV] = w.uv
		arr[Mesh.ARRAY_CUSTOM0] = w.cu
		arr[Mesh.ARRAY_INDEX] = w.ix
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		am.surface_set_name(0, "wood")
	if not l.v.is_empty():
		arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = l.v
		arr[Mesh.ARRAY_NORMAL] = l.n
		arr[Mesh.ARRAY_COLOR] = l.c
		arr[Mesh.ARRAY_TEX_UV] = l.uv
		arr[Mesh.ARRAY_CUSTOM0] = l.cu
		arr[Mesh.ARRAY_INDEX] = l.ix
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		am.surface_set_name(am.get_surface_count() - 1, "leaf")
	return am


## Surface materials for a plant mesh of this map.
static func dress(am: ArrayMesh, wood: Material, leaf: Material) -> void:
	for i in am.get_surface_count():
		am.surface_set_material(i, wood if am.surface_get_name(i) == "wood" else leaf)


# ------------------------------------------------------------------ materials
static func _mat(shader: String, o: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hd/%s.gdshader" % shader)
	for key: String in o:
		m.set_shader_parameter(key, o[key])
	return m


## Trunks, stones, stumps. soft: they belong to something that bends from the ground up.
static func bark_mat(moss := 0.0, snow := 0.0, hole := 1.0, soft := 0.0, climb := 1.0) -> ShaderMaterial:
	return _mat("bark", {"bark_a": Mats.tex("pine_bark_a"), "bark_n": Mats.tex("pine_bark_n"), "noise_tex": Mats.tex("noise"),
		"moss": moss, "snow": snow, "hole_on": hole, "soft": soft, "climb": climb})


static func leaf_mat(snow := 0.0, hole := 1.0, soft := 0.0, sick := PackedVector4Array(), sick_n := 0) -> ShaderMaterial:
	var m := _mat("leaf", {"leaf_a": Mats.tex("pine_a"), "leaf_n": Mats.tex("pine_n"), "noise_tex": Mats.tex("noise"),
		"snow": snow, "hole_on": hole, "soft": soft})
	m.render_priority = -40      # soft-edged cut-outs are drawn with the see-through things: before all of those
	if sick_n > 0:
		m.set_shader_parameter("sick", sick)
		m.set_shader_parameter("sick_n", sick_n)
	return m


static func shade_mat(soft := 0.0) -> ShaderMaterial:
	return _mat("treeshade", {"leaf_a": Mats.tex("pine_a"), "soft": soft})


# ------------------------------------------------------------------ helpers
## Middle line of a trunk: it leans and winds a little. Points at equal steps of height.
static func _axis(g: RandomNumberGenerator, h: float, lean: float, wob: float, n := 8) -> PackedVector3Array:
	var a := g.randf() * TAU
	var p := Vector4(g.randf() * TAU, g.randf() * TAU, g.randf_range(1.3, 2.4), g.randf_range(1.3, 2.4))
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		out.append(Vector3(cos(a) * lean * t * t + (sin(t * PI * p.z + p.x) - sin(p.x)) * wob, h * t, sin(a) * lean * t * t + (sin(t * PI * p.w + p.y) - sin(p.y)) * wob))
	return out


static func _at(pts: PackedVector3Array, t: float) -> Vector3:
	var f := clampf(t, 0.0, 1.0) * (pts.size() - 1)
	var i := mini(int(f), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], f - i)


static func _scale(c: Color, k: float, a: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, a)


## Trunk with roots that run into the ground. crown: from where on (part of the height) it stands in the shade of the
## crown; up0, up1: where the second bark takes over; top: how much of the axis it covers; r1: radius up there.
static func _trunk(w: Wood, g: RandomNumberGenerator, ax: PackedVector3Array, r0: float, r1: float, tint: Color, det: int, crown := 1.0, up0 := 2.0, up1 := 3.0, top := 1.0, end := -1) -> void:
	var h := ax[ax.size() - 1].y
	var ts := [-0.1 / h, 0.1 / h, 0.32 / h, 0.75 / h, 0.17, 0.3, 0.45, 0.6, 0.75, 0.88, 1.0]
	if det != FULL:
		ts = [-0.1 / h, 0.2 / h, 0.75 / h, 0.4, 1.0]
	var pts := PackedVector3Array()
	var rr := PackedFloat32Array()
	var sh := PackedFloat32Array()
	var mx := PackedFloat32Array()
	var lob := PackedFloat32Array()
	for i in ts.size():
		var t: float = ts[i] * (top if i > 3 or det != FULL and i > 2 else 1.0)
		var y := t * h
		pts.append(_at(ax, t) if t >= 0.0 else Vector3(0, y, 0))
		rr.append(lerpf(r0, r1, pow(clampf(t / top, 0.0, 1.0), 0.85)) * (1.0 + 0.95 * exp(-maxf(y + 0.06, 0.0) * 5.5)))
		sh.append(lerpf(1.0, 0.35, smoothstep(crown - 0.06, crown + 0.12, t)) if t < 0.97 else 0.8)
		mx.append(smoothstep(up0, up1, t))
		lob.append(0.035 + 0.19 * exp(-maxf(y, 0.0) * 4.0))
	w.stem(pts, rr, [10, 6, 5][det] if r0 > 0.09 else [8, 5, 4][det], tint, sh, mx, lob, g.randf() * TAU, end)


## Curved line of a branch: from p, heading, how steeply it starts; it sinks by drop and lifts its end by lift (parts of ln).
static func _bough(p: Vector3, a: float, e: float, ln: float, drop: float, lift: float, bend: float, n: int, from := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var s := lerpf(from, 1.0, float(i) / n)
		var b := a + bend * s
		out.append(p + Vector3(cos(b) * cos(e), sin(e), sin(b) * cos(e)) * ln * s + Vector3(0, (lift * s * s * s - drop * s * s) * ln, 0))
	return out


static func _part(pts: PackedVector3Array, t0: float, t1: float, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		out.append(_at(pts, lerpf(t0, t1, float(i) / n)))
	return out


## Torn wood where a trunk of radius r broke off at p: highest on one side.
static func _jag(w: Wood, p: Vector3, r: float, high: float) -> void:
	var g := w.dice
	var a0 := g.randf() * TAU
	for k in 22:
		var a: float = k * 2.39996
		var f := sqrt((k + 0.5) / 22.0) * 0.9
		var o := p + Vector3(cos(a), 0, sin(a)) * r * f
		var up := high * (0.16 + 0.84 * pow(0.5 + 0.5 * cos(a - a0), 2.0) * f) * g.randf_range(0.3, 1.0)
		var t := g.randf_range(0.16, 0.3) * r
		var k2 := g.randf_range(0.75, 1.1)
		w.stem(PackedVector3Array([o - Vector3(0, 0.06, 0), o + Vector3(g.randf_range(-0.12, 0.12) * r, up * 0.45, g.randf_range(-0.12, 0.12) * r), o + Vector3(g.randf_range(-0.2, 0.2) * r, up, g.randf_range(-0.2, 0.2) * r)]),
			PackedFloat32Array([t * 1.2, t * 0.6, 0.002]), 3, Color(0.58, 0.53, 0.47) * k2)


## Broken-off dead branch.
static func _stub(w: Wood, g: RandomNumberGenerator, p: Vector3, a: float, ln: float, r: float, det: int) -> void:
	var e := g.randf_range(-0.35, 0.25)
	var k := g.randf_range(-0.5, 0.5)
	if det == SHADE:
		return
	w.bark(DEAD).stem(_bough(p, a, e, ln, 0.12, 0.1, k, 2), PackedFloat32Array([r, r * 0.75, r * 0.4]), 4, Color(0.4, 0.38, 0.36), PackedFloat32Array([0.7, 1.0, 1.0]))


# ------------------------------------------------------------------ spruce
## Layers of hanging branches, ragged and uneven. Shapes: 0 full, 1 leaning, 2 with dead branches, 3 slim, 4 dying, top broken off.
## pole: one that got no light between the others: thin, dead branches, a few green ones at the top.
static func _spruce(w: Wood, l: Cards, g: RandomNumberGenerator, size: int, v: int, cold: bool, pole := false) -> void:
	var det := l.det
	var h: float = [4.4, 7.1, 9.7][size] * g.randf_range(0.94, 1.06)
	var foot: float = [0.45, 1.15, 2.0][size] * g.randf_range(0.85, 1.2)
	var rad: float = [1.1, 1.55, 1.95][size] * [1.0, 1.0, 1.06, 0.78, 0.92][v] * g.randf_range(0.95, 1.05)
	var r0: float = [0.07, 0.115, 0.16][size]
	var brown: float = [0.02, 0.06, 0.2, 0.03, 0.55][v]
	var gone: float = [0.02, 0.08, 0.16, 0.04, 0.3][v]
	if pole:
		h = [5.8, 7.2, 8.3][v]
		foot = h * [0.5, 0.58, 0.62][v]
		rad = 0.95
		r0 = 0.07
		brown = 0.2
		gone = 0.22
	var ax := _axis(g, h, [0.1, 0.6, 0.2, 0.08, 0.3][v], [0.04, 0.09, 0.08, 0.04, 0.1][v])
	var top := 0.78 if v == 4 else 1.0
	w.bark(SPRUCE)
	_trunk(w, g, ax, r0, r0 * 0.12 if v < 4 else r0 * 0.4, Color(0.5, 0.49, 0.48), det, foot / h, 2.0, 3.0, top, DEAD if v == 4 else -1)
	if det == FULL and v == 4:
		w.bark(DEAD)
		_jag(w, _at(ax, top), r0 * 0.4, 0.45)
	var tone := Color(0.475, 0.5, 0.475).lerp(Color(0.53, 0.52, 0.43), g.randf())
	var lob := Vector4(g.randf() * TAU, g.randf_range(0.08, 0.2), g.randf() * TAU, g.randf_range(0.05, 0.12))
	# dead branches below the green ones
	for k: int in [4, 8, 12][size] + 6 * int(pole):
		var y := g.randf_range(foot * (0.35 if not pole else 0.2), foot + 0.12 * h)
		var a := g.randf() * TAU
		var ln := rad * g.randf_range(0.35, 0.75 if not pole else 1.0)
		var m := g.randf()
		var cell: String = ["spruce_e", "spruce_f", "spruce_e", "spruce_d"][g.randi() % 4]
		var p := _at(ax, y / h)
		if det == FULL or (k % 2 == 0):
			var pts := _bough(p, a, -0.1 - 0.25 * m, ln, 0.22, 0.05, 0.3 * (m - 0.5), 2)
			l.twig(cell, pts, Vector3(-sin(a), 0.5 * (m - 0.5), cos(a)), ln * 0.62, 0.0, Color(0.36, 0.34, 0.33, 0.4), Color(0.5, 0.48, 0.46, 0.8), p - Vector3(0, 1.2, 0), 0.4)
			if det == FULL:
				w.bark(DEAD).stem(pts, PackedFloat32Array([0.016, 0.011, 0.004]), 4, Color(0.36, 0.33, 0.3), PackedFloat32Array([0.5, 0.8, 1.0]))
	# the crown, from the top down: what lies in front is drawn first
	var rings: Array = []
	var y := foot
	while y < h * top - [0.45, 0.55, 0.65][size]:
		var t := (y - foot) / (h - foot)
		rings.append(y)
		y += lerpf([0.40, 0.46, 0.50][size], 0.25, t) * g.randf_range(0.82, 1.18)
	rings.reverse()
	var a0 := g.randf() * TAU
	for yr: float in rings:
		var t := (yr - foot) / (h - foot)
		var cnt := 4 + int(g.randf() * 2.0 + (0.7 if t < 0.6 else 0.0))
		a0 += 0.8 + g.randf() * 0.7
		for k in cnt:
			var a := a0 + TAU * k / cnt + g.randf_range(-0.3, 0.3)
			var q := Vector4(g.randf(), g.randf(), g.randf(), g.randf())
			var u := Vector4(g.randf(), g.randf(), g.randf(), g.randf())
			if u.w < gone and t < 0.85:
				continue
			var prof := lerpf(0.78, 1.0, smoothstep(0.0, 0.14, t)) * pow(1.0 - t, 0.82) + 0.09
			var ln := rad * prof * (0.8 + 0.36 * q.x) * (1.0 + lob.y * sin(a + lob.x) + lob.w * sin(a * 2.0 + lob.z))
			var p := _at(ax, (yr + (q.y - 0.5) * 0.16) / h)
			var e := lerpf(-0.06, 0.72, pow(t, 1.5)) + (q.z - 0.5) * 0.22
			var drop := lerpf(0.36, 0.10, t)
			var bend := (q.w - 0.5) * 0.5
			var pts := _bough(p, a, e, ln, drop, drop * 0.55, bend, 3 if det == FULL else 2)
			var side := Vector3(-sin(a + bend * 0.5), (u.x - 0.5) * 0.35, cos(a + bend * 0.5))
			var dry := u.y < brown * (1.35 - t)
			var lit := lerpf(0.82, 1.14, t) * (0.9 + 0.2 * u.z)
			var t0 := _scale(tone, 0.46 * lit, 0.3)
			var t1 := _scale(tone, 1.3 * lit, lerpf(0.75, 1.0, t))
			if dry:
				t0 = _scale(Color(0.46, 0.44, 0.42), 0.7, 0.4)
				t1 = _scale(Color(0.5, 0.47, 0.44), lit, 0.9)
			var mid := Vector3(p.x, yr - 0.7 - ln * 0.45, p.z)
			var short := ln < 1.25
			var cell: String = "spruce_d" if dry else (["spruce_s", "spruce_t"][int(q.x * 2.0)] if short else ["spruce_a", "spruce_b", "spruce_a", "spruce_c"][int(q.w * 4.0) % 4])
			var r: Array = FloraCells.C[cell]
			var wide: float = r[4] / r[5] * ln * (1.12 + 0.25 * q.y)
			if det == SHADE:
				l.twig(cell, pts, side, wide, 0.0, t0, t1, mid, 0.6, q.z < 0.5)
				continue
			if det == LEAN:
				l.twig(cell, pts, side, wide * 1.18, ln * 0.13, t0, t1, mid, 0.6, q.z < 0.5)
				continue
			l.twig(cell, pts, side, wide, ln * 0.14, t0, t1, mid, 0.6, q.z < 0.5)
			if ln > 0.7:
				var rr := 0.008 + 0.0085 * ln
				w.bark(SPRUCE).stem(_part(pts, 0.0, 0.72, 2), PackedFloat32Array([rr, rr * 0.7, rr * 0.3]), 4, Color(0.56, 0.5, 0.45), PackedFloat32Array([0.4, 0.75, 1.0]))
			if cold and u.x > 0.2:
				l.snow(cell, pts, side, wide, ln * 0.14, lerpf(0.9, 1.04, t), mid, q.z < 0.5)
			if ln < 0.85 or dry:
				continue
			# two smaller ones beside it, a little lower, and what hangs from it
			for s: float in [-1.0, 1.0]:
				var f := 0.24 + 0.2 * (u.x if s > 0.0 else u.z)
				var b := a + s * (0.55 + 0.35 * (u.z if s > 0.0 else q.x))
				var l2 := ln * (0.46 + 0.14 * u.y)
				var p2 := _at(pts, f) - Vector3(0, 0.05, 0)
				var pt := _bough(p2, b, e * 0.5 - 0.1, l2, drop * 1.15, 0.06, 0.0, 2)
				var sd := Vector3(-sin(b), -s * 0.3, cos(b))
				l.twig("spruce_s" if u.x < 0.5 else "spruce_t", pt, sd, l2 * 0.74, 0.0, _scale(tone, 0.42 * lit, 0.25), _scale(tone, 0.86 * lit, 0.75), mid, 0.5, s > 0.0)
				if cold and u.z > 0.5:
					l.snow("spruce_s" if u.x < 0.5 else "spruce_t", pt, sd, l2 * 0.74, 0.0, 0.84, mid, s > 0.0, 2)
			if ln > 1.05 and t < 0.8:
				var sp := u.y * 0.45
				l.hang("curtain_a" if u.z < 0.5 else "curtain_b", _part(pts, 0.22, 0.97, 2), 0.34 + 0.22 * q.z, _scale(tone, 0.36 * lit, 0.2), _scale(tone, 0.72 * lit, 0.6), mid, sp, sp + 0.5)
		# small ones that grow up along the trunk and break its line
		for k in 2:
			var a := g.randf() * TAU
			var q := Vector3(g.randf(), g.randf(), g.randf())
			if det == FULL and t > 0.3 and q.x > gone:
				var l3 := lerpf(0.62, 0.42, t) * (0.8 + 0.4 * q.y)
				var pt := _bough(_at(ax, (yr + 0.2 * k) / h), a, 0.75 + 0.35 * q.z, l3, 0.5, 0.0, 0.0, 2)
				l.twig("spruce_s" if k == 0 else "spruce_t", pt, Vector3(-sin(a), 0, cos(a)), l3 * 0.8, 0.0, _scale(tone, 0.6, 0.5), _scale(tone, 1.15, 0.9), Vector3(ax[0].x, yr - 0.6, ax[0].z), 0.6, q.y < 0.5)
	if v < 4:
		var o := _at(ax, 1.0) - Vector3(0, [0.62, 0.74, 0.82][size], 0)
		var turn := g.randf() * PI
		for k in 2:
			var a := turn + PI * 0.5 * k
			var hh: float = [0.8, 0.95, 1.1][size] * (1.0 - 0.14 * k)
			l.twig("leader", PackedVector3Array([o, o + Vector3(0, hh, 0)]), Vector3(cos(a), 0, sin(a)), hh * 0.52, 0.0, _scale(tone, 0.7, 0.7), _scale(tone, 1.3, 1.0), o - Vector3(0, 0.5, 0), 0.5)


# ------------------------------------------------------------------ pine
## Scots pine: long bare trunk, grey below and orange above, stubs of dead branches, the crown in loose layers of
## brushes. Shapes: 0 straight, 1 crooked, 2 forked, 3 all to one side, 4 thin, dead at the top. pole: one that got no light
## between the others, a thin mast with a handful of brushes on it.
static func _pine(w: Wood, l: Cards, g: RandomNumberGenerator, size: int, v: int, cold: bool, pole := false) -> void:
	var det := l.det
	var h: float = [4.2, 7.0, 9.6][size] * g.randf_range(0.94, 1.06)
	var from: float = [0.34, 0.45, 0.52][size] + g.randf_range(-0.04, 0.05)
	var rad: float = [0.95, 1.5, 1.9][size] * [1.0, 1.0, 0.92, 1.05, 0.8][v]
	var r0: float = [0.065, 0.11, 0.155][size]
	if pole:
		h = [6.4, 7.6, 8.6, 7.0][v]
		from = [0.68, 0.74, 0.78, 0.66][v]
		rad = 0.95
		r0 = 0.078
	var ax := _axis(g, h, [0.15, 0.5, 0.25, 0.75, 0.3][v], [0.05, 0.2, 0.08, 0.1, 0.12][v])
	var tint := Color(0.5, 0.49, 0.48)
	w.bark(PINE_LOW, PINE_UP)
	_trunk(w, g, ax, r0, r0 * 0.1, tint, det, from + 0.1, 0.16, 0.46)
	var tone := Color(0.45, 0.5, 0.49).lerp(Color(0.54, 0.53, 0.43), g.randf())
	var wind := g.randf() * TAU
	var mid := _at(ax, lerpf(from, 1.0, 0.35))
	# stubs along the bare trunk
	for k: int in [3, 6, 9][size] + 7 * int(pole):
		var t := g.randf_range(0.16, from + 0.1)
		_stub(w, g, _at(ax, t), g.randf() * TAU, g.randf_range(0.1, 0.55) * (0.7 + 0.2 * size), g.randf_range(0.009, 0.018), det)
	var n: int = [6, 9, 13][size] - (2 if v == 4 else 0) if not pole else 4
	var limbs: Array = []
	for i in n:
		var t := (i + g.randf() * 0.8) / n
		limbs.append([lerpf(from, 0.95, pow(t, 0.9)), t, i * 2.39996 + g.randf_range(-0.5, 0.5)])
	if v == 2 and not pole:           # a second leader
		var fa := g.randf() * TAU
		var fp := _at(ax, 0.6)
		var fk := _bough(fp, fa, 1.02, h * 0.36, 0.0, 0.12, 0.2, 3)
		w.bark(PINE_UP).stem(fk, PackedFloat32Array([r0 * 0.5, r0 * 0.4, r0 * 0.28, r0 * 0.14]), [7, 5, 4][det], tint, PackedFloat32Array([0.6, 0.6, 0.6, 0.7]))
		for i in 4:
			limbs.append([0.6, 0.35 + 0.2 * i, fa + (i - 1.5) * 1.1, _at(fk, 0.45 + 0.18 * i)])
	limbs.reverse()
	for q: Array in limbs:
		var t: float = q[1]
		var a: float = q[2]
		var p: Vector3 = q[3] if q.size() > 3 else _at(ax, q[0])
		var r := Vector4(g.randf(), g.randf(), g.randf(), g.randf())
		var one := 1.0 + (0.55 * cos(a - wind) if v == 3 and not pole else 0.0)
		var ln := rad * lerpf(1.0, 0.5, t) * (0.72 + 0.5 * r.x) * one
		var e := lerpf(0.04, 0.9, t) + (r.y - 0.5) * 0.35
		var bare := v == 4 and (t > 0.72 or r.w < 0.3)
		var pts := _bough(p, a, e, ln, 0.10, 0.26, (r.z - 0.5) * 1.1, 4 if det == FULL else 2)
		if det == FULL:        # crooked, not drawn with a ruler
			for j in range(1, 4):
				pts[j] += Vector3(g.randf_range(-1, 1), g.randf_range(-0.6, 0.6), g.randf_range(-1, 1)) * 0.055 * ln
		else:
			for j in 9:
				g.randf()
		var rr := 0.012 + 0.016 * ln
		if det == FULL:
			w.bark(DEAD if bare else PINE_UP).stem(pts, PackedFloat32Array([rr, rr * 0.82, rr * 0.62, rr * 0.42, rr * 0.2]), 5, tint, PackedFloat32Array([0.55, 0.6, 0.65, 0.7, 0.7]))
		elif det == LEAN:
			w.bark(PINE_UP).stem(pts, PackedFloat32Array([rr, rr * 0.6, rr * 0.2]), 4, tint, PackedFloat32Array([0.55, 0.6, 0.7]))
		var lit := lerpf(0.84, 1.1, t) * (0.92 + 0.16 * r.w)
		_clump(w, l, g, pts[pts.size() - 1], a + (r.z - 0.5) * 1.1, e * 0.6 + 0.25, lerpf(1.02, 0.82, t), mid, _scale(tone, lit, 1.0), bare, cold)
		# branches off the branch
		for s in 1 + int(r.x * 1.8) if not pole else 1:
			var f := 0.42 + 0.2 * s + 0.1 * g.randf()
			var b := a + (1.0 if s % 2 == 0 else -1.0) * g.randf_range(0.55, 1.05)
			var l2 := ln * g.randf_range(0.34, 0.5)
			var p2 := _at(pts, minf(f, 0.95))
			var pt := _bough(p2, b, e * 0.6 + g.randf_range(0.05, 0.4), l2, 0.05, 0.2, g.randf_range(-0.4, 0.4), 2)
			if det == FULL:
				w.bark(DEAD if bare else PINE_UP).stem(pt, PackedFloat32Array([rr * 0.5, rr * 0.36, rr * 0.16]), 4, tint, PackedFloat32Array([0.55, 0.65, 0.7]))
			_clump(w, l, g, pt[2], b, e * 0.5 + 0.3, lerpf(0.92, 0.78, t), mid, _scale(tone, lit * g.randf_range(0.86, 1.1), 1.0), bare, cold)
	if v != 4:
		for k in 2 if not pole else 1:
			_clump(w, l, g, _at(ax, 1.0 - 0.05 * k), k * 2.2 + wind, 0.9, 0.85, mid, _scale(tone, 1.12, 1.0), false, cold)


## End of a pine branch: a few bare twigs with a star of needles at each end, fanned around the way it points, and some stars
## that look up at the camera. There has to be air between them: the limbs show through a pine.
static func _clump(w: Wood, l: Cards, g: RandomNumberGenerator, p: Vector3, a: float, e: float, size: float, crown: Vector3, tone: Color, bare: bool, cold: bool) -> void:
	var det := l.det
	var mid := (p - Vector3(0, 0.45 * size, 0)).lerp(crown, 0.22)
	var full := 5
	var turn := g.randf_range(-0.25, 0.25)
	for k in full:
		var q := Vector4(g.randf(), g.randf(), g.randf(), g.randf())
		if k % 2 == 1 or (bare and k > 2) or (k == 4 and size < 0.95 and not bare):
			continue
		var b := a + turn + (k - 2.0) * 0.62 + (q.x - 0.5) * 0.4
		var el := clampf(e + (q.y - 0.5) * 0.75 + (0.25 if k == 2 else 0.0), -0.1, 1.25)
		var ln := size * (0.82 + 0.32 * q.z) * (1.0 - 0.08 * absf(k - 2.0)) * 1.15
		var o := p - Vector3(cos(b) * cos(el), sin(el), sin(b) * cos(el)) * ln * 0.3
		var pts := _bough(o, b, el, ln, 0.16, 0.14, (q.w - 0.5) * 0.4, 2 if det != SHADE else 1)
		var tw := (q.x - 0.5) * 1.0
		var side := (Vector3(-sin(b), 0, cos(b)) * cos(tw) + Vector3(-cos(b) * sin(el), cos(el), -sin(b) * sin(el)) * sin(tw)).normalized()
		var cell: String = "pine_d" if bare or q.w > 0.965 else ["pine_a", "pine_b", "pine_c"][int(q.w * 3.0) % 3]
		var r: Array = FloraCells.C[cell]
		var k2 := 0.86 + 0.22 * q.y
		l.twig(cell, pts, side, r[4] / r[5] * ln * 1.06, ln * 0.10 if det == FULL else 0.0, _scale(tone, 0.5 * k2, 0.35), _scale(tone, 1.1 * k2, 1.0), mid, 0.55, q.z < 0.5)
		if cold and not bare and el < 1.0 and q.y > 0.15:
			l.snow(cell, pts, side, r[4] / r[5] * ln * 1.06, ln * 0.10 if det == FULL else 0.0, 1.0, mid, q.z < 0.5)
	var up := Vector3(cos(a) * 0.45, 1.0, sin(a) * 0.45).normalized()
	for k in 2:
		var f := g.randf() * TAU
		var o := p + Vector3(cos(f) * 0.2, 0.10 + 0.14 * k, sin(f) * 0.2) * size + Vector3(cos(a), 0, sin(a)) * (-0.1 + 0.45 * k) * size
		if det != SHADE and not bare:
			l.disc("star_a" if k == 0 else "star_b", o, (up + Vector3(cos(f), 0, sin(f)) * 0.35).normalized(), 0.6, f, _scale(tone, 1.0 + 0.1 * k, 1.0), mid)


# ------------------------------------------------------------------ trees with leaves, dead ones
static func _limb(w: Wood, g: RandomNumberGenerator, p: Vector3, d: Vector3, ln: float, r: float, tint: Color, lay: int, depth: int, tips: Array, up: float, det: int, seg := 6) -> void:
	var pts := PackedVector3Array([p])
	var q := p
	var dd := d
	for i in 3:
		dd = (dd + Vector3(g.randf_range(-0.24, 0.24), g.randf_range(-0.1, 0.2) + up * 0.5, g.randf_range(-0.24, 0.24))).normalized()
		q += dd * ln / 3.0
		pts.append(q)
	if det == SHADE:           # thinner ones throw no shadow that one would miss
		if r > 0.02:
			w.bark(lay).stem(PackedVector3Array([pts[0], pts[2], pts[3]]), PackedFloat32Array([r * 1.1, r * 0.8, r * 0.5]), 3, tint)
	elif det == FULL or r > 0.012:
		w.bark(lay).stem(pts, PackedFloat32Array([r, r * 0.8, r * 0.62, r * 0.42]), maxi(seg if det == FULL else seg - 2, 3), tint, PackedFloat32Array([0.8, 0.9, 1.0, 1.0]))
	tips.append([pts, dd, depth])
	if depth <= 0:
		return
	for k in g.randi_range(2, 3):
		var at := _at(pts, g.randf_range(0.3, 1.0))
		var side := Vector3(g.randf_range(-1, 1), g.randf_range(-0.1, 0.6), g.randf_range(-1, 1))
		_limb(w, g, at, (dd + side * 0.95).normalized(), ln * g.randf_range(0.5, 0.72), r * 0.55, tint, lay, depth - 1, tips, up, det, seg - 1)


static func _birch(w: Wood, l: Cards, g: RandomNumberGenerator) -> void:
	var det := l.det
	var h := g.randf_range(5.6, 7.2)
	var ax := _axis(g, h, g.randf_range(0.3, 0.8), 0.1)
	w.bark(BIRCH)
	_trunk(w, g, ax, 0.085, 0.015, Color(0.43, 0.43, 0.42), det)
	var tips: Array = []
	for k in 10:
		var t := lerpf(0.36, 0.97, (k + g.randf()) / 10.0)
		var a := k * 2.4 + g.randf()
		_limb(w, g, _at(ax, t), Vector3(cos(a), g.randf_range(0.5, 1.1), sin(a)).normalized(), g.randf_range(0.8, 1.25) * (1.3 - t * 0.7), 0.024, Color(0.4, 0.34, 0.33), SPRUCE, 1, tips, 0.05, det, 5)
	var mid := _at(ax, 0.55) - Vector3(0, 0.6, 0)
	var tone := Color(0.47, 0.46, 0.45) * g.randf_range(0.9, 1.05)
	for q: Array in tips:
		var pts: PackedVector3Array = q[0]
		for k in 2:
			var a := g.randf() * TAU
			var s := g.randf_range(0.75, 1.05)
			var cell := "birch_a" if g.randf() < 0.5 else "birch_b"
			var e := g.randf_range(-0.5, 0.25)
			var tw := g.randf_range(-0.5, 0.5)
			if det != FULL and k == 1:
				continue
			l.twig(cell, _bough(_at(pts, 0.6 + 0.4 * k), a, e, s, 0.4, 0.0, 0.0, 2 if det == FULL else 1), Vector3(-sin(a), tw, cos(a)), s * 0.9, 0.0, _scale(tone, 0.72, 0.6), _scale(tone, 1.08, 1.0), mid, 0.6)


static func _bare(w: Wood, l: Cards, g: RandomNumberGenerator, cold: bool) -> void:
	var det := l.det
	var h := g.randf_range(4.2, 5.6)
	var ax := _axis(g, h * 0.62, g.randf_range(0.1, 0.45), 0.08)
	var col := Color(0.42, 0.39, 0.38)
	w.bark(PINE_LOW)
	_trunk(w, g, ax, 0.125, 0.06, col, det)
	var tips: Array = []
	for k in 7:
		var t := lerpf(0.5, 1.0, (k + g.randf()) / 7.0)
		var a := k * 2.4 + g.randf()
		_limb(w, g, _at(ax, t), Vector3(cos(a), g.randf_range(0.5, 1.3), sin(a)).normalized(), g.randf_range(1.0, 1.6), 0.045, col, SPRUCE, 2, tips, 0.22, det, 6)
	var mid := _at(ax, 0.8)
	for q: Array in tips:
		var pts: PackedVector3Array = q[0]
		var a := g.randf() * TAU
		if q[2] == 0:
			var dd: Vector3 = q[1]
			var s := g.randf_range(0.6, 0.85)
			l.twig("dry_b", PackedVector3Array([pts[2], pts[2] + dd * s]), dd.cross(Vector3(cos(a), 0.3, sin(a))).normalized(), s * 0.82, 0.0, Color(0.36, 0.33, 0.32, 0.8), Color(0.42, 0.39, 0.38, 1.0), mid, 0.5)
		elif cold and det == FULL and w.dice.randf() < 0.75:
			var line := _part(pts, 0.15, 0.95, 4)
			var r := 0.03 if q[2] == 1 else 0.045
			w.bark(SNOW).pad(line, PackedFloat32Array([r * 0.4, r, r * 1.2, r * 0.9, r * 0.3]), PackedFloat32Array([0.01, 0.045, 0.06, 0.045, 0.01]), (pts[3] - pts[0]).cross(Vector3.UP).normalized(), Color(0.5, 0.5, 0.5))


## What is left of a conifer: silver wood, the top gone, stumps of branches, beards of lichen. Shapes: 0, 1 tall, 2 short and
## thick, 3 still brown needles on it.
static func _dead(w: Wood, l: Cards, g: RandomNumberGenerator, v: int) -> void:
	var det := l.det
	var h: float = [5.6, 4.6, 3.0, 5.2][v] * g.randf_range(0.92, 1.08)
	var ax := _axis(g, h, [0.5, 0.9, 0.2, 0.3][v], 0.1)
	w.bark(DEAD)
	_trunk(w, g, ax, 0.135 if v != 2 else 0.18, 0.055 if v != 2 else 0.115, Color(0.56, 0.555, 0.54), det, 1.0, 2.0, 3.0, 1.0, DEAD)
	if det == FULL:           # splinters where it broke
		_jag(w, _at(ax, 1.0), 0.05 if v != 2 else 0.11, 0.4)
	var mid := _at(ax, 0.6)
	for k: int in [20, 17, 8, 22][v]:
		var t := g.randf_range(0.2, 0.97)
		var a := k * 2.39996 + g.randf_range(-0.5, 0.5)
		var ln := g.randf_range(0.4, 1.35) * lerpf(1.15, 0.6, t)
		var e := g.randf_range(-0.5, 0.35)
		var q := Vector3(g.randf(), g.randf(), g.randf())
		var p := _at(ax, t)
		var pts := _bough(p, a, e, ln, 0.18, 0.05, (q.x - 0.5) * 0.8, 3 if det == FULL else 2)
		var rr := 0.013 + 0.018 * ln
		if det == FULL:
			w.bark(DEAD).stem(pts, PackedFloat32Array([rr, rr * 0.75, rr * 0.5, rr * 0.2]), 5, Color(0.54, 0.53, 0.52))
		elif det == LEAN:
			w.bark(DEAD).stem(pts, PackedFloat32Array([rr, rr * 0.6, rr * 0.2]), 3, Color(0.54, 0.53, 0.52))
		if q.y < 0.85:
			l.twig("spruce_d" if v == 3 and q.z < 0.6 else ("spruce_e" if q.z < 0.5 else "spruce_f"), _part(pts, 0.15, 1.0, 2 if det == FULL else 1), Vector3(-sin(a), (q.x - 0.5) * 0.9, cos(a)), ln * 0.72, 0.0, Color(0.5, 0.49, 0.48, 0.8), Color(0.6, 0.59, 0.58, 1.0), mid, 0.4)


# ------------------------------------------------------------------ bushes and undergrowth
## Shapes: 0 juniper, 1 willow, 2 another leafy one, 3 juniper with dry wood. All of them tall and wide enough to hide in.
static func _bush(w: Wood, l: Cards, g: RandomNumberGenerator, v: int, cold := false) -> void:
	var det := l.det
	var h := g.randf_range(1.05, 1.3)
	var mid := Vector3(0, h * 0.1, 0)
	if v == 0 or v == 3:
		var n := 46 if v == 0 else 34
		for k in n:
			var a := k * 2.39996 + g.randf_range(-0.3, 0.3)
			var f := sqrt((k + 0.5) / n)
			var q := Vector3(g.randf(), g.randf(), g.randf())
			if det != FULL and k % 2 == 1:
				continue
			var ln := h * lerpf(1.08, 0.66, f * f) * (0.74 + 0.4 * q.x)
			var e := lerpf(1.45, 0.78, f) + (q.y - 0.5) * 0.3
			var o := Vector3(cos(a), 0, sin(a)) * 0.46 * f * (0.8 + 0.4 * q.y)
			var tw := q.z * PI
			var d := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
			var side := d.cross(Vector3(cos(tw + a), 0.2, sin(tw + a))).normalized()
			var k2 := 0.86 + 0.28 * q.x
			var pts := _bough(o, a, e, ln, 0.02, 0.14, 0.0, 2 if det == FULL else 1)
			if cold and e < 1.2:
				l.snow("juniper_a" if k % 3 else "juniper_b", pts, side, ln * (0.5 if det == FULL else 0.72), 0.0, 0.96, mid, false, 2)
			l.twig("juniper_a" if k % 3 else "juniper_b", pts, side, ln * (0.5 if det == FULL else 0.72), 0.0, Color(0.24, 0.25, 0.24, 0.3), Color(0.56 * k2, 0.57 * k2, 0.53 * k2, 1.0), mid - Vector3(0, 0.3, 0), 0.5)
		if v == 3 and det != SHADE:
			_sticks(w, l, g, h, 4, "dry_b", Color(0.44, 0.41, 0.39, 1.0), det)
		return
	_sticks(w, l, g, h, 8, "", Color.WHITE, det)
	var n := 15
	for k in n:
		var a := k * 2.39996 + g.randf_range(-0.25, 0.25)
		var f := sqrt((k + 0.5) / n)
		var q := Vector3(g.randf(), g.randf(), g.randf())
		if det != FULL and k % 3 == 1:
			continue
		var ln := h * (0.78 + 0.3 * q.x)
		var e := lerpf(1.4, 0.5, f) + (q.y - 0.5) * 0.2
		var o := Vector3(cos(a), 0, sin(a)) * 0.12 * f + Vector3(0, 0.02, 0)
		var k2 := 0.84 + 0.3 * q.z
		l.twig("willow_a" if v == 1 else "willow_b", _bough(o, a, e, ln, 0.16, 0.0, 0.0, 2 if det == FULL else 1), Vector3(-sin(a), (q.z - 0.5) * 0.9, cos(a)), ln * 1.0, ln * 0.1 if det == FULL else 0.0,
			Color(0.3, 0.3, 0.3, 0.35), Color(0.5 * k2, 0.5 * k2, 0.49 * k2, 1.0), mid - Vector3(0, 0.4, 0), 0.6, q.x < 0.5)
	for k in 7:             # some higher up: the camera looks down into the middle of it
		var a := k * 2.39996 + g.randf_range(-0.3, 0.3)
		var q := Vector3(g.randf(), g.randf(), g.randf())
		if det != FULL and k % 2 == 1:
			continue
		var o := Vector3(cos(a), 0, sin(a)) * 0.2 * q.z + Vector3(0, h * (0.36 + 0.2 * q.y), 0)
		var k2 := 0.9 + 0.25 * q.z
		l.twig("willow_a" if v == 1 else "willow_b", _bough(o, a + 2.6, 0.45 + 0.5 * q.x, h * 0.62, 0.15, 0.0, 0.0, 1), Vector3(-sin(a + 2.6), q.y - 0.5, cos(a + 2.6)), h * 0.6, 0.0,
			Color(0.36, 0.36, 0.36, 0.5), Color(0.5 * k2, 0.5 * k2, 0.49 * k2, 1.0), mid - Vector3(0, 0.4, 0), 0.7, q.x < 0.5)


## Bare stalks out of one root.
static func _sticks(w: Wood, l: Cards, g: RandomNumberGenerator, h: float, n: int, cell: String, tint: Color, det: int, cold := false) -> void:
	for k in n:
		var a := k * 2.39996 + g.randf_range(-0.4, 0.4)
		var e := g.randf_range(0.75, 1.35)
		var ln := h * g.randf_range(0.6, 0.95)
		var pts := _bough(Vector3(cos(a), -0.02, sin(a)) * 0.05, a, e, ln, 0.1, 0.06, g.randf_range(-0.4, 0.4), 2)
		if det == FULL:
			w.bark(SPRUCE).stem(pts, PackedFloat32Array([0.014, 0.01, 0.004]), 4, Color(0.5, 0.45, 0.4), PackedFloat32Array([0.4, 0.7, 1.0]))
		if cell != "":
			var b := g.randf() * TAU
			l.twig(cell, pts, Vector3(cos(b), 0, sin(b)), ln * 0.85, 0.0, tint * Color(0.6, 0.6, 0.6, 0.6), tint, Vector3.ZERO, 0.4)
			if cold:
				l.snow(cell, pts, Vector3(cos(b), 0, sin(b)), ln * 0.85, 0.0, 0.95, Vector3.ZERO)


## Winter: bare twigs with snow in the forks, or a juniper bent under it; a drift around the foot.
static func _snowbush(w: Wood, l: Cards, g: RandomNumberGenerator, v: int) -> void:
	var det := l.det
	var h := g.randf_range(1.0, 1.25)
	if v == 2:
		_bush(w, l, g, 0, true)
	else:
		_sticks(w, l, g, h, 9, "dry_b" if v == 0 else "dry_a", Color(0.42, 0.38, 0.35, 1.0), det, true)
	if det == SHADE:
		return
	w.bark(SNOW)
	var dr := g.randf() * TAU
	var d := Vector3(cos(dr), 0, sin(dr))
	w.pad(PackedVector3Array([d * -0.5, d * -0.3, d * -0.05, d * 0.25, d * 0.55]), PackedFloat32Array([0.04, 0.3, 0.38, 0.28, 0.04]), PackedFloat32Array([0.0, 0.07, 0.11, 0.07, 0.0]), Vector3(-sin(dr), 0, cos(dr)), Color(0.5, 0.5, 0.5))


## Shapes: 0 green, 1 turning brown, 2 small.
static func _fern(l: Cards, g: RandomNumberGenerator, v: int) -> void:
	var n: int = [13, 11, 8][v]
	var h: float = [0.95, 0.84, 0.62][v]
	for k in n:
		var a := k * TAU / n + g.randf_range(-0.25, 0.25)
		var q := Vector3(g.randf(), g.randf(), g.randf())
		if l.det != FULL and k % 2 == 1:
			continue
		var ln := h * (0.75 + 0.4 * q.x)
		var dry := v == 1 and q.y < 0.4 or q.y < 0.08
		var k2 := 0.86 + 0.26 * q.z
		l.twig("fern_b" if dry else "fern_a", _bough(Vector3(cos(a), 0, sin(a)) * 0.03, a, 0.6 + 0.45 * q.z, ln, 0.45, 0.05, (q.y - 0.5) * 0.3, 3 if l.det == FULL else 1), Vector3(-sin(a), (q.x - 0.5) * 0.4, cos(a)), ln * 0.56, ln * 0.06 if l.det == FULL else 0.0,
			Color(0.26, 0.26, 0.26, 0.4), Color(0.5 * k2, 0.5 * k2, 0.5 * k2, 1.0), Vector3(0, -0.35, 0), 0.8)


## Cushion of small shrubs.
static func _tuft(l: Cards, g: RandomNumberGenerator, cell: String, n: int, h: float, rad: float) -> void:
	for k in n:
		var a := k * 2.39996 + g.randf_range(-0.3, 0.3)
		var f := sqrt((k + 0.5) / n)
		var q := Vector3(g.randf(), g.randf(), g.randf())
		if l.det != FULL and k % 2 == 1:
			continue
		var ln := h * (0.72 + 0.45 * q.x)
		var e := lerpf(1.1, 0.5, f) + (q.y - 0.5) * 0.5
		var k2 := 0.84 + 0.32 * q.z
		l.twig(cell, _bough(Vector3(cos(a), 0, sin(a)) * rad * (f * 1.15 - 0.3), a, e, ln, 0.1, 0.0, 0.0, 1), Vector3(-sin(a), (q.x - 0.5), cos(a)), ln * 1.25, 0.0,
			Color(0.26, 0.26, 0.26, 0.3), Color(0.55 * k2, 0.55 * k2, 0.55 * k2, 1.0), Vector3(0, -0.4, 0), 0.9, q.y < 0.5)
	for k in 7:         # on top some that lie flat: what points at the camera is hardly seen and would leave a hole
		var a := k * 2.39996 + g.randf_range(-0.5, 0.5)
		var q := Vector3(g.randf(), g.randf(), g.randf())
		if l.det != FULL and k % 2 == 1:
			continue
		var d := Vector3(cos(a), 0.12, sin(a))
		var k2 := 0.84 + 0.32 * q.z
		var b := k * TAU * 3.0 / 7.0 + 0.6 * q.x
		var o := Vector3(cos(b), 0, sin(b)) * rad * (0.75 if k > 0 else 0.0) + Vector3(0, h * (0.3 + 0.25 * q.y), 0) - d * h * 0.45
		l.twig(cell, PackedVector3Array([o, o + d * h]), Vector3(-sin(a), 0, cos(a)), h * 1.25, 0.0, Color(0.36, 0.36, 0.36, 0.5), Color(0.52 * k2, 0.52 * k2, 0.52 * k2, 1.0), Vector3(0, -0.4, 0), 0.9, q.y < 0.5)


## Young spruce (0, 1) or pine (2), knee to chest high.
static func _sapling(w: Wood, l: Cards, g: RandomNumberGenerator, v: int) -> void:
	var h: float = [0.95, 0.65, 0.85][v] * g.randf_range(0.9, 1.1)
	var tone := Color(0.46, 0.5, 0.46) * g.randf_range(0.9, 1.05)
	if l.det != SHADE:
		w.bark(SPRUCE).stem(PackedVector3Array([Vector3(0, -0.04, 0), Vector3(0.01, h * 0.5, 0), Vector3(0, h * 0.8, 0.01)]), PackedFloat32Array([0.014, 0.009, 0.004]), 4, Color(0.5, 0.45, 0.4))
	var n: int = [17, 13, 12][v]
	for k in n:
		var t := float(k) / n
		var a := k * 2.39996
		var q := Vector3(g.randf(), g.randf(), g.randf())
		if l.det != FULL and k % 2 == 1:
			continue
		var ln := h * lerpf(0.5, 0.26, t) * (0.85 + 0.3 * q.x)
		var p := Vector3(0, h * lerpf(0.08, 0.72, t), 0)
		l.twig(["spruce_s", "spruce_t", "pine_a"][v], _bough(p, a, lerpf(0.15, 0.8, t), ln, 0.12, 0.1, 0.0, 1), Vector3(-sin(a), (q.y - 0.5) * 0.4, cos(a)), ln * 0.78, 0.0, _scale(tone, 0.5, 0.4), _scale(tone, 0.9 + 0.25 * t, 1.0), p - Vector3(0, 0.4, 0), 0.6, q.z < 0.5)
	for k in 2:
		l.twig("leader" if v < 2 else "pine_b", PackedVector3Array([Vector3(0, h * 0.5, 0), Vector3(0, h * 1.02, 0)]), Vector3(cos(k * PI * 0.5), 0, sin(k * PI * 0.5)), h * 0.34, 0.0, _scale(tone, 0.7, 0.6), _scale(tone, 1.12, 1.0), Vector3.ZERO, 0.5)


# ------------------------------------------------------------------ stones, dead wood
static func _stone(w: Wood, g: RandomNumberGenerator, v: int) -> void:
	w.bark(ROCK)
	for k: int in [1, 2, 3, 1, 4][v]:
		var r := g.randf_range(0.26, 0.42) * (1.0 if k == 0 else 0.48)
		var a := g.randf() * TAU
		var o := Vector3.ZERO if k == 0 else Vector3(cos(a), 0, sin(a)) * g.randf_range(0.42, 0.72)
		w.rock(o, Vector3(r * g.randf_range(1.0, 1.4), r * g.randf_range(0.62, 0.95), r), g, Color(0.49, 0.49, 0.48).lerp(Color(0.46, 0.45, 0.42), g.randf()), 6, 10)


## Shapes: 0 sawn, 1 sawn and rotten, 2 broken by the wind, 3 low and mossy.
static func _stump(w: Wood, g: RandomNumberGenerator, v: int) -> void:
	var r := g.randf_range(0.16, 0.23)
	var h: float = [0.34, 0.28, 0.55, 0.2][v] * g.randf_range(0.9, 1.15)
	var lay: int = [PINE_LOW, SPRUCE, SPRUCE, PINE_LOW][v]
	var pts := PackedVector3Array([Vector3(0, -0.08, 0), Vector3(0, 0.05, 0), Vector3(0, 0.16, 0), Vector3(0.01, h, 0)])
	var rr := PackedFloat32Array([r * 1.75, r * 1.3, r * 1.06, r * 0.98])
	w.bark(lay, MOSS).stem(pts, rr, 13, Color(0.5, 0.49, 0.48), PackedFloat32Array([0.6, 0.85, 1.0, 1.0]), PackedFloat32Array([0.6, 0.45, 0.2, 0.1]) if v == 3 or v == 1 else PackedFloat32Array(), PackedFloat32Array([0.2, 0.14, 0.07, 0.05]), g.randf() * TAU, RINGS if v != 2 else DEAD)
	for k in 5:              # roots
		var a := k * 1.257 + g.randf_range(-0.35, 0.35)
		var ln := g.randf_range(0.28, 0.6)
		w.bark(lay).stem(_bough(Vector3(cos(a), 0.0, sin(a)) * r * 0.9 + Vector3(0, 0.07, 0), a, -0.05, ln, 0.25, 0.0, g.randf_range(-0.6, 0.6), 2), PackedFloat32Array([r * 0.34, r * 0.22, 0.012]), 5, Color(0.48, 0.46, 0.44))
	if v == 2:
		w.bark(DEAD)
		_jag(w, Vector3(0.01, h, 0), r, 0.3)


## Fallen tree, sunk into the ground a little, moss along its back. Shapes: 0 with branches, 1 broken in two, 2 short, rotten.
static func _fallen(w: Wood, l: Cards, g: RandomNumberGenerator, v: int) -> void:
	var ln: float = [3.4, 3.0, 1.7][v] * g.randf_range(0.9, 1.1)
	var r: float = [0.13, 0.15, 0.17][v]
	var pts := PackedVector3Array()
	var rr := PackedFloat32Array()
	var mx := PackedFloat32Array()
	for i in 6:
		var t := i / 5.0
		pts.append(Vector3((t - 0.5) * ln, r * 0.78 + 0.02 * sin(t * 5.0), sin(t * 3.0 + v) * 0.09))
		rr.append(r * lerpf(1.0, 0.72, t) * g.randf_range(0.95, 1.06))
		mx.append(0.0)
	var lob := PackedFloat32Array([0.05, 0.05, 0.05, 0.05, 0.05, 0.05])
	if v == 1:
		w.bark(SPRUCE).stem(pts.slice(0, 4), rr.slice(0, 4), 10, Color(0.5, 0.48, 0.46), PackedFloat32Array(), mx, lob, 1.0, RINGS, true)
		var sh := Vector3(0.12, 0.05, 0.1)
		w.stem(PackedVector3Array([pts[3] + sh, pts[4] + sh * 1.6, pts[5] + sh * 2.2]), rr.slice(3, 6), 10, Color(0.5, 0.48, 0.46), PackedFloat32Array(), mx, lob, 2.0, RINGS, true)
	else:
		w.bark(PINE_LOW if v == 0 else DEAD).stem(pts, rr, 10, Color(0.5, 0.48, 0.46), PackedFloat32Array(), mx, lob, 1.0, RINGS, true)
	w.bark(MOSS)
	for k in 3:
		var t0 := g.randf_range(0.02, 0.7)
		var line := _part(pts, t0, t0 + g.randf_range(0.18, 0.3), 4)
		for j in 5:
			line[j] += Vector3(0, r * 0.62, g.randf_range(-0.03, 0.03))
		w.pad(line, PackedFloat32Array([0.02, r * 0.75, r * 0.95, r * 0.7, 0.02]), PackedFloat32Array([0.0, 0.045, 0.06, 0.045, 0.0]), Vector3.BACK, Color(0.5, 0.5, 0.5))
	if v == 0:
		for k in 7:
			var t := g.randf_range(0.3, 1.0)
			var a := g.randf_range(-0.6, 0.6) + (0.0 if k % 2 else PI)
			var p := _at(pts, t) + Vector3(0, r * 0.4, 0)
			var pt := _bough(p, PI * 0.5 + a, g.randf_range(0.1, 1.0), g.randf_range(0.25, 0.7), 0.1, 0.0, 0.3, 2)
			w.bark(DEAD).stem(pt, PackedFloat32Array([0.022, 0.015, 0.006]), 4, Color(0.45, 0.42, 0.4))
			if k < 3:
				l.twig("spruce_e", pt, Vector3(1, 0.2, 0), 0.4, 0.0, Color(0.4, 0.38, 0.36, 0.8), Color(0.48, 0.46, 0.44, 1.0), Vector3(0, -0.5, 0), 0.6)


## Sticks on the ground, in two of the shapes a fallen branch that still has needles.
static func _twigs(w: Wood, l: Cards, g: RandomNumberGenerator, v: int) -> void:
	for k in [6, 8, 4, 4][v]:
		var a := g.randf() * TAU
		var o := Vector3(g.randf_range(-0.4, 0.4), 0.014, g.randf_range(-0.4, 0.4))
		var ln := g.randf_range(0.2, 0.62)
		w.bark(DEAD if g.randf() < 0.5 else SPRUCE).stem(_bough(o, a, 0.05, ln, 0.05, 0.0, g.randf_range(-0.7, 0.7), 2), PackedFloat32Array([0.013, 0.010, 0.005]), 4, Color(0.44, 0.4, 0.37))
	if v >= 2:
		var a := g.randf() * TAU
		l.twig("spruce_d" if v == 2 else "pine_d", _bough(Vector3(cos(a), 0, sin(a)) * -0.5 + Vector3(0, 0.05, 0), a, 0.06, 1.15, 0.05, 0.0, 0.3, 2), Vector3(-sin(a), 0.12, cos(a)), 0.72, 0.05, Color(0.42, 0.4, 0.38, 0.8), Color(0.5, 0.48, 0.46, 1.0), Vector3(0, -1.0, 0), 1.0)


## Shapes: 0, 1 of a pine, 2 of a spruce.
static func _cones(w: Wood, g: RandomNumberGenerator, v: int) -> void:
	w.bark(SPRUCE)
	for k in 9 if v < 2 else 6:
		var a := g.randf() * TAU
		var o := Vector3(g.randf_range(-0.55, 0.55), 0.025, g.randf_range(-0.55, 0.55))
		var d := Vector3(cos(a), g.randf_range(-0.1, 0.2), sin(a)) * (g.randf_range(0.04, 0.055) if v < 2 else g.randf_range(0.07, 0.09))
		w.stem(PackedVector3Array([o - d, o - d * 0.5, o, o + d * 0.65, o + d]), PackedFloat32Array([0.006, 0.027, 0.031, 0.019, 0.003]), 6, Color(0.66, 0.52, 0.41))
