class_name Hero3D
extends RefCounted
## The player's own figure. Nobody else in the game wears it: sculpted and painted by tools/gen_hero.py, put together here
## from layers (body or protective suit, chest rig or armour, pack) and hung on the skeleton of Rig3D. Coat tails, mantle,
## scarf and what dangles from the pack have bones of their own, moved by a small simulation (step()).

const P := preload("res://scripts/view3d/people3d.gd")
const FILE := "res://assets/hero/hero.res"

# ---- bones after those of People3D, as in tools/gen_hero.py
const SKIRT_C := 6                 # columns in each half of the coat tails
const SKIRT_R := 3
const MANTLE_C := 12               # columns all round, 0 left, 3 back, 6 right, 9 front
const MANTLE_R := 2
const SCARF_N := 6                 # links of each of the two long ends trailing behind
const SCARF_I := B_SCARF - B_SKIRT
const HANG := 3                    # mug and lantern of the big pack, lantern of the small one
const B_SKIRT := 17
const B_MANTLE := B_SKIRT + 2 * SKIRT_C * SKIRT_R
const B_SCARF := B_MANTLE + MANTLE_C * MANTLE_R
const B_HANG := B_SCARF + 2 * SCARF_N
const BONES := B_HANG + HANG

const LINE := 0.026                # ink line, m, seen from as far as in the game

static var _data: Resource
static var _meshes := {}
static var _mats := {}
static var _rim := Vector3.ZERO


# ------------------------------------------------------------------ what it is made of
static func data() -> Resource:
	if _data == null:
		_data = load(FILE)
	return _data


## line: width of the ink line (m), fill: light of its own.
static func material(line := LINE, fill := 0.3) -> ShaderMaterial:
	var key := "%f %f" % [line, fill]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hd/hero.gdshader")
	m.set_shader_parameter("hero_a", load("res://assets/tex/hero_a.png"))
	m.set_shader_parameter("hero_n", load("res://assets/tex/hero_n.png"))
	m.set_shader_parameter("noise_tex", Mats.tex("noise"))
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("rim", _rim if fill > 0.0 else Vector3.ZERO)
	var l := ShaderMaterial.new()
	l.shader = load("res://shaders/hd/hero_line.gdshader")
	l.set_shader_parameter("width", line)
	m.next_pass = l
	_mats[key] = m
	return m


## The light behind people, as strong as the picture needs it (Mats.rim).
static func rim(v: Vector3) -> void:
	_rim = v
	for m: ShaderMaterial in _mats.values():
		if m.get_shader_parameter("fill") > 0.0:
			m.set_shader_parameter("rim", v)


## The layers for what he wears: opt as from View3D.wear_of (armor: id of the armour, pack: "", small, big).
static func layers(opt: Dictionary) -> PackedStringArray:
	var ar: String = opt.get("armor", "")
	return PackedStringArray(["haz" if ar == "suit_haz" else "coat", "core", ar if ar.begins_with("vest_") else "rig",
			{"small": "pack1", "big": "pack2"}.get(opt.get("pack", "big"), "pack0")])


## One surface for everything he wears.
static func mesh(opt: Dictionary) -> ArrayMesh:
	var ls := layers(opt)
	var key := "|".join(ls)
	if _meshes.has(key):
		return _meshes[key]
	var parts: Dictionary = data().get_meta("parts")
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	for l in ls:
		if not parts.has(l):
			continue
		var q: Array = parts[l]
		if a[Mesh.ARRAY_VERTEX] == null:
			for k in Mesh.ARRAY_MAX:
				if q[k] != null:
					a[k] = q[k].duplicate()
			continue
		var off: int = a[Mesh.ARRAY_VERTEX].size()
		for k in Mesh.ARRAY_MAX:
			if q[k] == null:
				continue
			if k == Mesh.ARRAY_INDEX:
				var ix: PackedInt32Array = q[k].duplicate()
				for i in ix.size():
					ix[i] += off
				a[k].append_array(ix)
			else:
				a[k].append_array(q[k])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_meshes[key] = m
	return m


static func add_bones(sk: Skeleton3D) -> void:
	var nodes: Dictionary = data().get_meta("nodes")
	for b in range(B_SKIRT, BONES):
		var i := sk.add_bone("h%d" % b)
		var r := Transform3D(Basis.IDENTITY, nodes.get(b, Vector3(0, 1, 0)))
		sk.set_bone_rest(i, r)
		sk.set_bone_pose(i, r)


# ================================================================== cloth
# Every column hangs on an anchor of the hips or the chest. A knot is pulled to where the sewn cloth has it when he
# stands (that is gravity: the further down, the softer), braked by the air, never further from the knot above than the
# cloth is long, kept apart from its neighbours and out of the legs, the arms and the chest. All of it is stable for any
# length of a frame.

const N := BONES - B_SKIRT
const WIND := 0.55                 # m/s of breeze at most

var rig: Rig3D
var sk: Skeleton3D
var fresh := true

var x := PackedVector3Array()      # where the knots are (world)
var v := PackedVector3Array()
var base := PackedInt32Array()     # bone each hangs on
var par := PackedInt32Array()      # the knot above, -1: the anchor of its column
var col := PackedInt32Array()      # its column
var loc := PackedVector3Array()    # its place against the joint of that bone
var dep := PackedVector3Array()    # against the anchor of its column
var len_ := PackedFloat32Array()   # cloth to the knot above
var pull := PackedFloat32Array()   # 1/s2
var calm := PackedFloat32Array()   # 1/s
var air := PackedFloat32Array()    # 1/m
var fix: Array = []                # Basis: undoes the direction the cloth has when he stands
var down := PackedInt32Array()     # the knot below, -1 none
var sid_a := PackedInt32Array()    # neighbours along the hem: direction from a to b
var sid_b := PackedInt32Array()
var col_base := PackedInt32Array()
var col_loc := PackedVector3Array()
var ties: Array = []               # [a, b, least, most]
var hold := PackedByteArray()      # what keeps a knot: 0 nothing, 1 it lies fast on the body, 2 it is under shoulder armour
# over the shoulders the mantle goes with the upper arm: how much of it, which one, its place against chest and arm
var arm_w := PackedFloat32Array()
var arm_b := PackedInt32Array()
var arm_c := PackedVector3Array()
var arm_a := PackedVector3Array()
var t := 0.0
var last := Vector3.ZERO
# Scarf wake flow eases in and out slowly, and remembers the last travel direction, so
# stopping does not snap the streamed tails back around his shoulders.
var scarf_flow := 0.0
var scarf_dir := Vector3(0.0, 0.0, 1.0)


func _init(r: Rig3D) -> void:
	rig = r
	sk = r.sk
	var nodes: Dictionary = data().get_meta("nodes")
	x.resize(N)
	v.resize(N)
	var chain := func(first: int, rows: int, bone: int, stiff: float, damp: float, drag: float) -> void:
		var top: Vector3 = nodes.get(1000 + first, Vector3(0, 1, 0))
		var c := col_base.size()
		col_base.append(bone)
		col_loc.append(top - rig.rest[bone])
		var above := top
		for k in rows:
			var p: Vector3 = nodes.get(first + k, top + Vector3(0, -0.1 * (k + 1), 0))
			base.append(bone)
			par.append(-1 if k == 0 else first + k - 1 - B_SKIRT)
			down.append(first + k + 1 - B_SKIRT if k < rows - 1 else -1)
			col.append(c)
			loc.append(p - rig.rest[bone])
			dep.append(p - top)
			len_.append(p.distance_to(above) * 1.03)
			pull.append(9.8 / maxf(top.distance_to(p), 0.08) * stiff)
			calm.append(damp)
			air.append(drag)
			above = p
	for s in 2:
		for c in SKIRT_C:
			chain.call(B_SKIRT + (s * SKIRT_C + c) * SKIRT_R, SKIRT_R, P.HIPS, 1.5, 3.2, 0.34)
	for c in MANTLE_C:
		chain.call(B_MANTLE + c * MANTLE_R, MANTLE_R, P.CHEST, 2.6, 6.0, 0.30)
	for e in 2:
		chain.call(B_SCARF + e * SCARF_N, SCARF_N, P.CHEST, 2.2, 80.0, 0.02)
	sid_a.resize(N)
	sid_b.resize(N)
	sid_a.fill(-1)
	sid_b.fill(-1)
	for s in 2:
		for c in SKIRT_C:
			for k in SKIRT_R:
				var i := (s * SKIRT_C + c) * SKIRT_R + k
				sid_a[i] = i - SKIRT_R if c > 0 else i
				sid_b[i] = i + SKIRT_R if c < SKIRT_C - 1 else i
				if c < SKIRT_C - 1:
					_tie(i, i + SKIRT_R, 0.45, 1.18)
	var m0 := B_MANTLE - B_SKIRT
	for c in MANTLE_C:
		for k in MANTLE_R:
			var i := m0 + c * MANTLE_R + k
			sid_a[i] = m0 + ((c + MANTLE_C - 1) % MANTLE_C) * MANTLE_R + k
			sid_b[i] = m0 + ((c + 1) % MANTLE_C) * MANTLE_R + k
			if c != 9:                                     # open in front
				_tie(i, sid_b[i], 0.5, 1.3)
	for i in col.size():
		fix.append(_frame_of(i, true).transposed())
	for a: Variant in [arm_w, arm_b, arm_c, arm_a, hold]:
		a.resize(col.size())
	for i in col.size():
		if nodes.has(3000 + B_SKIRT + i):
			var w: Vector3 = nodes[3000 + B_SKIRT + i]
			arm_w[i] = w.x
			arm_b[i] = int(w.y)
			arm_c[i] = (nodes[2000 + B_SKIRT + i] as Vector3) - rig.rest[P.CHEST]
			arm_a[i] = (nodes[2000 + B_SKIRT + i] as Vector3) - rig.rest[arm_b[i]]
			len_[i] *= 1.15
	dress({})
	# lanterns and mug: pendulums on their hooks
	for h in HANG:
		var i := B_HANG + h - B_SKIRT
		base.append(P.CHEST)
		loc.append((nodes.get(B_HANG + h, Vector3(0, 1, 0)) as Vector3) - rig.rest[P.CHEST])


## Straps, armour and pack hold the mantle down; opt as for mesh().
func dress(opt: Dictionary) -> void:
	var ar: String = opt.get("armor", "")
	var vest := ar.begins_with("vest_")
	var pack: bool = opt.get("pack", "big") != ""
	hold.fill(0)
	for c in MANTLE_C:
		var i := B_MANTLE - B_SKIRT + c * MANTLE_R
		var behind := c >= 2 and c <= 4
		var ahead := c >= 8 and c <= 10
		if behind or ahead:
			hold[i] = 1
		elif ar == "vest_heavy" or ar == "vest_plate":
			hold[i] = 2
		if (behind and (pack or vest)) or (ahead and vest):
			hold[i + 1] = 1


func _tie(a: int, b: int, least: float, most: float) -> void:
	var l := (loc[a] + rig.rest[base[a]]).distance_to(loc[b] + rig.rest[base[b]])
	ties.append([a, b, l * least, l * most])


## How the cloth lies at knot i: y up along it, x along the hem. In the rest pose, or from _s (places in the skeleton).
var _s := PackedVector3Array()
var _tops := PackedVector3Array()


func _frame_of(i: int, at_rest: bool) -> Basis:
	var here: Vector3
	var up: Vector3
	var lo: Vector3
	var a: Vector3
	var b: Vector3
	if at_rest:
		var o := rig.rest[base[i]]
		here = loc[i] + o
		up = loc[par[i]] + o if par[i] >= 0 else col_loc[col[i]] + o
		lo = loc[down[i]] + o if down[i] >= 0 else here
		a = loc[sid_a[i]] + o if sid_a[i] >= 0 else Vector3.ZERO
		b = loc[sid_b[i]] + o if sid_b[i] >= 0 else Vector3.RIGHT
	else:
		here = _s[i]
		up = _s[par[i]] if par[i] >= 0 else _tops[col[i]]
		lo = _s[down[i]] if down[i] >= 0 else here
		if sid_a[i] >= 0:
			a = _s[sid_a[i]]
			b = _s[sid_b[i]]
		else:
			a = Vector3.ZERO
			b = _cx
	var y := (up - lo).normalized()
	var sx := b - a
	sx = (sx - y * sx.dot(y)).normalized()
	return Basis(sx, y, sx.cross(y))


var _cx := Vector3.RIGHT           # the chest's left, in the skeleton


## After the body has been posed for this frame.
func step(dt: float) -> void:
	var tr := rig.global_transform
	var hips := tr * sk.get_bone_pose(P.HIPS)
	var chest := tr * sk.get_bone_pose(P.CHEST)
	if fresh or hips.origin.distance_squared_to(last) > 4.0:
		fresh = true
	last = hips.origin
	dt = minf(dt, 0.1)
	var n := clampi(ceili(dt * 62.0), 1, 5)
	var h := maxf(dt / n, 0.0001)
	# limbs the cloth must not go through
	var ps: Array = rig._pose
	var legs := PackedVector3Array([tr * (ps[P.THIGH_L] as Vector3), tr * (ps[P.SHIN_L] as Vector3), tr * (ps[P.FOOT_L] as Vector3),
			tr * (ps[P.THIGH_R] as Vector3), tr * (ps[P.SHIN_R] as Vector3), tr * (ps[P.FOOT_R] as Vector3)])
	var arms := PackedVector3Array([tr * (ps[P.ARM_L] as Vector3), tr * (ps[P.FORE_L] as Vector3), tr * (ps[P.ARM_R] as Vector3), tr * (ps[P.FORE_R] as Vector3)])
	var sleeve_l := tr * sk.get_bone_pose(P.ARM_L)
	var sleeve_r := tr * sk.get_bone_pose(P.ARM_R)
	# upright frames of hips and chest: cloth hangs down, however the body leans; when he lies it stays with the body
	var lying := 1.0 - clampf((hips.basis.y.y - 0.3) / 0.35, 0.0, 1.0)
	var fr: Array = []
	for b: Transform3D in [hips, chest]:
		var f := b.basis.z - Vector3.UP * b.basis.z.y
		f = f.normalized() if f.length_squared() > 0.01 else Vector3.BACK
		fr.append(Basis(Vector3.UP.cross(f), Vector3.UP, f))
	var fh: Basis = fr[0]
	var fc: Basis = fr[1]
	var nc := col_base.size()
	var tops := PackedVector3Array()
	tops.resize(nc)
	for c in nc:
		tops[c] = (hips if col_base[c] == P.HIPS else chest) * col_loc[c]
	var knots := col.size()
	if fresh:
		fresh = false
		for i in knots:
			x[i] = tops[col[i]] + (fh if base[i] == P.HIPS else fc) * dep[i] if lying <= 0.0 else (hips if base[i] == P.HIPS else chest) * loc[i]
			v[i] = Vector3.ZERO
		for i in HANG:
			x[knots + i] = chest * loc[knots + i] - Vector3(0, 0.12, 0)
			v[knots + i] = Vector3.ZERO
	var ci := chest.affine_inverse()
	# Scarf wake: ease the streamed shape in and out over roughly a second instead of
	# switching it straight with speed, and keep the last heading while coasting down.
	var run_vel := Vector3(rig.vel.x, 0.0, rig.vel.y)
	var run_speed := run_vel.length()
	if fresh:
		scarf_flow = 0.0
	var run_target := smoothstep(0.8, 4.4, run_speed)
	if run_speed > 0.5:
		scarf_dir = (run_vel / run_speed).normalized()
	scarf_flow = lerpf(scarf_flow, run_target, 1.0 - exp(-dt * 2.4))
	var scarf_side := Vector3.UP.cross(scarf_dir).normalized()
	var old := PackedVector3Array()
	for s in n:
		t += h
		# a breeze that comes and goes
		var gust := 0.5 + 0.5 * sin(t * 0.83 + sin(t * 0.31) * 2.0)
		var wind := Vector3(0.94, 0.0, 0.34) * (WIND * gust * gust) if rig.wind else Vector3.ZERO
		# the two scarf ends are pressed back in his wake while he is running
		var scarf_end := SCARF_I + 2 * SCARF_N
		old = x.duplicate()
		for i in knots:
			var c := col[i]
			var q := x[i]
			var legs_on := base[i] == P.HIPS
			if hold[i] == 1:
				x[i] = chest * loc[i]
				v[i] = (x[i] - old[i]) / h
				continue
			var mantle := c >= 2 * SKIRT_C and c < 2 * SKIRT_C + MANTLE_C
			var scarf := i >= SCARF_I and i < scarf_end
			var to: Vector3
			if mantle:
				to = chest * loc[i] if arm_w[i] == 0.0 else (chest * arm_c[i]).lerp((sleeve_l if arm_b[i] == P.ARM_L else sleeve_r) * arm_a[i], arm_w[i])
				if hold[i] == 2:
					x[i] = to
					v[i] = (to - old[i]) / h
					continue
			else:
				# The scarf's rest shape rides with the chest, so torso bob and roll do not tug it back and forth.
				to = chest * loc[i] if scarf else tops[c] + (fh if legs_on else fc) * dep[i]
				if lying > 0.0:
					to = to.lerp((hips if legs_on else chest) * loc[i], lying)
			if scarf and scarf_flow > 0.001:
				# A wind-shaped curve behind him: a long smooth arc with one slow ripple travelling down it.
				# The cloth follows this curve (blended in as he picks up speed), so it flows in his wake
				# instead of whipping from side to side.
				var seg := (i - SCARF_I) % SCARF_N
				var strand := float(i - SCARF_I) / float(SCARF_N)
				var u := float(seg + 1) / float(SCARF_N)
				# Walk out the real arc length of the ribbon so every knot lies evenly on the streamed curve.
				var arc := 0.0
				var first_knot := SCARF_I + (0 if strand < 0.5 else SCARF_N)
				for j in range(0, seg + 1):
					arc += len_[first_knot + j] / 1.03
				var ripple := sin(t * 1.4 - u * 2.0 + strand * 0.9)
				var flutter := 1.0 + 0.01 * sin(t * 1.1 + strand * 0.5)
				var stream := tops[c] - scarf_dir * (arc * 0.91 * flutter) + Vector3.DOWN * (arc * 0.38) \
					+ scarf_side * (ripple * arc * 0.04) + Vector3.UP * (ripple * arc * 0.02)
				to = to.lerp(stream, scarf_flow)
			# Damp the ribbon against him, not against the ground, so it streams smoothly and cannot build up
			# tension that makes it flap. The scarf ignores the ambient breeze: at rest it simply hangs.
			var rv := v[i] - (run_vel if scarf else wind)
			var ac := (to - q) * pull[i] - rv * (calm[i] + air[i] * rv.length())
			if lying > 0.0:
				ac.y -= 9.8 * lying
			q += (v[i] + ac * h) * h
			var up := x[par[i]] if par[i] >= 0 else tops[c]
			var d := q - up
			var l := d.length()
			if l > len_[i]:
				q = up + d * (len_[i] / l)
			v[i] = (q - old[i]) / h
			if legs_on:
				var row := i % SKIRT_R
				var side := 0 if c < SKIRT_C else 3
				var w := c if c < SKIRT_C else c - SKIRT_C
				var r := 0.118 if row < 2 else 0.112
				for m in (2 if (w == 0 or w == SKIRT_C - 1) and row > 0 else 1):
					var o := side if m == 0 else 3 - side
					for j in ([0] if row == 0 else [0, 1]):
						var a := legs[o + j]
						var ab := legs[o + j + 1] - a
						var aq := q - a
						var e := aq - ab * clampf(aq.dot(ab) / ab.length_squared(), 0.0, 1.0)
						var el := e.length_squared()
						if el < r * r and el > 1e-8:
							el = sqrt(el)
							q += e * ((r - el) / el)
			elif mantle:
				if arm_w[i] > 0.0:
					var a := arms[0 if arm_b[i] == P.ARM_L else 2]
					var ab := arms[1 if arm_b[i] == P.ARM_L else 3] - a
					var aq := q - a
					var e := aq - ab * clampf(aq.dot(ab) / ab.length_squared(), 0.0, 1.0)
					var el := e.length_squared()
					if el < 0.0064 and el > 1e-8:
						el = sqrt(el)
						q += e * ((0.08 - el) / el)
				var p := ci * q
				var f := Vector2(p.x / 0.205, p.z / 0.158)
				var fl := f.length_squared()
				if fl < 1.0 and fl > 1e-6:
					fl = 1.0 / sqrt(fl)
					p.x *= fl
					p.z *= fl
					q = chest * p
			else:
				# wool does not fold up on itself
				d = q - up
				l = d.length()
				if l < len_[i] * 0.85 and l > 1e-5:
					q = up + d * (len_[i] * 0.85 / l)
				if par[i] >= 0:
					var u2 := x[par[par[i]]] if par[par[i]] >= 0 else tops[c]
					d = q - u2
					l = d.length()
					var least := (len_[i] + len_[par[i]]) * 0.8
					if l < least and l > 1e-5:
						q = u2 + d * (least / l)
				# The scarf ends hang behind his back: keep them out of the torso and on the rear side,
				# so running pulls them out into his wake instead of pinning them to the chest.
				var p := ci * q
				p.z = minf(p.z, -0.018)
				var ex := p.x / 0.24
				var ey := (p.y - 0.03) / 0.25
				var ez := (p.z + 0.02) / 0.215
				var el := ex * ex + ey * ey + ez * ez
				if el < 1.0 and el > 1e-6:
					el = 1.0 / sqrt(el)
					p = Vector3(ex * el * 0.24, ey * el * 0.25 + 0.03, minf(ez * el * 0.215 - 0.02, -0.018))
					q = chest * p
			if q.y < 0.03:
				q.y = 0.03
				q.x = lerpf(q.x, old[i].x, 0.5)
				q.z = lerpf(q.z, old[i].z, 0.5)
			x[i] = q
		for e: Array in ties:
			var a := x[e[0]]
			var b := x[e[1]]
			var d := b - a
			var l := d.length()
			if l > e[3] and l > 1e-5:
				d *= 0.5 * (l - float(e[3])) / l
			elif l < e[2] and l > 1e-5:
				d *= 0.5 * (l - float(e[2])) / l
			else:
				continue
			var ha := hold[e[0]] > 0
			var hb := hold[e[1]] > 0
			if not ha:
				x[e[0]] = a + (d * 2.0 if hb else d)
			if not hb:
				x[e[1]] = b - (d * 2.0 if ha else d)
		for i in HANG:
			var j := knots + i
			var o := chest * loc[j]
			var ac := Vector3(0, -9.8, 0) - v[j] * 1.1
			var q := x[j] + (v[j] + ac * h) * h
			var d := (q - o).normalized() * 0.12
			# not through the pack
			var back := chest.basis.z
			var away := d.dot(back)
			if away > 0.05:
				d -= back * (away - 0.05)
			x[j] = o + d.normalized() * 0.12
		for i in knots:                                # being pushed aside does not throw the cloth
			v[i] = (v[i] + ((x[i] - old[i]) / h - v[i]) * 0.25).limit_length(14.0)
		for i in range(knots, N):
			v[i] = ((x[i] - old[i]) / h).limit_length(14.0)
	# the bones
	var inv := tr.affine_inverse()
	_s.resize(knots)
	for i in knots:
		_s[i] = inv * x[i]
	_tops.resize(nc)
	for c in nc:
		_tops[c] = inv * tops[c]
	_cx = (inv.basis * chest.basis).x
	for i in knots:
		sk.set_bone_pose(B_SKIRT + i, Transform3D(_frame_of(i, false) * (fix[i] as Basis), _s[i]))
	var cz := (inv.basis * chest.basis).z
	for i in HANG:
		var o := inv * (chest * loc[knots + i])
		var y := (o - inv * x[knots + i]).normalized()
		var sx := y.cross(cz).normalized()
		sk.set_bone_pose(B_HANG + i, Transform3D(Basis(sx, y, sx.cross(y)), o))
