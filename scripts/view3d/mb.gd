class_name MB
extends RefCounted
## Mesh builder of the HD 3D view. Everything in the world that is not a plant or a person is put together here from
## solids with bevelled edges, so light catches the rims. One mesh per model, one shader (shaders/hd/prop.gdshader):
## each vertex says which layer of the material array it wears.
##
##   COLOR     tint (the layer's picture is multiplied by tint * 2; (.5, .5, .5) leaves it as painted).
##             alpha: 1 plain, ~.88 wire mesh, ~.72 glows, ~.47 glows while the town has power, ~.22 blinks
##   UV        metres on the face, grain along u;  UV2: size of the face (the shader wears down its rims; < 0: none)
##   CUSTOM0   layer, seed (shifts the picture), gloss (.5 = as painted), metal
## Units: metres, y up, the front of a model looks to +Z.
##
## old() makes what follows look used: boards get a tone, a width and a length of their own and lie a little crooked, long
## ones sag, corners are knocked off, poles are bent, drums dented. It is off in a fresh MB (guns, people, glass,
## instruments); Props3D, Models3D and Camp3D switch it on. Straight things inside an aged model: old(0) ... old(1).

const GRASS := 0
const NEEDLES := 1
const DIRT := 2
const CONCRETE := 3
const ASPHALT := 4
const PLANKS := 5
const SNOW := 6
const TILE := 7
const GRAVEL := 8
const MOSS := 9
const BRICK := 10
const PLASTER := 11
const SIDING := 12
const LOGS := 13
const CORR := 14
const PAINT := 15
const RUST := 16
const WOOD := 17
const BARK := 18
const FABRIC := 19
const PANEL := 20
const WALLTILE := 21
const CARD := 22
const RUBBER := 23
const GRAINED := [PLANKS, SIDING, LOGS, WOOD]     # u follows the longest side of the box
const STONE := [CONCRETE, BRICK, PLASTER, PANEL, ASPHALT]
const SHEET := [PAINT, RUST, CORR]
const RAW := Color(0.5, 0.5, 0.5)                 # the layer as painted

const FACES := [[4, 5, 6, 7], [3, 2, 1, 0], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]

static var _bev := PackedInt32Array()      # triangles of a bevelled box over its 24 vertices
static var _pln := PackedInt32Array()      # the same without bevels

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var cu := PackedByteArray()
var ix := PackedInt32Array()

var mat := -1             # layer for what follows; -1: guessed from the colour
var gloss := 0.5
var metal := -1.0         # -1: by layer
var bevel := 0.016
var xf := Transform3D.IDENTITY     # everything built is put through this
var age := 0.0            # 0 as drawn .. 1 old (see old())
var across := false       # loft: the grain runs round the body instead of along it (rolled straw)
var cell := -1            # >= 0: part of a wall, goes down with this cell (Walls3D); such parts have no worn rims
var _seed := 1
var _rng: RandomNumberGenerator = null


func m(layer: int, gloss_ := 0.5, metal_ := -1.0) -> MB:
	mat = layer
	gloss = gloss_
	metal = metal_
	return self


## How worn everything built from here on is. sd: a number of the model, so that it looks the same every time.
func old(k: float, sd := 0) -> MB:
	age = k
	if _rng == null or sd != 0:
		_rng = RandomNumberGenerator.new()
		_rng.seed = sd if sd != 0 else 7
	return self


## A random number between a and b out of the model's own dice (the middle of the two without ageing).
func rnd(a: float, b: float) -> float:
	return _rng.randf_range(a, b) if _rng else (a + b) * 0.5


func odds(k: float) -> bool:
	return _rng != null and _rng.randf() < k


## The colour of one board or sheet among many.
func tone(col: Color, k := 1.0) -> Color:
	if _rng == null:
		return col
	var q := _rng.randf()
	var l := _rng.randf_range(0.8, 1.14)
	var g := _rng.randf_range(0.62, 1.1)
	if q < 0.1:             # rotten
		l = 0.6
		g = 0.8
	elif q > 0.92:          # a newer one
		l = 1.24
		g = 1.12
	return Color.from_hsv(col.h, clampf(col.s * lerpf(1.0, g, k), 0.0, 1.0), clampf(col.v * lerpf(1.0, l, k), 0.0, 1.0), col.a)


func at(x := 0.0, y := 0.0, z := 0.0, yaw := 0.0, pitch := 0.0, roll := 0.0) -> MB:
	xf = Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), Vector3(x, y, z))
	return self


func home() -> MB:
	xf = Transform3D.IDENTITY
	return self


## Browns are wood, near-black is rubber, the rest is painted metal.
static func guess(col: Color) -> int:
	if col.v < 0.17:
		return RUBBER
	if col.s > 0.24 and col.h > 0.035 and col.h < 0.135 and col.v < 0.72:
		return WOOD
	return PAINT


func _layer(col: Color) -> int:
	return mat if mat >= 0 else guess(col)


static func _tri(pos: PackedVector3Array, i: int, j: int, k: int) -> Array:
	# Godot: front faces wind clockwise
	if (pos[j] - pos[i]).cross(pos[k] - pos[i]).dot(pos[i] + pos[j] + pos[k]) > 0.0:
		return [i, k, j]
	return [i, j, k]


static func _topology() -> void:
	var cube := [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1),
		Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]
	var pos := PackedVector3Array()
	pos.resize(24)
	var by_corner := {}        # cube corner -> [[face, vertex]]
	for f in 6:
		for k in 4:
			var a: Vector3 = cube[FACES[f][k]]
			pos[f * 4 + k] = a + ((cube[FACES[f][(k + 1) % 4]] as Vector3) - a) * 0.1 + ((cube[FACES[f][(k + 3) % 4]] as Vector3) - a) * 0.1
			by_corner.get_or_add(FACES[f][k], []).append([f, f * 4 + k])
	for f in 6:
		var b := f * 4
		for t in [_tri(pos, b, b + 1, b + 2), _tri(pos, b, b + 2, b + 3)]:
			_pln.append_array(t)
			_bev.append_array(t)
	for a in 8:                # corners
		var q: Array = by_corner[a]
		_bev.append_array(_tri(pos, q[0][1], q[1][1], q[2][1]))
	for a in 8:                # edges: two corners that share two faces
		for b in range(a + 1, 8):
			var sh: Array = []
			for qa in by_corner[a]:
				for qb in by_corner[b]:
					if qa[0] == qb[0]:
						sh.append([qa[1], qb[1]])
			if sh.size() == 2:
				_bev.append_array(_tri(pos, sh[0][0], sh[0][1], sh[1][1]))
				_bev.append_array(_tri(pos, sh[0][0], sh[1][1], sh[1][0]))


func _put(p: Vector3, nn: Vector3, col: Color, t: Vector2, s: Vector2, lay: int, sd: int) -> void:
	v.append(xf * p)
	n.append((xf.basis * nn).normalized())
	c.append(col)
	uv.append(t)
	uv2.append(s if cell < 0 else Vector2(s.x, -2.0 - cell))
	cu.append(lay)
	cu.append(sd)
	cu.append(int(gloss * 255.0))
	cu.append(int((metal if metal >= 0.0 else (0.35 if lay == RUST else 0.0)) * 255.0))


func _next_seed() -> int:
	_seed = (_seed * 73 + 41) % 251
	return _seed


## Eight corners: four around the bottom, the four above them.
func hexa(p: Array, col: Color, bv := -1.0) -> void:
	if _pln.is_empty():
		_topology()
	var lay := _layer(col)
	var sd := _next_seed()
	var ins: Array = []
	if age > 0.0:
		if lay in GRAINED:
			if _aged_board(p, col, lay, sd, bv):
				return
			col = tone(col, age)
		elif lay in SHEET:
			col = tone(col, age * 0.3)
		p = _worn(p, lay, bv)
		ins = _chips(p, lay, bevel if bv < 0.0 else bv)
	var mid := Vector3.ZERO
	for q in p:
		mid += q
	mid /= 8.0
	var ex: float = ((p[1] as Vector3) - p[0]).length()
	var ez: float = ((p[3] as Vector3) - p[0]).length()
	var ey: float = ((p[4] as Vector3) - p[0]).length()
	var least := minf(ex, minf(ez, ey))
	var b := minf(bevel if bv < 0.0 else bv, least * 0.3)
	var flat := b < 0.004
	if flat:
		b = 0.0
	var i0 := v.size()
	var longest := maxf(ex, maxf(ey, ez))
	for f in 6:
		var q: Array = FACES[f]
		var a0: Vector3 = p[q[0]]
		var a1: Vector3 = p[q[1]]
		var a2: Vector3 = p[q[2]]
		var a3: Vector3 = p[q[3]]
		var nn := (a1 - a0).cross(a3 - a0)
		if nn.length_squared() < 1e-12:
			nn = (a2 - a1).cross(a3 - a1)
		nn = nn.normalized()
		if nn.dot((a0 + a1 + a2 + a3) * 0.25 - mid) < 0.0:
			nn = -nn
		var lu := maxf((a1 - a0).length(), (a2 - a3).length())
		var lv := maxf((a3 - a0).length(), (a2 - a1).length())
		var swap: bool = lay in GRAINED and lv > lu * 1.02 and lv > longest * 0.7
		var qs := [a0, a1, a2, a3]
		for k in 4:
			var o: Vector3 = qs[k]
			var bu := b              # how far this corner is worn back along the two edges of the face
			var bw := b
			if b > 0.0:
				if not ins.is_empty():
					var ia := _axis(q[k], q[k ^ 1])
					var ib := _axis(q[k], q[3 - k])
					bu = ins[q[k]][ia]
					bw = ins[q[k]][ib]
				o += ((qs[k ^ 1] as Vector3) - o).normalized() * bu + ((qs[3 - k] as Vector3) - o).normalized() * bw
			var t := Vector2(bu if k == 0 or k == 3 else lu - bu, lv - bw if k < 2 else bw)
			_put(o, nn, col, Vector2(t.y, t.x) if swap else t, Vector2(lv, lu) if swap else Vector2(lu, lv), lay, sd)
	var mirrored: bool = ((p[1] as Vector3) - p[0]).cross((p[3] as Vector3) - p[0]).dot((p[4] as Vector3) - p[0]) > 0.0
	if xf.basis.determinant() < 0.0:
		mirrored = not mirrored
	var tr := _pln if flat else _bev
	var out := PackedInt32Array()
	out.resize(tr.size())
	if mirrored:
		for k in range(0, tr.size(), 3):
			out[k] = tr[k] + i0
			out[k + 1] = tr[k + 2] + i0
			out[k + 2] = tr[k + 1] + i0
	else:
		for k in tr.size():
			out[k] = tr[k] + i0
	ix.append_array(out)


# ------------------------------------------------------------------ years in the rain
## Which edge of the box joins two of its corners: 0 along x, 1 along z, 2 along y.
static func _axis(a: int, b: int) -> int:
	if absi(a - b) == 4:
		return 2
	var lo := mini(a, b) % 4
	var hi := maxi(a, b) % 4
	return 0 if (lo == 0 and hi == 1) or (lo == 2 and hi == 3) else 1


## Solid boxes: the corners are not where the carpenter or the press had put them. Sheet metal only gives way inwards, so
## that plates and signs on it stay in front of it.
func _worn(p: Array, lay: int, bv: float) -> Array:
	if bv == 0.0 or not (lay in SHEET or lay in STONE or lay in GRAINED):
		return p
	var d := [(p[1] as Vector3) - p[0], (p[3] as Vector3) - p[0], (p[4] as Vector3) - p[0]]
	var least: float = minf(d[0].length(), minf(d[1].length(), d[2].length()))
	if least < 0.02:
		return p
	var k := minf(least * 0.035, 0.014) * age
	var mid: Vector3 = (p[0] + p[6]) * 0.5
	var out: Array = []
	for q: Vector3 in p:
		var r := Vector3(rnd(0.0, 1.0), rnd(0.0, 1.0), rnd(0.0, 1.0))
		var o := q
		for i in 3:
			var u: Vector3 = d[i].normalized()
			o -= u * signf((q - mid).dot(u)) * r[i] * r[i] * k
		out.append(o)
	return out


## Per corner and edge: how far it is worn back. Now and then a whole corner is missing.
func _chips(p: Array, lay: int, b: float) -> Array:
	var ln := [((p[1] as Vector3) - p[0]).length(), ((p[3] as Vector3) - p[0]).length(), ((p[4] as Vector3) - p[0]).length()]
	var least: float = minf(ln[0], minf(ln[1], ln[2]))
	b = minf(b, least * 0.3)
	var stone: bool = lay in STONE
	var most := 0.13 if stone else (0.05 if lay in GRAINED else 0.02)
	var out: Array = []
	for i in 8:
		var hit := _rng.randf() < (0.3 if stone else 0.16) * age and b >= 0.004
		var c := Vector3.ZERO
		for k in 3:
			var w := b * _rng.randf_range(0.5, 1.5)
			if hit:
				w = _rng.randf_range(2.0, 7.0) * b
			c[k] = minf(minf(w, most), ln[k] * 0.36)
		out.append(c)
	return out


const ENDS := [[[0, 3, 7, 4], [1, 2, 6, 5]], [[0, 1, 5, 4], [3, 2, 6, 7]], [[0, 1, 2, 3], [4, 5, 6, 7]]]


## A box of a grained layer that is long enough to be a board or a beam: crooked, sagging, with a tone of its own. Fewer
## triangles than a bevelled box; the shader rounds the edges. False: it is a block.
func _aged_board(p: Array, col: Color, lay: int, sd: int, bv: float) -> bool:
	var d := [(p[1] as Vector3) - p[0], (p[3] as Vector3) - p[0], (p[4] as Vector3) - p[0]]
	var ln := [d[0].length(), d[1].length(), d[2].length()]
	var a := 0
	for i in [1, 2]:
		if ln[i] > ln[a]:
			a = i
	var l: float = ln[a]
	var i1 := (a + 1) % 3
	var i2 := (a + 2) % 3
	var w: float = maxf(ln[i1], ln[i2])
	var th: float = minf(ln[i1], ln[i2])
	if l < 0.3 or l < w * 1.7 or th < 0.003:
		return false
	var u: Vector3 = d[a] / l
	var wide := i1 if ln[i1] >= ln[i2] else i2
	var side: Vector3 = d[wide].normalized()
	var thin: Vector3 = d[i2 if wide == i1 else i1].normalized()
	var upright := absf(u.y) > 0.8
	var ends: Array = []
	for e in 2:
		var r: Array = []
		# an end a bit shorter, hardly ever longer; posts stay where they carry something
		var s := rnd(-1.0, 0.35) * minf(0.022 * l, 0.026) * (0.25 if upright else 1.0) * age * (1.0 if e == 1 else -1.0)
		var o := side * rnd(-1.0, 1.0) * minf(0.009 * l, 0.014) * age + thin * rnd(-1.0, 1.0) * minf(0.003 * l, 0.003) * age
		var skew := rnd(-1.0, 1.0) * minf(w * 0.07, 0.014) * age
		var slim := rnd(0.0, 1.0) * minf(w * 0.05, 0.008) * age
		var mid := Vector3.ZERO
		for k in 4:
			mid += p[ENDS[a][e][k]]
		mid *= 0.25
		for k in 4:
			var q: Vector3 = p[ENDS[a][e][k]]
			var at_side := signf((q - mid).dot(side))
			r.append(q + u * (s + at_side * skew) + o - side * at_side * slim)
		ends.append(r)
	var rings: Array = [ends[0], ends[1]]
	if l > 1.15 and l / th > 14.0 and lay != SIDING and lay != LOGS:
		var sag := minf(0.008 * l, 0.02) * age
		var by := thin * rnd(-1.0, 1.0) * sag * 0.5 + side * rnd(-1.0, 1.0) * sag * 0.8
		if not upright:
			by.y = -absf(by.y) - rnd(0.2, 1.0) * sag * 0.5
		var n := 2 if l < 2.4 else 3
		rings = [ends[0]]
		for i in range(1, n):
			var t := float(i) / n
			var r: Array = []
			for k in 4:
				r.append((ends[0][k] as Vector3).lerp(ends[1][k], t) + by * sin(t * PI))
			rings.append(r)
		rings.append(ends[1])
	beam(rings, tone(col, age), 0.0, 0.0, lay, sd)
	return true


## Four-sided bar through rings of four corners each. br0, br1: > 0 the end is broken off, splinters of that length.
func beam(rings: Array, col: Color, br0 := 0.0, br1 := 0.0, lay := -1, sd := -1) -> void:
	if lay < 0:
		lay = _layer(col)
	if sd < 0:
		sd = _next_seed()
	var n := rings.size()
	var at_: Array = [0.0]
	var mids: Array = []
	for i in n:
		var m4: Vector3 = (rings[i][0] + rings[i][1] + rings[i][2] + rings[i][3]) * 0.25
		if i > 0:
			at_.append(at_[i - 1] + m4.distance_to(mids[i - 1]))
		mids.append(m4)
	var ln: float = at_[n - 1]
	var mir := xf.basis.determinant() < 0.0
	for j in 4:
		var j2 := (j + 1) % 4
		var w := maxf((rings[0][j] as Vector3).distance_to(rings[0][j2]), (rings[n - 1][j] as Vector3).distance_to(rings[n - 1][j2]))
		var i0 := v.size()
		var flip := false
		for i in n:
			var a: Vector3 = rings[maxi(i - 1, 0)][j]
			var b: Vector3 = rings[mini(i + 1, n - 1)][j]
			var nn := (b - a).cross((rings[i][j2] as Vector3) - rings[i][j]).normalized()
			var out_: bool = nn.dot(((rings[i][j] + rings[i][j2]) as Vector3) * 0.5 - mids[i]) >= 0.0
			if not out_:
				nn = -nn
			flip = out_
			_put(rings[i][j], nn, col, Vector2(at_[i], 0.0), Vector2(ln, w), lay, sd)
			_put(rings[i][j2], nn, col, Vector2(at_[i], w), Vector2(ln, w), lay, sd)
		for i in n - 1:
			var q := i0 + i * 2
			if flip != mir:          # clockwise seen from outside
				ix.append_array([q, q + 1, q + 2, q + 1, q + 3, q + 2])
			else:
				ix.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
	for e in 2:
		var r: Array = rings[0 if e == 0 else n - 1]
		var d: Vector3 = ((mids[0] - mids[1]) if e == 0 else (mids[n - 1] - mids[n - 2])).normalized()
		var br := br0 if e == 0 else br1
		if br <= 0.0:
			_cap(r, d, col, lay, sd)
		else:
			_splinters(r, d, br, col, lay, sd, ln)


func _tri_out(p: Array, nn: Vector3, col: Color, t: Array, s: Vector2, lay: int, sd: int) -> void:
	var i := v.size()
	for k in p.size():
		_put(p[k], nn, col, t[k], s, lay, sd)
	var turned: bool = ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(nn) > 0.0
	if turned != (xf.basis.determinant() < 0.0):
		for k in range(1, p.size() - 1):
			ix.append_array([i, i + k + 1, i + k])
	else:
		for k in range(1, p.size() - 1):
			ix.append_array([i, i + k, i + k + 1])


func _cap(r: Array, d: Vector3, col: Color, lay: int, sd: int) -> void:
	var w := (r[0] as Vector3).distance_to(r[1])
	var h := (r[1] as Vector3).distance_to(r[2])
	_tri_out(r, d, col, [Vector2(0, 0), Vector2(0, w), Vector2(h, w), Vector2(h, 0)], Vector2(h, w), lay, sd)


## The torn end of a board: teeth across the wider side.
func _splinters(r: Array, d: Vector3, br: float, col: Color, lay: int, sd: int, ln: float) -> void:
	var wide := (r[0] as Vector3).distance_to(r[1]) >= (r[1] as Vector3).distance_to(r[2])
	var q: Array = r if wide else [r[1], r[2], r[3], r[0]]
	var w := (q[0] as Vector3).distance_to(q[1])
	var m3 := clampi(int(w / 0.05) + 1, 2, 4)
	var ts := [0.0]
	for i in range(1, m3):
		ts.append((i + rnd(-0.3, 0.3)) / m3)
	ts.append(1.0)
	var slope := rnd(-0.6, 0.6)
	var e: Array = []
	for i in m3 + 1:
		e.append(maxf(0.004, br * (0.5 + slope * (ts[i] - 0.5) + (0.42 if i % 2 == (0 if slope < 0.0 else 1) else -0.3) * rnd(0.5, 1.0))))
	var up: Vector3 = ((q[3] as Vector3) - q[0]).normalized()
	var inner := col.lightened(0.12)
	for s in 2:            # top and bottom
		var a: Vector3 = q[3] if s == 0 else q[0]
		var b: Vector3 = q[2] if s == 0 else q[1]
		for i in m3:
			var pa := a.lerp(b, ts[i])
			var pb := a.lerp(b, ts[i + 1])
			_tri_out([pa, pa + d * e[i], pb + d * e[i + 1], pb], up if s == 0 else -up, col,
				[Vector2(ln, ts[i] * w), Vector2(ln + e[i], ts[i] * w), Vector2(ln + e[i + 1], ts[i + 1] * w), Vector2(ln, ts[i + 1] * w)], Vector2(-1, w), lay, sd)
	for i in m3:
		var a0: Vector3 = (q[0] as Vector3).lerp(q[1], ts[i]) + d * e[i]
		var a1: Vector3 = (q[0] as Vector3).lerp(q[1], ts[i + 1]) + d * e[i + 1]
		var b0: Vector3 = (q[3] as Vector3).lerp(q[2], ts[i]) + d * e[i]
		var b1: Vector3 = (q[3] as Vector3).lerp(q[2], ts[i + 1]) + d * e[i + 1]
		var nn := (a1 - a0).cross(b0 - a0).normalized()
		if nn.dot(d) < 0.0:
			nn = -nn
		_tri_out([a0, a1, b1, b0], nn, inner, [Vector2(0, 0), Vector2(0, 0.05), Vector2(0.03, 0.05), Vector2(0.03, 0)], Vector2(-1, -1), lay, sd)
	for s in 2:            # the outer sides
		var lo: Vector3 = q[0] if s == 0 else q[1]
		var hi: Vector3 = q[3] if s == 0 else q[2]
		var ee: float = e[0] if s == 0 else e[m3]
		var nn: Vector3 = ((q[0] as Vector3) - q[1]).normalized() * (1.0 if s == 0 else -1.0)
		_tri_out([lo, lo + d * ee, hi + d * ee, hi], nn, col, [Vector2(ln, 0), Vector2(ln + ee, 0), Vector2(ln + ee, 0.03), Vector2(ln, 0.03)], Vector2(-1, -1), lay, sd)


## One loose board from a to b (middle of its ends). side: which way its width lies. br0 / br1 > 0: broken off there,
## with splinters of that length; sag: how far it hangs through in the middle (or is warped, for an upright one).
func plank(a: Vector3, b: Vector3, side: Vector3, w: float, th: float, col: Color, br0 := 0.0, br1 := 0.0, sag := 0.0) -> void:
	var d := (b - a).normalized()
	side = (side - d * side.dot(d)).normalized()
	var up: Vector3 = side.cross(d)
	if up.y < 0.0:
		up = -up
	var n := 1 if absf(sag) < 0.004 else (2 if a.distance_to(b) < 1.6 else 3)
	var by := (Vector3.DOWN if absf(d.y) < 0.8 else up) * sag
	var rings: Array = []
	for i in n + 1:
		var t := float(i) / n
		var o := a.lerp(b, t) + by * sin(t * PI)
		var hw := side * w * 0.5 * (rnd(0.96, 1.04) if age > 0.0 else 1.0)
		rings.append([o - hw - up * th * 0.5, o + hw - up * th * 0.5, o + hw + up * th * 0.5, o - hw + up * th * 0.5])
	beam(rings, tone(col, age) if age > 0.0 else col, br0, br1)


## A field of old boards. o: corner of it, on the visible side; du: along the boards, as long as they are; dw: across
## them, over the whole field; bw: how wide a board is. The boards are th thick and lie behind the plane du x dw.
##   miss, broken, loose   chance of a board to be gone, broken off, hanging or lying askew (by `skew` metres)
##   jut                   how far ends may stand out or fall short;  gap: between two boards
##   back                  a dark sheet behind the gaps (colour; leave out when there is something behind anyway)
##   keep                  the first and the last board are always there
func boards(o: Vector3, du: Vector3, dw: Vector3, th: float, bw: float, col: Color, opt := {}) -> void:
	var ln := du.length()
	var wid := dw.length()
	var u := du / ln
	var w := dw / wid
	var up := u.cross(w).normalized()
	var n := maxi(1, int(roundf(wid / bw)))
	var cut: Array = []
	var sum := 0.0
	for i in n:
		var q := rnd(0.72, 1.28)
		cut.append(q)
		sum += q
	var y := 0.0
	var gap: float = opt.get("gap", 0.012)
	var jut: float = opt.get("jut", 0.02)
	for i in n:
		var bwi: float = cut[i] / sum * wid
		var y0 := y
		y += bwi
		var edge: bool = (i == 0 or i == n - 1) and opt.get("keep", true)
		var cc := tone(col)
		if odds(opt.get("miss", 0.0)) and not edge:
			continue
		var g := gap * rnd(0.3, 1.7)
		var from := rnd(-1.0, 0.6) * jut
		var to := ln + rnd(-0.6, 1.0) * jut
		var br0 := 0.0
		var br1 := 0.0
		if odds(opt.get("broken", 0.0)) and not edge:
			if odds(0.5):
				from = ln * rnd(0.22, 0.62)
				br0 = rnd(0.05, 0.14)
			else:
				to = ln * rnd(0.38, 0.8)
				br1 = rnd(0.05, 0.14)
		var sk := rnd(-1.0, 1.0) * minf(0.006 * ln, 0.012)
		var lift := rnd(-0.25, 1.0) * minf(th * 0.3, 0.008)
		if odds(opt.get("loose", 0.0)):
			sk = opt.get("skew", minf(0.07 * ln, 0.1)) * (1.0 if odds(0.5) else -1.0) * rnd(0.6, 1.2)
			lift = th * rnd(0.6, 1.1)
		var m0 := y0 + bwi * 0.5 - sk * 0.5
		var m1 := y0 + bwi * 0.5 + sk * 0.5
		var hw := maxf(0.01, (bwi - g) * 0.5)
		var rings: Array = []
		for e in 2:
			var t := from if e == 0 else to
			var m4 := o + u * t + w * lerpf(m0, m1, clampf(t / ln, 0.0, 1.0)) + up * (lift if e == 0 else lift * rnd(0.2, 1.0))
			var tilt := up * rnd(-1.0, 1.0) * minf(hw * 0.08, 0.005)
			rings.append([m4 - w * hw - up * th - tilt, m4 + w * hw - up * th + tilt, m4 + w * hw + tilt, m4 - w * hw - tilt])
		beam(rings, cc, br0, br1)
	if opt.has("back"):
		var q0 := o - up * (th + 0.004)
		quad(q0, q0 + du, q0 + du + dw, q0 + dw, opt.back, q0 + du * 0.5 + dw * 0.5 - up)


## A sheet of iron (or canvas): p0..p3 around, pushed out of shape by up to `bend` along its normal, one corner bent up by
## `curl`. Seen from both sides.
func sheet(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, bend := 0.02, curl := 0.0, nu := 2, nv := 2) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var nn := (p1 - p0).cross(p3 - p0).normalized()
	var lu := (p1 - p0).length()
	var lv := (p3 - p0).length()
	var cu_ := _rng.randi() % 4 if _rng else 0
	var g: Array = []
	for j in nv + 1:
		for i in nu + 1:
			var a := float(i) / nu
			var b := float(j) / nv
			var q := p0.lerp(p1, a).lerp(p3.lerp(p2, a), b)
			q += nn * rnd(-1.0, 1.0) * bend
			var ca := a if cu_ % 2 else 1.0 - a
			var cb := b if cu_ > 1 else 1.0 - b
			q += nn * curl * maxf(0.0, ca + cb - 1.2) * 1.25
			g.append(q)
	var mir := xf.basis.determinant() < 0.0
	for s: float in [1.0, -1.0]:
		var i0 := v.size()
		for j in nv + 1:
			for i in nu + 1:
				var k := j * (nu + 1) + i
				var tu: Vector3 = g[j * (nu + 1) + mini(i + 1, nu)] - g[j * (nu + 1) + maxi(i - 1, 0)]
				var tv: Vector3 = g[mini(j + 1, nv) * (nu + 1) + i] - g[maxi(j - 1, 0) * (nu + 1) + i]
				_put(g[k] + nn * s * 0.002, tu.cross(tv).normalized() * s, col, Vector2(lu * i / nu, lv - lv * j / nv), Vector2(lu, lv), lay, sd)
		for j in nv:
			for i in nu:
				var k := i0 + j * (nu + 1) + i
				var t := [k, k + 1, k + nu + 2, k, k + nu + 2, k + nu + 1]
				if (s > 0.0) != mir:
					t = [k, k + nu + 2, k + 1, k, k + nu + 1, k + nu + 2]
				ix.append_array(t)


## One piece of cloth (or bent iron) through a grid of points: rows of points, all rows as long as the first. Smooth, seen
## from both sides. A point that is Vector3.INF is a hole.
func skin(rows: Array, col: Color, both := true) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var nv := rows.size()
	var nu: int = rows[0].size()
	var at := func(i: int, j: int) -> Vector3:
		return rows[clampi(j, 0, nv - 1)][clampi(i, 0, nu - 1)]
	var us: Array = [0.0]
	for i in range(1, nu):
		var d := 0.0
		for j in nv:
			var l: float = (rows[j][i] as Vector3).distance_to(rows[j][i - 1])
			if l < 100.0:
				d = maxf(d, l)
		us.append(us[i - 1] + d)
	var vs: Array = [0.0]
	for j in range(1, nv):
		var d := 0.0
		for i in nu:
			var l: float = (rows[j][i] as Vector3).distance_to(rows[j - 1][i])
			if l < 100.0:
				d = maxf(d, l)
		vs.append(vs[j - 1] + d)
	var size_ := Vector2(us[nu - 1], vs[nv - 1])
	var mir := xf.basis.determinant() < 0.0
	for s: float in [1.0, -1.0] if both else [1.0]:
		var i0 := v.size()
		for j in nv:
			for i in nu:
				var p: Vector3 = rows[j][i]
				if p == Vector3.INF:
					_put(Vector3.ZERO, Vector3.UP, col, Vector2.ZERO, size_, lay, sd)
					continue
				var a: Vector3 = at.call(i + 1, j)
				var b: Vector3 = at.call(i - 1, j)
				var c_: Vector3 = at.call(i, j + 1)
				var d: Vector3 = at.call(i, j - 1)
				var tu := (a if a != Vector3.INF else p) - (b if b != Vector3.INF else p)
				var tv := (c_ if c_ != Vector3.INF else p) - (d if d != Vector3.INF else p)
				var nn := tu.cross(tv).normalized() * s
				_put(p + nn * 0.002, nn, col, Vector2(us[i], size_.y - vs[j]), size_, lay, sd)
		for j in nv - 1:
			for i in nu - 1:
				var q := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
				var k: Array = []
				for e in q:
					if rows[e[1]][e[0]] != Vector3.INF:
						k.append(i0 + e[1] * nu + e[0])
				for t in k.size() - 2:
					if (s > 0.0) != mir:
						ix.append_array([k[0], k[t + 2], k[t + 1]])
					else:
						ix.append_array([k[0], k[t + 1], k[t + 2]])


## Closes a ring of points toward one point: the tip of a stake, the torn top of a trunk (apex below the ring).
func fan(ring: Array, apex: Vector3, col: Color) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var cnt := ring.size()
	var mid := Vector3.ZERO
	for q: Vector3 in ring:
		mid += q
	mid /= cnt
	var mir := xf.basis.determinant() < 0.0
	var per := 0.0
	for k in cnt:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % cnt]
		var nn := (b - a).cross(apex - a).normalized()
		var w := a.distance_to(b)
		var l := apex.distance_to((a + b) * 0.5)
		var i := v.size()
		for q in [[a, Vector2(0, per)], [b, Vector2(0, per + w)], [apex, Vector2(l, per + w * 0.5)]]:
			var out_ := ((q[0] as Vector3) - mid) if q[0] != apex else Vector3.ZERO
			_put(q[0], (nn * 2.0 + out_.normalized()).normalized() if nn.dot(out_) >= -0.01 else nn, col, q[1], Vector2(-1, -1), lay, sd)
		per += w
		if mir:
			ix.append_array([i, i + 1, i + 2])
		else:
			ix.append_array([i, i + 2, i + 1])


## Turns of rope around two crossing poles. d1, d2: the ways they run, r: how far out the rope lies.
func lash(p: Vector3, d1: Vector3, d2: Vector3, r: float, col: Color) -> void:
	var keep_ := age
	age = 0.0
	d1 = d1.normalized()
	d2 = d2.normalized()
	for s in [-1.0, 1.0]:
		var ax: Vector3 = (d1 + d2 * s).normalized()
		tube(p - ax * r * 0.5, p + ax * r * 0.5, r * 1.12, r * 1.12, tone(col, 0.6), 7, Color(0, 0, 0, 0), false)
	age = keep_


## Pushes in everything built since vertex `from` that lies near p: a dent of the radius r, deep along `dir`.
func dent(from: int, p: Vector3, r: float, dir: Vector3) -> void:
	p = xf * p
	dir = xf.basis * dir
	var deep := dir.length()
	if deep < 0.0001:
		return
	var u := dir / deep
	for i in range(from, v.size()):
		var d := v[i] - p
		var k := exp(-d.length_squared() / (r * r))
		if k < 0.02 or n[i].dot(u) > 0.5:
			continue
		v[i] += dir * k
		var side := d - u * d.dot(u)
		n[i] = (n[i] - side * (2.0 * deep * k / (r * r)) * 1.3).normalized()


## Moves everything built since vertex `from`: f takes a point and gives it back where it has gone to.
func warp(from: int, f: Callable) -> void:
	for i in range(from, v.size()):
		v[i] = f.call(v[i])


## Ragged flat patch on a surface that looks along nn: a hole, a stain, a lump of moss. r: half its width and height.
## The shader eats its edge away (alpha of the rim), so it does not need many corners.
func splat(p: Vector3, nn: Vector3, r: Vector2, col: Color, seg := 7) -> void:
	nn = nn.normalized()
	var side := (Vector3.UP.cross(nn) if absf(nn.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := nn.cross(side)
	var lay := _layer(col)
	var sd := _next_seed()
	var i0 := v.size()
	var faint := Color(col, 0.957) if col.a > 0.99 else col
	_put(p, nn, col, Vector2.ZERO, Vector2(-1, -1), lay, sd)
	for k in seg:
		var a := TAU * (k + rnd(-0.2, 0.2)) / seg
		var q := Vector2(cos(a) * r.x, sin(a) * r.y) * rnd(0.95, 1.4)
		_put(p + side * q.x + up * q.y, nn, faint, q, Vector2(-1, -1), lay, sd)
	var mir := xf.basis.determinant() < 0.0
	for k in seg:
		var a := i0 + 1 + k
		var b := i0 + 1 + (k + 1) % seg
		ix.append_array([i0, a, b] if mir else [i0, b, a])


## Old paint on a wall or a road block: the four corners around, worn off from the rim inward; hold 0 .. 1: how much of it is left.
func daub(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, hold := 0.5) -> void:
	var nn := (p1 - p0).cross(p3 - p0).normalized()
	var lay := _layer(col)
	var sd := _next_seed()
	var i0 := v.size()
	var lu := (p1 - p0).length()
	var lv := (p3 - p0).length()
	var rim := Color(col, 0.957 + 0.038 * hold)
	_put((p0 + p1 + p2 + p3) * 0.25, nn, Color(col, 0.957 + 0.038 * minf(1.0, hold + 0.35)), Vector2(lu, lv) * 0.5, Vector2(-1, -1), lay, sd)
	for q in [[p0, Vector2(0, lv)], [p1, Vector2(lu, lv)], [p2, Vector2(lu, 0)], [p3, Vector2.ZERO]]:
		_put(q[0], nn, rim, q[1], Vector2(-1, -1), lay, sd)
	var mir := xf.basis.determinant() < 0.0
	for k in 4:
		ix.append_array([i0, i0 + 1 + k, i0 + 1 + (k + 1) % 4] if mir else [i0, i0 + 1 + (k + 1) % 4, i0 + 1 + k])


## Stalks sticking out of something: thin blades from p in the half space of nn, spread over `area` (half sizes).
func blades(p: Vector3, nn: Vector3, area: Vector3, cnt: int, ln: float, w: float, col: Color) -> void:
	var lay := _layer(col)
	for i in cnt:
		var o := p + Vector3(rnd(-1.0, 1.0) * area.x, rnd(-1.0, 1.0) * area.y, rnd(-1.0, 1.0) * area.z)
		var d := (nn + Vector3(rnd(-0.9, 0.9), rnd(-0.6, 0.6), rnd(-0.9, 0.9))).normalized() * ln * rnd(0.5, 1.3)
		var s := d.cross(Vector3(rnd(-1.0, 1.0), rnd(-1.0, 1.0), rnd(-1.0, 1.0))).normalized() * w * 0.5
		var sd := _next_seed()
		var cc := tone(col, 0.7)
		var face := d.cross(s).normalized()
		for q: float in [1.0, -1.0]:
			var i0 := v.size()
			_put(o - s, face * q, cc, Vector2(0, 0), Vector2(-1, -1), lay, sd)
			_put(o + s, face * q, cc, Vector2(0, w), Vector2(-1, -1), lay, sd)
			_put(o + d, face * q, cc, Vector2(ln, w * 0.5), Vector2(-1, -1), lay, sd)
			ix.append_array([i0, i0 + 1, i0 + 2] if (q > 0.0) != (xf.basis.determinant() < 0.0) else [i0, i0 + 2, i0 + 1])


## The whole thing (since vertex `from`) leans: the foot stays, what is higher goes along lean (metres per metre), and
## twists by `twist` radians per metre.
func settle(lean: Vector2, twist := 0.0, from := 0) -> void:
	for i in range(from, v.size()):
		var p := v[i]
		var bs := Basis(Vector3.UP, twist * p.y)
		v[i] = bs * p + Vector3(lean.x * p.y, 0.0, lean.y * p.y)
		n[i] = (bs * n[i] - Vector3(0.0, lean.x * n[i].x + lean.y * n[i].z, 0.0)).normalized()


## x, z: centre; y: underside
func box(x: float, y: float, z: float, w: float, h: float, d: float, col: Color, bv := -1.0) -> void:
	tbox(x, y, z, w, h, d, w, d, col, 0.0, 0.0, bv)


## Box with a smaller (or larger) top.
func tbox(x: float, y: float, z: float, w: float, h: float, d: float, tw: float, td: float, col: Color, sx := 0.0, sz := 0.0, bv := -1.0) -> void:
	var a := w * 0.5
	var e := d * 0.5
	var ta := tw * 0.5
	var te := td * 0.5
	hexa([Vector3(x - a, y, z - e), Vector3(x + a, y, z - e), Vector3(x + a, y, z + e), Vector3(x - a, y, z + e),
		Vector3(x - ta + sx, y + h, z - te + sz), Vector3(x + ta + sx, y + h, z - te + sz), Vector3(x + ta + sx, y + h, z + te + sz), Vector3(x - ta + sx, y + h, z + te + sz)], col, bv)


## Box turned around its vertical axis.
func rbox(x: float, y: float, z: float, w: float, h: float, d: float, ang: float, col: Color, bv := -1.0) -> void:
	var r := Vector3(cos(ang), 0, -sin(ang)) * w * 0.5
	var f := Vector3(sin(ang), 0, cos(ang)) * d * 0.5
	var o := Vector3(x, y, z)
	var u := Vector3(0, h, 0)
	hexa([o - r - f, o + r - f, o + r + f, o - r + f, o - r - f + u, o + r - f + u, o + r + f + u, o - r + f + u], col, bv)


## Box centred on its origin with any orientation.
func obox(at_: Vector3, size: Vector3, rot: Vector3, col: Color, bv := -1.0) -> void:
	var bs := Basis.from_euler(rot)
	var x := bs.x * size.x * 0.5
	var y := bs.y * size.y * 0.5
	var z := bs.z * size.z * 0.5
	hexa([at_ - x - y - z, at_ + x - y - z, at_ + x - y + z, at_ - x - y + z, at_ - x + y - z, at_ + x + y - z, at_ + x + y + z, at_ - x + y + z], col, bv)


## Square bar between two points.
func rod(a: Vector3, b: Vector3, th: float, col: Color, th2 := -1.0) -> void:
	var d := (b - a).normalized()
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var r := d.cross(up).normalized() * th * 0.5
	var u := r.cross(d).normalized() * (th if th2 < 0.0 else th2) * 0.5
	hexa([a - r - u, a + r - u, a + r + u, a - r + u, b - r - u, b + r - u, b + r + u, b - r + u], col, minf(bevel, th * 0.22))


func _frame(d: Vector3) -> Array:
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var r := d.cross(up).normalized()
	return [r, r.cross(d).normalized()]


func _strip(i0: int, i1: int, cnt: int, flip: bool) -> void:
	for k in cnt:
		if flip:
			ix.append_array([i0 + k, i0 + k + 1, i1 + k + 1, i0 + k, i1 + k + 1, i1 + k])
		else:
			ix.append_array([i0 + k, i1 + k + 1, i0 + k + 1, i0 + k, i1 + k, i1 + k + 1])


## Round bar between two points (r0 at a, r1 at b) with bevelled ends. cap: colour of the ends.
func tube(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, seg := 8, cap := Color(0, 0, 0, 0), ends := true) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var ln := (b - a).length()
	if ln < 0.0001:
		return
	var d := (b - a) / ln
	var fr := _frame(d)
	var rr := maxf(r0, r1)
	seg = maxi(seg, clampi(int(7.0 + rr * 46.0), 7, 26))
	var bv := minf(bevel, minf(rr * 0.3, ln * 0.25))
	if bv < 0.003 or not ends:
		bv = 0.0
	var long_u: bool = lay in GRAINED
	var slope := (r0 - r1) / ln
	var rows := [[a, r0, 0.0], [b, r1, ln]]
	if bv > 0.0:
		rows = [[a + d * minf(bv, ln * 0.4), r0, bv], [b - d * minf(bv, ln * 0.4), r1, ln - bv]]
	if age > 0.0 and rr > 0.008:
		var woody := long_u or lay == BARK
		if woody:
			col = tone(col, age)
		if (woody and ln > 0.45) or (lay in SHEET and ln > 0.6 and ln < 4.0 and ln / rr > 26.0 and odds(0.4)):
			# poles are never straight nor of one thickness, pipes have been driven against
			var m3 := 1 if ln < 1.4 or not woody else 2
			var off: Vector3 = (fr[0] * rnd(-1.0, 1.0) + fr[1] * rnd(-1.0, 1.0)) * minf(0.016 * ln, 0.03 if woody else 0.045) * age
			for i in m3:
				var t := (i + rnd(0.75, 1.25)) / (m3 + 1.0)
				rows.insert(1 + i, [a.lerp(b, t) + off * rnd(0.5, 1.2), lerpf(r0, r1, t) * (rnd(0.92, 1.1) if woody else 1.0), ln * t])
	var i0 := v.size()
	for q in rows:
		for k in seg + 1:
			var an := TAU * k / seg
			var e: Vector3 = fr[0] * cos(an) + fr[1] * sin(an)
			var per := an * rr
			_put(q[0] + e * q[1], (e + d * slope).normalized(), col, Vector2(q[2], per) if long_u else Vector2(per, ln - q[2]),
				Vector2(ln, -1.0) if long_u else Vector2(-1.0, ln), lay, sd)
	var mir := xf.basis.determinant() < 0.0
	for i in rows.size() - 1:
		_strip(i0 + i * (seg + 1), i0 + (i + 1) * (seg + 1), seg, not mir)
	var i9 := i0 + (rows.size() - 1) * (seg + 1)
	if not ends:
		return
	var cc := cap if cap.a > 0.0 else col
	var lay2 := _layer(cc) if cap.a > 0.0 else lay
	for s in 2:
		var r := r0 if s == 0 else r1
		if r < 0.002:
			continue
		var o := a if s == 0 else b
		var nn := -d if s == 0 else d
		var i1 := v.size()
		for k in seg + 1:
			var an := TAU * k / seg
			var e: Vector3 = fr[0] * cos(an) + fr[1] * sin(an)
			_put(o + e * maxf(r - bv, 0.001), nn, cc, Vector2(cos(an), sin(an)) * r + Vector2(0.37, 0.21), Vector2(-1, -1), lay2, sd)
		for k in range(1, seg - 1):
			if (s == 1) != mir:
				ix.append_array([i1, i1 + k, i1 + k + 1])
			else:
				ix.append_array([i1, i1 + k + 1, i1 + k])
		if bv > 0.0:
			if s == 0:
				_strip(i1, i0, seg, not mir)
			else:
				_strip(i9, i1, seg, not mir)


## Upright cylinder (or cone).
func cyl(x: float, y: float, z: float, r0: float, r1: float, h: float, col: Color, seg := 8, cap := Color(0, 0, 0, 0)) -> void:
	tube(Vector3(x, y, z), Vector3(x, y + h, z), r0, r1, col, seg, cap)


func ball(x: float, y: float, z: float, r: float, col: Color, sy := 1.0, sz := 1.0) -> void:
	ellipsoid(Vector3(x, y, z), Vector3(r, r * sy, r * sz), col)


## Ellipsoid; from / to cut it (0 bottom .. 1 top), so .5..1 is a dome.
func ellipsoid(o: Vector3, r: Vector3, col: Color, from := 0.0, to := 1.0, bs := Basis.IDENTITY) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var rr := maxf(r.x, maxf(r.y, r.z))
	var seg := clampi(int(8.0 + rr * 34.0), 8, 26)
	var rings := maxi(3, int(seg * 0.5 * (to - from)))
	var i0 := v.size()
	for i in rings + 1:
		var t := lerpf(from, to, float(i) / rings) * PI - PI * 0.5
		for k in seg + 1:
			var an := TAU * k / seg
			var e := Vector3(cos(t) * cos(an), sin(t), -cos(t) * sin(an))
			_put(o + bs * (e * r), bs * (e / r).normalized(), col, Vector2(an * rr, -t * rr), Vector2(-1, -1), lay, sd)
	var mir := xf.basis.determinant() < 0.0
	for i in rings:
		_strip(i0 + i * (seg + 1), i0 + (i + 1) * (seg + 1), seg, mir)


## Turned solid around the y axis through o: pts are (radius, height) from the bottom up. Corners sharper than ~35
## degrees stay sharp.
func lathe(o: Vector3, pts: Array, col: Color, seg := 0, bs := Basis.IDENTITY) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var rr := 0.0
	for p in pts:
		rr = maxf(rr, p.x)
	if seg <= 0:
		seg = clampi(int(9.0 + rr * 44.0), 9, 28)
	var mir := xf.basis.determinant() < 0.0
	var first := v.size()
	var ln := 0.0
	var tan_: Array = []
	for i in pts.size() - 1:
		tan_.append(((pts[i + 1] as Vector2) - pts[i]).normalized())
	for i in pts.size() - 1:
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[i + 1]
		var t: Vector2 = tan_[i]
		var t0 := t
		var t1 := t
		if i > 0 and t.dot(tan_[i - 1]) > 0.8:
			t0 = (t + tan_[i - 1]).normalized()
		if i < pts.size() - 2 and t.dot(tan_[i + 1]) > 0.8:
			t1 = (t + tan_[i + 1]).normalized()
		var sl := p.distance_to(q)
		# a band between two sharp corners has worn rims; elsewhere the picture runs on
		var rims: bool = sl > 0.05 and (i == 0 or t.dot(tan_[i - 1]) <= 0.8) and (i == pts.size() - 2 or t.dot(tan_[i + 1]) <= 0.8)
		var i0 := v.size()
		for e in [[p, t0, sl if rims else -ln], [q, t1, 0.0 if rims else -ln - sl]]:
			for k in seg + 1:
				var an := TAU * k / seg
				var d := Vector3(cos(an), 0, -sin(an))
				var nn: Vector3 = d * e[1].y - Vector3.UP * e[1].x
				_put(o + bs * (d * e[0].x + Vector3(0, e[0].y, 0)), bs * nn, col, Vector2(an * rr, e[2]), Vector2(-1, sl if rims else -1.0), lay, sd)
		_strip(i0, i0 + seg + 1, seg, mir)
		ln += sl
	if age > 0.0 and lay in SHEET and rr > 0.16:
		var hi: float = (pts[pts.size() - 1] as Vector2).y
		for i in 1 + int(age * 1.6):
			var an := rnd(0.0, TAU)
			var out_ := bs * Vector3(cos(an), 0, -sin(an))
			dent(first, o + out_ * rr + bs * Vector3(0, hi * rnd(0.15, 0.85), 0), minf(rr * rnd(0.45, 0.8), 0.5), -out_ * minf(rr * rnd(0.07, 0.16), 0.12) * age)


## Smooth skin over a row of closed rings: arrays of points with the same count, counter-clockwise seen from the far end
## (from above for rings that go up; flip: clockwise).
func loft(rings: Array, col: Color, capped := true, flip := false, cols: Array = []) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var cnt: int = rings[0].size()
	var i0 := v.size()
	var rows := rings.size()
	var mir := (xf.basis.determinant() < 0.0) != flip
	var nor := PackedVector3Array()
	nor.resize(rows * cnt)
	for i in rows - 1:
		for k in cnt:
			var j := (k + 1) % cnt
			var nn: Vector3 = ((rings[i][j] as Vector3) - rings[i][k]).cross((rings[i + 1][k] as Vector3) - rings[i][k])
			for id in [i * cnt + k, i * cnt + j, (i + 1) * cnt + k, (i + 1) * cnt + j]:
				nor[id] += nn
	var turned: bool = age > 0.0 and lay in GRAINED and not across      # the grain of a trunk runs along it
	var ln := 0.0
	for i in rows:
		if i > 0:
			ln += ((rings[i][0] as Vector3) - rings[i - 1][0]).length()
		var per := 0.0
		for k in cnt + 1:
			if k > 0:
				per += ((rings[i][k % cnt] as Vector3) - rings[i][k - 1]).length()
			var nv := nor[i * cnt + k % cnt].normalized()
			_put(rings[i][k % cnt], -nv if flip else nv, col if cols.is_empty() else cols[k % cnt], Vector2(-ln, per) if turned else Vector2(per, -ln), Vector2(-1, -1), lay, sd)
	for i in rows - 1:
		_strip(i0 + i * (cnt + 1), i0 + (i + 1) * (cnt + 1), cnt, mir)
	if capped:
		for s in 2:
			var r: Array = Array(rings[0] if s == 0 else rings[rows - 1])
			var mid := Vector3.ZERO
			for q in r:
				mid += q
			mid /= cnt
			var nn := Vector3.ZERO
			for k in cnt:
				nn += ((r[k] as Vector3) - mid).cross((r[(k + 1) % cnt] as Vector3) - mid)
			nn = nn.normalized() * (-1.0 if s == 0 else 1.0) * (-1.0 if flip else 1.0)
			var i1 := v.size()
			var uu := (nn.cross(Vector3.UP) if absf(nn.y) < 0.9 else Vector3.RIGHT).normalized()
			var vv := nn.cross(uu)
			_put(mid, nn, col, Vector2(0.2, 0.2), Vector2(-1, -1), lay, sd)
			for k in cnt + 1:
				var q: Vector3 = r[k % cnt]
				_put(q, nn, col, Vector2(0.2 + (q - mid).dot(uu), 0.2 + (q - mid).dot(vv)), Vector2(-1, -1), lay, sd)
			for k in cnt:
				if (s == 0) != mir:
					ix.append_array([i1, i1 + 1 + k, i1 + 2 + k])
				else:
					ix.append_array([i1, i1 + 2 + k, i1 + 1 + k])


## Pipe or cable along a row of points.
func pipe(pts: Array, r: float, col: Color, seg := 7) -> void:
	var rings: Array = []
	var last := Vector3.ZERO
	for i in pts.size():
		var d: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - pts[maxi(i - 1, 0)]).normalized()
		var side := last if i > 0 else (d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)).normalized()
		side = (side - d * side.dot(d)).normalized()
		last = side
		var u := d.cross(side)
		var ring: Array = []
		for k in seg:
			var an := TAU * k / seg
			ring.append((pts[i] as Vector3) + (side * cos(an) + u * sin(an)) * r)
		rings.append(ring)
	loft(rings, col)


## Hanging or lying cable between two points: sag > 0 hangs, 0 lies.
func cable(a: Vector3, b: Vector3, sag: float, r: float, col: Color, steps := 8) -> void:
	var pts: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(a.lerp(b, t) - Vector3(0, sin(t * PI) * sag, 0))
	pipe(pts, r, col, 5)


## Flat four-cornered sheet seen from both sides.
func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, mid := Vector3.INF) -> void:
	var lay := _layer(col)
	var sd := _next_seed()
	var cr := (p1 - p0).cross(p2 - p0)
	if cr.length_squared() < 1e-12:
		cr = (p2 - p0).cross(p3 - p0)
	var nn := cr.normalized()
	var sides := [1.0, -1.0]
	if mid != Vector3.INF:
		sides = [1.0 if nn.dot((p0 + p1 + p2 + p3) * 0.25 - mid) >= 0.0 else -1.0]
	var lu := maxf((p1 - p0).length(), (p2 - p3).length())
	var lv := maxf((p3 - p0).length(), (p2 - p1).length())
	var mir := xf.basis.determinant() < 0.0
	for s: float in sides:
		var i := v.size()
		var t := [Vector2(0, lv), Vector2(lu, lv), Vector2(lu, 0), Vector2(0, 0)]
		var q := [p0, p1, p2, p3]
		for k in 4:
			_put(q[k], nn * s, col, t[k], Vector2(lu, lv), lay, sd)
		if (s > 0.0) != mir:
			ix.append_array([i, i + 2, i + 1, i, i + 3, i + 2])
		else:
			ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


## Roof or tent: ridge along X (or along Z).
func gable(x: float, y: float, z: float, w: float, h: float, d: float, col: Color, along_x := true, ends := Color(0, 0, 0, 0)) -> void:
	var a := w * 0.5
	var e := d * 0.5
	var mid := Vector3(x, y + h * 0.35, z)
	var cc := ends if ends.a > 0.0 else col
	if along_x:
		var r0 := Vector3(x - a, y + h, z)
		var r1 := Vector3(x + a, y + h, z)
		for s in [-1.0, 1.0]:
			quad(Vector3(x - a, y, z + e * s), Vector3(x + a, y, z + e * s), r1, r0, col, mid)
		quad(Vector3(x - a, y, z - e), Vector3(x - a, y, z + e), r0, r0, cc, mid)
		quad(Vector3(x + a, y, z - e), Vector3(x + a, y, z + e), r1, r1, cc, mid)
	else:
		var r0 := Vector3(x, y + h, z - e)
		var r1 := Vector3(x, y + h, z + e)
		for s in [-1.0, 1.0]:
			quad(Vector3(x + a * s, y, z - e), Vector3(x + a * s, y, z + e), r1, r0, col, mid)
		quad(Vector3(x - a, y, z - e), Vector3(x + a, y, z - e), r0, r0, cc, mid)
		quad(Vector3(x - a, y, z + e), Vector3(x + a, y, z + e), r1, r1, cc, mid)


## Turn everything built since vertex `from` around the vertical axis through (x, z).
func turn(from: int, ang: float, x := 0.0, z := 0.0) -> void:
	var bs := Basis(Vector3.UP, ang)
	var o := Vector3(x, 0, z)
	for i in range(from, v.size()):
		v[i] = bs * (v[i] - o) + o
		n[i] = bs * n[i]


## Everything another builder has made, moved.
func add(o: MB, t := Transform3D.IDENTITY) -> void:
	var i0 := v.size()
	var tt := xf * t
	for i in o.v.size():
		v.append(tt * o.v[i])
		n.append((tt.basis * o.n[i]).normalized())
	c.append_array(o.c)
	uv.append_array(o.uv)
	uv2.append_array(o.uv2)
	cu.append_array(o.cu)
	for i in o.ix:
		ix.append(i + i0)


func arrays() -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = cu
	arr[Mesh.ARRAY_INDEX] = ix
	return arr


func commit(into: ArrayMesh = null, material: Material = null) -> ArrayMesh:
	var am := into if into else ArrayMesh.new()
	if v.is_empty():
		return am
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays(), [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	if material:
		am.surface_set_material(am.get_surface_count() - 1, material)
	return am
