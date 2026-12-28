class_name Fx3D
extends Node3D
## Everything that flies, glows, drifts or stains in the 3D view: particles of the game's Fx, tracers, flashes, flames,
## cartridge cases, blood and prints on the ground, flies, leaves, dust, fireflies, eyes in the dark, rain and snow.
## Sprites are single quads in three MultiMeshes: `low` is drawn before the dark outside the field of view is laid
## over the picture, `high` and `hot` (added light) after it, so tracers and eyes show through the dark.

const GUN_Y := 1.25              # m: height of guns, bullets and the point under the cursor (View3D.GUN_Y)

## Shot looks (from the reference project's weapon entries):
## tongue = forward flame length range, width = flame width, side = side-tongue range,
## glow = glow radius, gas/smoke puffs, sparks, light = flash light energy,
## streak = tracer style (dash | line | hair), every = bright every n-th round,
## hit = impact size, warm = barrel heat added per shot.
const SHOT_STYLES := {
	"pistol": {"tongue": [0.2, 0.36], "width": 0.085, "side": [0.0, 0.0], "glow": 0.2, "gas": 1, "puffs": 1,
		"sparks": 1, "light": 0.34, "streak": "dash", "every": 1, "hit": 0.85, "warm": 0.035},
	"smg": {"tongue": [0.6, 0.95], "width": 0.14, "side": [0.26, 0.46], "glow": 0.36, "gas": 2, "puffs": 3,
		"sparks": 4, "light": 0.82, "streak": "dash", "every": 2, "hit": 1.0, "warm": 0.06},
	"rifle": {"tongue": [0.75, 1.05], "width": 0.17, "side": [0.22, 0.4], "glow": 0.42, "gas": 3, "puffs": 9,
		"sparks": 6, "light": 1.0, "streak": "hair", "every": 1, "hit": 1.0, "warm": 0.16},
	"sniper": {"tongue": [0.85, 1.2], "width": 0.19, "side": [0.26, 0.48], "glow": 0.46, "gas": 4, "puffs": 10,
		"sparks": 7, "light": 1.1, "streak": "hair", "every": 1, "hit": 1.8, "warm": 0.3},
	"shotgun": {"tongue": [0.6, 0.85], "width": 0.15, "side": [0.1, 0.18], "glow": 0.4, "gas": 2, "puffs": 6,
		"sparks": 5, "light": 0.95, "streak": "line", "every": 1, "hit": 2.0, "warm": 0.2},
	"revolver": {"tongue": [0.55, 0.85], "width": 0.15, "side": [0.2, 0.36], "glow": 0.4, "gas": 2, "puffs": 4,
		"sparks": 5, "light": 0.9, "streak": "dash", "every": 1, "hit": 1.6, "warm": 0.12},
	"lmg": {"tongue": [0.6, 0.95], "width": 0.145, "side": [0.26, 0.46], "glow": 0.38, "gas": 2, "puffs": 5,
		"sparks": 5, "light": 0.88, "streak": "dash", "every": 2, "hit": 1.35, "warm": 0.11},
}

static func style_of(name: String) -> Dictionary:
	return SHOT_STYLES.get(name, SHOT_STYLES["rifle"])

var view: View3D
var raid: Raid
var low: Sheet
var bits: Sheet
var high: Sheet
var hot: Sheet
var marks: Ring                  # blood, scorch: the oldest make room
var holes: Ring                  # in walls
var old: Sheet                   # what was there before (Scenery3D.litter)
var prints: Ring
var print_ms := 0
var prints_n := 0
var cas: MultiMesh               # cases on the ground
var cas_n := 0
var cas_fly: MultiMesh
var shell_fly: MultiMesh
var shells: MultiMesh
var shells_n := 0
var ring_mesh := ImmediateMesh.new()
var nades: Array = []
var weather: MultiMeshInstance3D
var splash: MultiMeshInstance3D
var flakes := false
var right := Vector3.RIGHT
var up := Vector3.UP
var back := Vector3.BACK
var now := 0.0                   # s since the view was made: the clock of the marks
var t0 := 0
var motes: Array = []            # fireflies from dusk on, drifting pollen on dry mornings, single flakes in the town
var mote_kind := ""
var blown: Array = []            # leaves carried by a gust {p, h, v, ph, o, c}
var flies_n := 0
var embers: Array = []           # sparks over fires [pos, vel, t]
var powder: Array = []           # snow that feet and falls throw up [pos, vel, age, life, size, crumb]
var smoke_light := Color.WHITE
# transient 3D shot effects (muzzle blasts, dust, chips, sparks) and barrel-cooling smoke
var bursts: Array = []           # {p, v, age, life, size, grow, col, kind, drag, grav, ...}
var flash_lights: Array = []     # pooled OmniLight3D: [light, t, life, energy]
var _flash_pool: Array = []
var cool := 0.0                  # barrel heat waiting to become a wisp of smoke
var cool_t := 0.0
var cool_pos := Vector3.ZERO
var _last_shot_ms := -99999
var shot_events := 0             # tests: how many muzzle blasts have been spawned


## Quads that are written anew every frame.
class Sheet:
	extends MultiMeshInstance3D
	var mm := MultiMesh.new()
	var n := 0
	var cap := 0

	func _init(mat: Material, cap_: int) -> void:
		cap = cap_
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = QuadMesh.new()
		mm.instance_count = cap
		mm.visible_instance_count = 0
		multimesh = mm
		material_override = mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(1200, 120, 1200))

	## cell of the atlas; custom: what the shader wants to know besides.
	func put(bs: Basis, at: Vector3, cell: float, col: Color, b := 1.0, c := 0.0, d := 0.0) -> void:
		if n >= cap:
			return
		mm.set_instance_transform(n, Transform3D(bs, at))
		mm.set_instance_color(n, col)
		mm.set_instance_custom_data(n, Color(cell, b, c, d))
		n += 1

	func done() -> void:
		mm.visible_instance_count = n


## Quads that stay: when it is full, the oldest are overwritten.
class Ring:
	extends Sheet
	var total := 0

	func add(bs: Basis, at: Vector3, cell: float, col: Color, b := 1.0, c := 0.0, d := 0.0) -> void:
		n = total % cap
		put(bs, at, cell, col, b, c, d)
		total += 1
		mm.visible_instance_count = mini(total, cap)


func setup(v: View3D) -> void:
	view = v
	raid = v.raid
	t0 = Game.ms()
	flakes = raid.map.snowy()


func _mat(shader: String, prio: int, o := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hd/%s.gdshader" % shader)
	m.render_priority = prio
	for k in o:
		m.set_shader_parameter(k, o[k])
	return m


func _ready() -> void:
	low = Sheet.new(_mat("fx", -15, {"fx_a": Mats.tex("fx"), "soft": 0.35}), 1500)
	bits = Sheet.new(_mat("fx", -14, {"fx_a": Mats.tex("fx"), "soft": 0.35}), 700)      # chips, drops: in front of the smoke
	high = Sheet.new(_mat("fx", 9, {"fx_a": Mats.tex("fx"), "soft": 0.0}), 400)
	hot = Sheet.new(_mat("fxadd", 10, {"fx_a": Mats.tex("fx")}), 900)
	var sc := view.scenery
	var on := {"decal_a": Mats.tex("decal"), "land": sc.land.land, "land_rim": Land3D.RIM, "map_m": sc.size, "sink": 0.06 if flakes else 0.04}
	old = Sheet.new(_mat("stain", -24, on), 5000)
	marks = Ring.new(_mat("stain", -22, on), 2600)
	prints = Ring.new(_mat("stain", -23, on), 500)
	holes = Ring.new(_mat("decal", -21, {"decal_a": Mats.tex("decal"), "cut_tex": sc.walls.cut_tex}), 1800)
	for s in [old, prints, marks, holes, low, bits, high, hot]:
		add_child(s)
	var brass := Mats.prop({"out": 0.0, "own": 1.0, "wear": 0.0})
	cas = _solids(Props3D.mesh("casing", 0), 400, brass)
	cas_fly = _solids(Props3D.mesh("casing", 0), 60, brass)
	shells = _solids(Props3D.mesh("casing", 1), 80, brass)
	shell_fly = _solids(Props3D.mesh("casing", 1), 20, brass)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.vertex_color_use_as_albedo = true
	rm.vertex_color_is_srgb = true
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.disable_fog = true
	rm.render_priority = 8
	var ri := Mats.put(self, ring_mesh, rm, Vector3.ZERO, 0.0, false)
	ri.custom_aabb = low.custom_aabb
	for i in 3:
		var g := Mats.put(self, Props3D.mesh("grenade"), Mats.prop({"own": 1.0, "line": 0.01}))
		g.visible = false
		nades.append(g)
	for i in 5:
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.66, 0.36)
		fl.light_energy = 0.0
		fl.omni_range = 9.0
		fl.omni_attenuation = 1.6
		fl.shadow_enabled = false
		fl.visible = false
		add_child(fl)
		_flash_pool.append(fl)


func _solids(m: Mesh, cap: int, mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-100, -5, -100), Vector3(500, 30, 500))
	add_child(mi)
	return mm


# ------------------------------------------------------------------ marks
## Quad lying on the ground; the top of the picture points to the angle r - 90 degrees (map angles).
static func flat(r: float, w: float, h: float) -> Basis:
	return Basis(Vector3(cos(r), 0, sin(r)) * w, Vector3(sin(r), 0, -cos(r)) * h, Vector3.UP)


## Something that has been there all along.
func still(cell: int, p: Vector3, r: float, ln: float, col: Color, rough := 0.85, w := 0.0) -> void:
	old.put(flat(r, w if w > 0.0 else ln, ln), Vector3(p.x, 0.008 + (old.n % 40) * 0.0001, p.z), cell, col, rough)
	old.mm.visible_instance_count = old.n


func mark(cell: int, p: Vector3, r: float, ln: float, col: Color, rough := 0.85, life := 0.0) -> void:
	marks.add(flat(r, ln, ln), Vector3(p.x, 0.014 + (marks.total % 60) * 0.0001, p.z), cell, col, rough, life)


## A hole in a wall: p in logic px on the wall's edge, n its normal.
## y_m >= 0 puts it exactly at a surface height (the pointer's spot); off >= 0 pulls it off the wall plane.
func hole(p: Vector2, n: Vector2, big := 1.0, y_m := -1.0, off := 0.193, normal3 := Vector3.ZERO) -> void:
	big *= randf_range(0.3, 0.8)   # every bullet hole gets its own random 0.3-0.8x texture size
	var y := (GUN_Y + randf_range(-0.12, 0.2)) if y_m < 0.0 else y_m
	var at := Vector3(p.x / 16.0, y, (p.y + View3D.GUN_H) / 16.0)
	var d := Vector3(n.x, 0, n.y) if normal3.length_squared() < 0.001 else normal3.normalized()
	at -= d * off
	# Build the decal in real 3D: vertical walls keep UP as their second axis, horizontal
	# surfaces (wall tops / roof eaves) use a tangent in the XZ plane with UP as the normal.
	var ref := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var u := ref.cross(d).normalized()
	var v := d.cross(u).normalized()
	# big soot halo and a cracked rim behind the hole, then the dark pit itself
	var hs := randf_range(0.95, 1.2) * big
	holes.add(Basis(u * hs, v * hs, d).rotated(d, randf() * TAU), at - d * 0.004, 5, Color(0.3, 0.28, 0.26, 0.5), 0.95)
	if randf() < 0.4:
		var cs := randf_range(0.72, 0.98) * big
		holes.add(Basis(u * cs, v * cs, d).rotated(d, randf() * TAU), at - d * 0.003, 7, Color(0.18, 0.18, 0.18, 0.45), 0.95)
	var s := randf_range(0.5, 0.68) * big       # (the hole itself is a sixth of the picture, the rest is chipped rim)
	holes.add(Basis(u * s, v * s, d).rotated(d, randf() * TAU), at, 4, Color(0.75, 0.73, 0.7, 1.0), 0.9)
	var core := s * 0.5
	holes.add(Basis(u * core, v * core, d).rotated(d, randf() * TAU), at - d * 0.001, 15, Color(0.06, 0.06, 0.06, 0.9), 0.95)


## A bullet crater on the ground: kicked-up dirt, a soot ring, a dark pit and scattered crumbs.
func crater(p: Vector2, big := 1.0) -> void:
	big *= randf_range(0.3, 0.8)   # ground craters pick a random 0.3-0.8x texture size too
	var at := View3D.to3(p)
	var r := randf() * TAU
	mark(5, at, r, 0.9 * big, Color(0.11, 0.095, 0.08, 0.55), 0.95)
	mark(12, at, r + 0.6, 0.62 * big, Color(0.32, 0.26, 0.19, 0.85), 0.98)
	mark(15, at, r, 0.44 * big, Color(0.016, 0.014, 0.012, 0.97), 0.95)
	# a broken rim: a few dark chips around the pit
	for i in 5:
		var a := r + TAU * float(i) / 5.0 + randf_range(-0.45, 0.45)
		var off := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.22, 0.42) * big
		mark(12, off, a, 0.13 * big, Color(0.26, 0.21, 0.16, 0.82), 0.98)
		var off2 := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.45, 0.62) * big
		mark(15, off2, a, 0.07 * big, Color(0.05, 0.04, 0.035, 0.7), 0.98)


func scorch(p: Vector2, r := 3.0) -> void:
	var at := View3D.to3(p)
	mark(5, at, randf() * TAU, r * 2.0, Color(1, 1, 1, 0.95))
	mark(5, at + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), randf() * TAU, r * 1.2, Color(1, 1, 1, 0.9))
	if view.scenery.trail:
		view.scenery.trail.blast(p / 16.0, r * 0.36)


func blood(cell: int, p: Vector2, r: float, a: float) -> void:
	mark(cell, View3D.to3(p), r, randf_range(1.1, 1.7), Color(0.64, 0.3, 0.3, minf(1.0, a * 1.15)), 0.35)


func drop(p: Vector2, col: Color, s: float) -> void:
	if col.r > 0.25 and col.g < 0.15:
		mark(12, View3D.to3(p), randf() * TAU, 0.05 + 0.07 * s, Color(0.56, 0.06, 0.05), 0.35)
	else:
		mark(15, View3D.to3(p), 0.0, 0.07 * s, Color(1, 1, 1, col.a * 0.8))


func casing(p: Vector2, r: float, shell := false) -> void:
	var mm := shells if shell else cas
	var i := (shells_n if shell else cas_n) % mm.instance_count
	mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -r).scaled(Vector3.ONE * 1.35), View3D.to3(p, 0.012 + view.scenery.top(p / 16.0))))
	if shell:
		shells_n += 1
		mm.visible_instance_count = mini(shells_n, mm.instance_count)
	else:
		cas_n += 1
		mm.visible_instance_count = mini(cas_n, mm.instance_count)


## Boots and paws in the mud; they fade within a minute (stain.gdshader). In snow they are real and stay: Snow3D.
func _sync_prints() -> void:
	var l: Array = raid.footprints
	var snow := flakes
	var ms := print_ms
	for k in range(l.size() - 1, -1, -1):
		if int(l[k][2]) <= print_ms:
			break
		var fp: Array = l[k]
		ms = maxi(ms, int(fp[2]))
		if snow:
			continue
		var paw: bool = fp.size() > 3 and fp[3]
		var ln := 0.19 if paw else 0.42
		var col := Color(0.045, 0.035, 0.03)
		prints.add(flat(float(fp[1]) + PI * 0.5, ln * (1.0 if paw else 0.95), ln), View3D.to3(fp[0], 0.011), 11 if paw else 10, col, 0.3, maxf((int(fp[2]) - t0) / 1000.0, 0.01))
	print_ms = ms
	# how many show near the player (tests ask)
	if Engine.get_process_frames() % 10 == 0 and raid.player:
		prints_n = 0
		var vc: Vector2 = raid.player.global_position
		var tm := Game.ms()
		for fp in l:
			if tm - int(fp[2]) < 60000 and (fp[0] as Vector2).distance_squared_to(vc) < 420.0 * 420.0:
				prints_n += 1


# ------------------------------------------------------------------ frame
func update(dt: float) -> void:
	now = (Game.ms() - t0) / 1000.0
	for s in [old, marks, prints]:
		(s.material_override as ShaderMaterial).set_shader_parameter("now", now)
		(s.material_override as ShaderMaterial).set_shader_parameter("relief", 1.0 if view.scenery.rough_land else 0.0)
	var cb := view.cam.global_basis
	right = cb.x
	up = cb.y
	back = cb.z
	for s in [low, bits, high, hot]:
		s.n = 0
	_light()
	_sync_prints()
	_update_motes(dt)
	_update_blown(dt)
	_flames(dt)
	_particles()
	_powder(dt)
	_creatures()
	_shots(dt)
	_lenses()
	_rings()
	_grenades()
	_weather(dt)
	for s in [low, bits, high, hot]:
		s.done()


## How bright smoke and dust are now.
func _light() -> void:
	var day := view.day
	var c := day.sun.light_color * day.sun.light_energy * 0.24 + (day.look.hor as Color) * day.env.background_energy_multiplier * 0.55
	smoke_light = Color(minf(c.r, 1.2), minf(c.g, 1.2), minf(c.b, 1.2))
	for s in [low, bits, high]:
		(s.material_override as ShaderMaterial).set_shader_parameter("light", Vector3(smoke_light.r, smoke_light.g, smoke_light.b))


func _face(w: float, h: float, r := 0.0) -> Basis:
	if r == 0.0:
		return Basis(right * w, up * h, back)
	var c := cos(r)
	var s := sin(r)
	return Basis((right * c + up * s) * w, (up * c - right * s) * h, back)


## Quad from a to b that turns its flat side to the camera.
func _streak(sh: Sheet, a: Vector3, b: Vector3, w: float, cell: float, col: Color, e := 1.0) -> void:
	var d := b - a
	var side := d.cross(back)
	if side.length_squared() < 1e-8:
		side = up
	sh.put(Basis(d, side.normalized() * w, back), (a + b) * 0.5, cell, col, e)


static func _hue(c: Color) -> Color:
	var m := maxf(1.0, maxf(c.r, maxf(c.g, c.b)))
	return Color(c.r / m, c.g / m, c.b / m, c.a)


## Where a particle of the 2D simulation is: what falls has its whole height in z, the rest drifts at the height
## where it was made.
static func at(p: Vector2, z: float, h: float, falls: bool) -> Vector3:
	return Vector3(p.x / 16.0, z / 23.0 + (0.0 if falls else GUN_Y * h / View3D.GUN_H), (p.y + h) / 16.0)


func _particles() -> void:
	var fx: Fx = raid.fx
	var p_pos := fx.p_pos            # (a local name is a good deal cheaper than fx.p_pos[i] every time)
	var p_flags := fx.p_flags
	var p_col := fx.p_col
	var p_life := fx.p_life
	var p_max := fx.p_max
	var p_size := fx.p_size
	var p_vel := fx.p_vel
	var p_vz := fx.p_vz
	var p_z := fx.p_z
	var p_h := fx.p_h
	var mx := view.mid.x * 16.0
	var my := view.mid.z * 16.0
	var nc := 0
	var ns := 0
	for i in p_pos.size():
		var q := p_pos[i]
		if absf(q.x - mx) > 560.0 or absf(q.y - my) > 560.0:
			continue
		var f := p_flags[i]
		var c := p_col[i]
		var k := p_life[i] / p_max[i]
		var s := p_size[i]
		var h := p_h[i]          # (see at())
		var p := Vector3(q.x / 16.0, p_z[i] / 23.0 + (0.0 if f & Fx.F_GRAV else GUN_Y * h / View3D.GUN_H), (q.y + h) / 16.0)
		var id := p_max[i] * 977.0            # stays with the particle
		if f & Fx.F_FADE:
			c.a *= clampf(k * 1.5, 0.0, 1.0)
		var is_hot := c.r > 1.0 or c.g > 1.0
		if f & Fx.F_GROW:
			var w := s / 23.0 * 2.1 + 0.06
			var turn := id + (1.0 - k) * (0.9 if int(id) % 2 == 0 else -0.9)
			var cell := float(int(id * 3.0) % 4)
			if is_hot:               # fire: white at first, then orange, then a red glow in the smoke
				var fire := Color(1.0, 0.4, 0.06).lerp(_hue(c), smoothstep(0.6, 0.95, k))
				fire.a = c.a
				hot.put(_face(w, w, turn), p, cell, fire, maxf(c.r, c.g) * (0.1 + 1.4 * pow(k, 4.0)))
			else:
				c.a *= minf(1.0, (1.0 - k) * 12.0 + 0.25)
				low.put(_face(w, w, turn), p, cell, c)
			continue
		var v := Vector3(p_vel[i].x / 16.0, p_vz[i] / 23.0 if f & (Fx.F_GRAV | Fx.F_RISE) else 0.0, p_vel[i].y / 16.0)
		if is_hot:
			if f & Fx.F_GLOW:
				hot.put(_face(0.2 * s, 0.2 * s), p, 8, Color(_hue(c), c.a * 0.5), 1.2)
				hot.put(_face(0.03 * s, 0.03 * s), p, 9, _hue(c), 2.5)
			else:
				_streak(hot, p - v * 0.028, p, 0.02 + 0.014 * s, 10, _hue(c), 5.0)
			continue
		if f & Fx.F_LAND:
			if c.r > 0.5:
				var bs := Basis(Vector3(0, 1, 0), id) * Basis(Vector3(1, 0, 0), id * 0.3 + (1.0 - k) * 46.0)
				var sh := c.g < 0.4
				var mm := shell_fly if sh else cas_fly
				var j := ns if sh else nc
				if j < mm.instance_count:
					mm.set_instance_transform(j, Transform3D(bs.scaled(Vector3.ONE * 1.5), p))
					if sh:
						ns += 1
					else:
						nc += 1
			else:
				bits.put(_face(0.035 * s + 0.02, 0.03 * s + 0.02, id + (1.0 - k) * 9.0), p, 15, c)
			continue
		if f & Fx.F_BLOOD:
			_streak(bits, p - v * 0.02, p + v * 0.008 + Vector3(0, 0.012, 0), 0.02 + 0.014 * s, 9, Color(c.r * 0.62, c.g * 0.4, c.b * 0.4, 0.95))
			continue
		var w := 0.022 * s + 0.012
		bits.put(Basis(right * w, up * w * 0.8, back) if w < 0.05 else _face(w, w * 0.8, id + (1.0 - k) * 8.0), p, 15, c)
	cas_fly.visible_instance_count = nc
	shell_fly.visible_instance_count = ns


# ------------------------------------------------------------------ snow
func _powder(dt: float) -> void:
	var tr := view.scenery.trail
	if tr == null:
		return
	for k in tr.kicked:
		var m: float = k[2]
		var dir := Vector3(k[1].x, 0, k[1].y).limit_length(5.0)
		for i in int(5.0 + 12.0 * m):
			if powder.size() > 320:
				break
			var a := randf() * TAU
			var crumb := i % 2 == 0
			var v := dir * randf_range(0.05, 0.42) + Vector3(cos(a), 0, sin(a)) * randf_range(0.15, 0.7) * minf(m + 0.3, 1.5)
			v.y = randf_range(0.9, 2.9) * minf(0.6 + 0.5 * m, 1.3)
			powder.append([(k[0] as Vector3) + Vector3(cos(a) * randf_range(0.02, 0.14) * m, 0.02, sin(a) * randf_range(0.02, 0.14) * m), v, 0.0, randf_range(0.35, 0.8),
				randf_range(0.03, 0.07) if crumb else randf_range(0.16, 0.34) * (0.7 + 0.4 * m), crumb])
	tr.kicked.clear()
	var i := 0
	while i < powder.size():
		var p: Array = powder[i]
		p[2] += dt
		if p[2] >= p[3]:
			powder[i] = powder[-1]
			powder.pop_back()
			continue
		p[1] *= exp(-dt * (0.8 if p[5] else 3.2))
		p[1].y -= dt * (6.5 if p[5] else 2.4)
		p[0] += p[1] * dt
		var k: float = p[2] / p[3]
		if p[5]:
			# lumps: some show their lit side, some the other; on white ground they would not be seen else
			bits.put(_face(p[4], p[4], p[3] * 40.0 + p[2] * 9.0), p[0], 9, Color(0.50, 0.58, 0.74, minf(1.0, (1.0 - k) * 3.0)).lerp(Color(1, 1, 1, minf(1.0, (1.0 - k) * 3.0)), fposmod(p[3] * 77.0, 1.0)))
		else:
			var w: float = p[4] * (1.0 + 1.6 * k)
			low.put(_face(w, w, p[3] * 40.0 + p[2]), p[0], float(int(p[3] * 100.0) % 4), Color(0.78, 0.86, 1.0, 0.62 * (1.0 - k) * minf(1.0, k * 8.0)))
		i += 1


# ------------------------------------------------------------------ fires
func _flames(dt: float) -> void:
	var tm := now
	var c3 := view.mid
	for f in view.scenery.fires:
		var p: Vector3 = f[0]
		if p.distance_squared_to(c3) > 30.0 * 30.0:
			continue
		var s: float = f[1]
		var flat_r := Vector3(right.x, 0, right.z).normalized()
		hot.put(_face(1.7 * s, 1.5 * s), p + Vector3(0, 0.35 * s, 0), 8, Color(1.0, 0.5, 0.16, 0.16 + 0.03 * sin(tm * 11.0)), 1.0)
		for k in 5:
			var ph := tm * (5.2 + k * 0.7) + k * 2.4
			var h: float = s * (0.62 + 0.2 * sin(ph) + 0.1 * sin(ph * 2.3)) * [1.0, 0.8, 0.72, 0.6, 0.55][k]
			var w: float = s * (0.4 + 0.05 * sin(ph * 1.7)) * [1.0, 0.9, 0.85, 0.8, 0.7][k]
			var o: Vector3 = flat_r * [0.0, -0.17, 0.18, -0.08, 0.1][k] * s + Vector3(back.x, 0, back.z) * [0.0, 0.05, 0.02, 0.16, 0.14][k] * s
			var lean := flat_r * 0.05 * sin(ph * 0.6)
			var cell := 13.0 + float(int(tm * 9.0 + k * 3) % 2)
			var mir := -1.0 if int(tm * 6.0 + k) % 3 == 0 else 1.0
			hot.put(Basis(flat_r * w * mir, Vector3.UP * h + lean, back), p + o + Vector3(0, h * 0.46, 0), cell, Color(1, 1, 1, 0.8), 2.1)
		for k in 6:                     # its smoke leans with the wind
			var a := fposmod(tm * 0.13 + k / 6.0 + p.x * 0.37, 1.0)
			var sm := p + Vector3(0.1 + 1.9 * a * a, 0.75 * s + 3.4 * a, 0.5 * a * a + 0.16 * sin(tm * 0.9 + k * 2.0 + a * 5.0))
			var glow := clampf(1.0 - a * 3.0, 0.0, 1.0)
			low.put(_face(0.5 + 1.9 * a, 0.5 + 1.9 * a, k * 1.3 + a * 1.1), sm, float(k % 4), Color(0.3 + 0.42 * glow, 0.29 + 0.2 * glow, 0.29, 0.26 * smoothstep(0.0, 0.12, a) * (1.0 - a)))
		if randf() < dt * 7.0:
			embers.append([p + Vector3(randf_range(-0.2, 0.2), 0.3, randf_range(-0.2, 0.2)) * s, Vector3(randf_range(-0.1, 0.4), randf_range(0.9, 1.9), randf_range(-0.2, 0.2)), randf_range(0.7, 1.6)])
	var i := 0
	while i < embers.size():
		var e: Array = embers[i]
		e[2] -= dt
		if e[2] <= 0.0:
			embers.remove_at(i)
			continue
		e[1] += Vector3(sin(now * 3.0 + i) * 0.8, 0, cos(now * 2.6 + i * 2.0) * 0.6) * dt
		e[0] += e[1] * dt
		hot.put(_face(0.03, 0.03), e[0], 9, Color(1.0, 0.5, 0.15, minf(1.0, e[2] * 2.0)), 3.5)
		i += 1


# ------------------------------------------------------------------ small life
## A gust of wind: needles and leaves blow across the view from upwind (the wind comes from the west).
func gust() -> void:
	var p: Player = raid.player
	if p == null or raid.is_hub():
		return
	for i in 60:
		var start := p.global_position + Vector2(randf_range(-320.0, 90.0), randf_range(-220.0, 200.0))
		var cols := [Color(0.66, 0.43, 0.2), Color(0.74, 0.55, 0.25), Color(0.4, 0.46, 0.2), Color(0.62, 0.32, 0.14)]
		if flakes:
			cols = [Color(0.92, 0.95, 1.0), Color(0.82, 0.87, 0.95)]     # powder snow off the roofs
		blown.append({"p": start, "h": randf_range(1.2, 3.4), "v": Vector2(randf_range(80.0, 130.0), randf_range(5.0, 25.0)),
			"ph": -randf() * 1.6, "o": randf() * TAU, "c": cols[randi() % cols.size()]})


func _update_blown(dt: float) -> void:
	var i := 0
	while i < blown.size():
		var b: Dictionary = blown[i]
		b.ph += dt
		if b.ph < 0.0:
			i += 1
			continue
		b.p += (b.v as Vector2) * dt + Vector2(0, sin(b.ph * 5.0 + b.o) * 14.0 * dt)
		b.h -= dt * (0.35 + 0.25 * sin(b.ph * 3.0 + b.o))
		if b.h <= 0.03 or b.ph > 7.0:
			blown.remove_at(i)
			continue
		var c: Color = b.c
		c.a = minf(1.0, b.ph * 3.0)
		var q := View3D.to3(b.p, b.h)
		if flakes:
			low.put(_face(0.16, 0.1), q, 0, Color(c, c.a * 0.6))
		else:
			var f: float = b.ph * 9.0 + b.o
			low.put(_face(0.13, 0.12 * (0.25 + 0.75 * absf(sin(f))), f * 0.37), q, 15, c)
		i += 1


## Ambient motes follow the player: fireflies from dusk on (they show through the dark), pollen drifting on the
## breeze on dry mornings, single flakes in the town. None in rain, fog, the camp or indoors.
func _update_motes(dt: float) -> void:
	var p: Player = raid.player
	var kind := ""
	if p != null and is_instance_valid(p) and not raid.is_hub() and not Game.raid_rain and not Game.raid_fog:
		if Game.raid_tod == "night" or Game.raid_tod == "dusk":
			kind = "fly"
		elif Game.raid_tod == "morning":
			kind = "dust"
		if flakes:
			kind = "dust"
	if kind != mote_kind:
		motes.clear()
		mote_kind = kind
	if kind == "":
		return
	var want := 26 if kind == "fly" else 44
	if raid.indoor_k > 0.5:
		want = 0
	var c: Vector2 = p.global_position
	var i := 0
	while i < motes.size():
		var m: Dictionary = motes[i]
		m.ph += dt
		var wob: Vector2 = Vector2(sin(m.ph * m.f + m.o), cos(m.ph * m.f * 0.7 + m.o * 1.3)) * m.w
		m.p += (m.v + wob) * dt
		m.h = clampf(m.h + sin(m.ph * 0.8 + m.o) * dt * 0.12, 0.15, 2.4)
		if (m.p as Vector2).distance_to(c) > 300.0 or i >= want:
			motes.remove_at(i)
			continue
		var q := View3D.to3(m.p, m.h)
		if kind == "fly":
			var b: float = clampf(sin(m.ph * m.bf + m.o) * 2.2 - 0.7, 0.0, 1.0) * minf(1.0, m.ph)
			if b > 0.01:
				hot.put(_face(0.5, 0.5), q, 8, Color(0.6, 0.85, 0.2, 0.3 * b), 1.0)
				hot.put(_face(0.045, 0.045), q, 9, Color(0.8, 1.0, 0.4, b), 4.0)
		else:
			var tw: float = 0.55 + 0.45 * sin(m.ph * 2.3 + m.o)
			low.put(_face(0.028, 0.028), q, 9, Color(1.0, 0.97, 0.85, minf(1.0, m.ph / 1.5) * 0.6 * tw))
		i += 1
	var tries := 0
	while motes.size() < want and tries < 40:
		tries += 1
		var a := randf() * TAU
		var r := sqrt(randf()) * 280.0 if motes.size() < want / 2 or randf() < 0.3 else randf_range(220.0, 285.0)
		var pos := c + Vector2(cos(a), sin(a)) * r
		var cell: Vector2i = raid.map.cell_of(pos)
		if raid.map.wall_at(cell) >= 0 or raid.map.is_solid(cell):
			continue
		var fly := kind == "fly"
		motes.append({"p": pos, "h": randf_range(0.25, 1.6) if fly else randf_range(0.4, 2.2),
			"v": Vector2(randf_range(-4, 4), randf_range(-4, 4)) if fly else Vector2(randf_range(5, 10), randf_range(1, 4)),
			"w": randf_range(6.0, 12.0) if fly else randf_range(2.0, 4.0), "f": randf_range(0.5, 1.2),
			"o": randf() * TAU, "bf": randf_range(0.9, 1.7), "ph": 0.0})


## Flies over the dead, eyes that shine at night, the glow of a cigarette, the glint of a scope.
func _creatures() -> void:
	flies_n = 0
	var pl: Player = raid.player
	if pl == null or raid.is_hub():
		return
	var ms := Game.ms()
	var tf := ms / 1000.0
	var dark: bool = raid.night_level() > 0.4
	for e in view.shown:
		if not is_instance_valid(e.a) or e.rig == null:
			continue
		var a: Actor = e.a
		var r: Node3D = e.rig
		var d2 := a.global_position.distance_squared_to(pl.global_position)
		if a.dead:
			if a != pl and ms - a.died_ms > 20000 and d2 < 260.0 * 260.0:
				flies_n += 1
				var sd := float(a.get_instance_id() % 997)
				for k in 5:
					var ph := tf * (2.3 + k * 0.7) + sd + k * 1.7
					var q: Vector3 = r.chest_w if r.chest_w != Vector3.ZERO else r.global_position
					q = Vector3(q.x + sin(ph) * 0.5 + sin(ph * 2.7) * 0.2, 0.3 + 0.35 * (0.5 + 0.5 * sin(ph * 3.1 + k)), q.z + cos(ph * 1.3) * 0.42)
					low.put(_face(0.034, 0.03), q, 9, Color(0.02, 0.02, 0.02, 0.95))
			continue
		var f := Vector3(sin(r.yaw), 0, cos(r.yaw))
		if dark and a is Hound and a.eye_h > 0.0 and d2 < 280.0 * 280.0:
			var to_p := (pl.global_position - a.global_position).normalized()
			if a.modulate.a > 0.3 or a.aim_dir.dot(to_p) > 0.5:
				var blink := 0.0 if (int(ms / 90) + a.get_instance_id()) % 37 == 0 else 1.0
				var dog: bool = a.paws()
				var c: Vector3 = r.head_w + f * (0.13 if dog else 0.11) + Vector3(0, 0.03, 0)
				var sd := Vector3(f.z, 0, -f.x) * (0.042 if dog else 0.036)
				for s in [-1, 1]:
					var q: Vector3 = c + sd * s + back * 0.05
					hot.put(_face(0.2, 0.16), q, 8, Color(a.eye_col, 0.5 * blink), 1.2)
					hot.put(_face(0.042, 0.034), q, 9, Color(a.eye_col, blink), 4.0)
		if a is Raider:
			if dark and a.smoker and a.state in [Raider.S.IDLE, Raider.S.PATROL] and d2 < 420.0 * 420.0:
				var cyc := fmod(tf + float(a.get_instance_id() % 113) * 0.37, 7.0)
				var drag := clampf(1.0 - absf(cyc - 0.8) / 0.8, 0.0, 1.0)     # draws on it every 7 s
				var q: Vector3 = r.head_w + f * 0.19 - Vector3(0, 0.07, 0) + back * 0.06
				hot.put(_face(0.16 + 0.2 * drag, 0.16 + 0.2 * drag), q, 8, Color(1.0, 0.42, 0.12, 0.35 + 0.5 * drag), 1.0)
				hot.put(_face(0.034, 0.034), q, 9, Color(1.0, 0.45, 0.14, 0.7 + 0.3 * drag), 4.0)
			if a.sniper and a.glint > 0.05:
				var q: Vector3 = r.muzzle - f * 0.45 + Vector3(0, 0.1, 0) + back * 0.2
				var s: float = (0.5 + 1.5 * a.glint) * (0.8 + 0.2 * sin(tf * 40.0))
				hot.put(_face(s, s), q, 11, Color(1.0, 0.95, 0.82, 0.9), 2.6)
				hot.put(_face(s * 0.7, s * 0.7), q, 8, Color(1.0, 0.95, 0.82, 0.5), 1.0)


# ------------------------------------------------------------------ shots
func _shots(dt: float) -> void:
	_step_bursts(dt)
	_tracers()
	_cool(dt)
	_draw_bursts()
	_step_flash_lights(dt)


func _step_bursts(dt: float) -> void:
	var i := 0
	while i < bursts.size():
		var b: Dictionary = bursts[i]
		b.age = float(b.age) + dt
		if float(b.age) >= float(b.life):
			bursts.remove_at(i)
			continue
		var v: Vector3 = b.v
		if float(b.grav) > 0.0:
			v.y -= float(b.grav) * dt
		if float(b.drag) > 0.0:
			v *= exp(-float(b.drag) * dt)
		var p: Vector3 = b.p + v * dt
		if float(b.floor) > -50.0 and p.y < float(b.floor) and v.y < 0.0:
			p.y = float(b.floor)
			if int(b.bounce) > 0:
				b.bounce = int(b.bounce) - 1
				v.y = -v.y * 0.34
				v.x *= 0.55
				v.z *= 0.55
			else:
				v = Vector3.ZERO
		b.v = v
		b.p = p
		i += 1


func _draw_bursts() -> void:
	for b: Dictionary in bursts:
		var age: float = b.age
		var life: float = b.life
		var k := clampf(age / life, 0.0, 1.0)
		var p: Vector3 = b.p
		var col: Color = b.col
		match int(b.kind):
			0:      # muzzle flame tongue
				var wd: float = float(b.size) * (0.68 + 0.52 * k)
				var ln: float = float(b.len) * (0.72 + 0.55 * k)
				var d: Vector3 = (b.dir as Vector3).normalized()
				var a := (1.0 - k * 0.45) * col.a
				_streak(hot, p, p + d * ln, wd, float(b.cell), Color(col.r, col.g, col.b, a), float(b.e))
				_streak(hot, p, p + d * ln * 0.62, wd * 0.42, 4.0 + fposmod(float(b.cell) + 1.0, 4.0),
					Color(1.0, 0.95, 0.84, a), float(b.e) * 1.4)
			1:      # gas / smoke / dust puff
				var w: float = float(b.size) + float(b.grow) * age
				var a := col.a * minf(1.0, age * (18.0 if bool(b.hot) else 9.0))
				a *= clampf((life - age) / maxf(life * 0.58, 0.02), 0.0, 1.0)
				if a <= 0.002:
					continue
				var bs := _face(w, w, float(b.rot) + float(b.spin) * age)
				var c := Color(col.r, col.g, col.b, a)
				if bool(b.hot):
					hot.put(bs, p, float(b.cell), c, float(b.e))
				else:
					low.put(bs, p, float(b.cell), c)
			2:      # spark
				var v: Vector3 = b.v
				var w: float = float(b.size) * (1.0 - k * 0.65)
				_streak(hot, p - v * 0.032, p, maxf(w, 0.008), 10.0, Color(col.r, col.g, col.b, col.a * (1.0 - k * 0.7)), float(b.e))
			3:      # chip / splinter
				var s: float = float(b.size)
				var a := clampf((life - age) / maxf(life * 0.25, 0.02), 0.0, 1.0)
				low.put(_face(s, s * 0.8, float(b.rot) + float(b.spin) * age), p, 15.0, Color(col.r, col.g, col.b, col.a * a))
			4:      # additive glow ball
				var w: float = float(b.size) * (0.85 + 0.35 * k)
				hot.put(_face(w, w), p, 8.0, Color(col.r, col.g, col.b, col.a * (1.0 - k)), float(b.e))


func _tracers() -> void:
	var list: Array = raid.bullets.tracers if raid.bullets != null else []
	for t: Dictionary in list:
		var a: Vector3 = t.a
		var b: Vector3 = t.b
		var d := b - a
		var L := d.length()
		if L < 0.08:
			continue
		var dir := d / L
		var age: float = t.age
		var dur: float = t.dur
		var k := clampf(age / maxf(dur, 0.001), 0.0, 1.0)
		var col: Color = t.col
		var style := str(t.style)
		if style == "dash":
			var f: float = t.f
			var head_d := float(t.f) + float(t.speed) * age
			var head := a + dir * clampf(head_d, 0.0, L)
			var tail := a + dir * clampf(head_d - f, 0.0, L)
			if head.distance_to(tail) < 0.06:
				continue
			var fade := 1.0 - smoothstep(0.82, 1.0, k)
			_streak(hot, tail, head, 0.055, 10.0, Color(col.r, col.g, col.b, col.a * 0.34 * fade), 1.15)
			_streak(hot, tail.lerp(head, 0.28), head, 0.019, 10.0, Color(1.0, 0.94, 0.82, minf(1.0, col.a * 1.35) * fade), 4.4)
		elif style == "line":
			var fade := clampf(1.0 - age / maxf(dur, 0.001), 0.0, 1.0)
			var end := a + dir * minf(L, 26.0)
			_streak(hot, a, end, 0.06, 10.0, Color(col.r, col.g, col.b, col.a * 0.26 * fade), 1.1)
			_streak(hot, a, end, 0.014, 10.0, Color(1.0, 0.92, 0.76, minf(1.0, col.a * 1.25) * fade), 2.6)
			if not bool(t.get("puffed", false)):
				t["puffed"] = true
				var dd := randf_range(0.5, 1.0)
				while dd < minf(L, 24.0) and bursts.size() < 430:
					if randf() < 0.72:
						var at := a + dir * dd + Vector3(randf_range(-0.14, 0.14), randf_range(-0.06, 0.18), randf_range(-0.14, 0.14))
						_add_dust(at, Vector3(randf_range(-0.35, 0.35), randf_range(0.08, 0.55), randf_range(-0.35, 0.35)),
							randf_range(0.1, 0.16), randf_range(0.3, 0.55), Color(0.58, 0.53, 0.46, 0.13), 0.4)
					dd += randf_range(1.05, 1.9)
		elif style == "hair":
			var half := minf(L, 9.0) * 0.28
			var c0 := L * 0.55 - half + 20.0 * age
			var p0 := a + dir * clampf(c0, 0.0, L)
			var p1 := a + dir * clampf(c0 + half * 2.0, 0.0, L)
			if p0.distance_to(p1) < 0.05:
				continue
			var fade := 1.0 - k
			_streak(hot, p0, p1, 0.007, 10.0, Color(col.r, col.g, col.b, col.a * 0.95 * fade), 1.0)
			_streak(hot, p0.lerp(p1, 0.35), p1, 0.003, 10.0, Color(1.0, 0.9, 0.74, col.a * 0.7 * fade), 2.2)


func _cool(dt: float) -> void:
	cool_t -= dt
	if cool >= 0.23 and cool_t <= 0.0 and Game.ms() - _last_shot_ms > 95 and cool_pos != Vector3.ZERO:
		cool -= 0.23
		cool_t = 0.16
		_add_dust(cool_pos, Vector3(randf_range(-0.12, 0.12), randf_range(0.45, 0.85), randf_range(-0.12, 0.12)),
			randf_range(0.06, 0.1), randf_range(0.85, 1.35), Color(0.58, 0.58, 0.56, 0.24), 0.5)


func _step_flash_lights(dt: float) -> void:
	var i := flash_lights.size() - 1
	while i >= 0:
		var f: Array = flash_lights[i]
		var l: OmniLight3D = f[0]
		f[1] = float(f[1]) + dt
		if float(f[1]) >= float(f[2]):
			l.visible = false
			l.light_energy = 0.0
			flash_lights.remove_at(i)
		else:
			var k: float = 1.0 - float(f[1]) / float(f[2])
			l.light_energy = float(f[3]) * k * k
		i -= 1


func _flash_light(p: Vector3, energy: float, life: float) -> void:
	if energy <= 0.01:
		return
	var use: OmniLight3D = null
	for l: OmniLight3D in _flash_pool:
		if not l.visible:
			use = l
			break
	if use == null and not _flash_pool.is_empty():
		use = _flash_pool[0]
	if use == null:
		return
	for j in range(flash_lights.size() - 1, -1, -1):
		if flash_lights[j][0] == use:
			flash_lights.remove_at(j)
	use.visible = true
	use.global_position = p
	use.light_energy = energy
	flash_lights.append([use, 0.0, maxf(life, 0.03), energy])


func _burst_add(kind: int, p: Vector3, v: Vector3, life: float, size: float, col: Color, o := {}) -> void:
	var d := {"kind": kind, "p": p, "v": v, "age": 0.0, "life": maxf(life, 0.01), "size": size,
		"grow": float(o.get("grow", 0.0)), "col": col, "drag": float(o.get("drag", 0.0)),
		"grav": float(o.get("grav", 0.0)), "dir": o.get("dir", Vector3.FORWARD),
		"len": float(o.get("len", 0.0)), "cell": float(o.get("cell", 0.0)), "e": float(o.get("e", 1.0)),
		"rot": float(o.get("rot", randf() * TAU)), "spin": float(o.get("spin", 0.0)),
		"floor": float(o.get("floor", -99.0)), "hot": bool(o.get("hot", false)), "bounce": int(o.get("bounce", 0))}
	bursts.append(d)
	if bursts.size() > 460:
		bursts.pop_front()


func _add_dust(p: Vector3, v: Vector3, size: float, life: float, col: Color, grow := 0.45) -> void:
	_burst_add(1, p, v, life, size, col, {"grow": grow, "drag": 2.7, "cell": float(randi() % 4), "spin": randf_range(-0.45, 0.45)})


func _add_spark(p: Vector3, v: Vector3, life: float, size := 0.028, col := Color(1.0, 0.78, 0.42, 0.95)) -> void:
	_burst_add(2, p, v, life, size, col, {"drag": 3.4, "grav": 5.5, "e": 4.4, "cell": 10.0, "floor": 0.02, "bounce": 1})


func _add_chip(p: Vector3, v: Vector3, size: float, life: float, col: Color) -> void:
	_burst_add(3, p, v, life, size, col, {"drag": 0.8, "grav": 9.0, "cell": 15.0, "spin": randf_range(-15.0, 15.0), "floor": 0.025, "bounce": 2})


## Full muzzle blast: forward tongues, side tongues, glow, hot gas, smoke, sparks and light.
## Matches the reference project's blast(); `flash_scale` carries the weapon's flash value.
func muzzle_burst(src, dir2: Vector2, style_name: String, flash_scale: float, _team: int, fallback := Vector2.INF) -> void:
	var p := Vector3.ZERO
	if src != null and is_instance_valid(src) and view != null and view.has_method("rig_of"):
		var r = view.rig_of(src)
		if r != null and r.muzzle != Vector3.ZERO:
			p = r.muzzle
	if p == Vector3.ZERO:
		if fallback != Vector2.INF:
			p = View3D.lp3(fallback, View3D.GUN_H)
		elif src != null and is_instance_valid(src) and src.get("global_position") != null:
			var gp: Vector2 = src.global_position
			p = Vector3(gp.x / 16.0, GUN_Y, gp.y / 16.0)
		else:
			return
	var d := Vector3(dir2.x, 0.0, dir2.y)
	if d.length_squared() < 0.0004:
		d = Vector3.RIGHT
	d = d.normalized()
	var side := Vector3(d.z, 0.0, -d.x)
	var fs := clampf(flash_scale, 0.05, 1.7)
	var st := style_of(style_name)
	shot_events += 1
	cool_pos = p + d * 0.12
	_last_shot_ms = Game.ms()
	cool = minf(1.4, cool + float(st.warm) * fs)

	if fs > 0.16:
		var tm := float(st.tongue[0])
		var tx := float(st.tongue[1])
		var wd := float(st.width) * fs * 1.12
		var ln := randf_range(tm, tx) * fs * 0.62
		var cell := float(randi() % 4)
		_burst_add(0, p + d * 0.015, d * 0.6, 0.052, wd, Color(1.0, 0.78, 0.48, 0.96),
			{"dir": d, "len": ln, "cell": cell, "e": 4.2})
		_burst_add(0, p + d * 0.01, d * 0.4, 0.04, wd * 0.62, Color(1.0, 0.88, 0.66, 0.92),
			{"dir": d, "len": ln * 0.72, "cell": fposmod(cell + 1.0, 4.0), "e": 4.8})
		var smin: float = st.side[0]
		var smax: float = st.side[1]
		if smax > 0.01:
			for s in [-1.0, 1.0]:
				var ang: float = 1.36 * s
				var sd := Vector3(d.x * cos(ang) - d.z * sin(ang), 0.0, d.x * sin(ang) + d.z * cos(ang)).normalized()
				var sl := randf_range(smin, smax) * fs * 0.58
				_burst_add(0, p + d * 0.02 + sd * 0.02, sd * 0.4, 0.036, 0.075 * fs,
					Color(1.0, 0.7, 0.4, 0.86), {"dir": sd, "len": sl, "cell": float(randi() % 4), "e": 3.6})
		var gl: float = float(st.glow) * fs
		_burst_add(4, p + d * 0.08, Vector3.ZERO, 0.036, gl * 2.6, Color(1.0, 0.68, 0.36, 0.55), {"cell": 8.0, "e": 2.1})
		_burst_add(4, p + d * 0.07, Vector3.ZERO, 0.028, gl * 0.85, Color(1.0, 0.93, 0.8, 0.95), {"cell": 8.0, "e": 3.6})
		for i in int(st.gas):
			var gv := d * randf_range(1.4, 5.4) * fs + side * randf_range(-0.7, 0.7) + Vector3.UP * randf_range(-0.1, 0.8)
			_burst_add(1, p + d * randf_range(0.04, 0.16), gv, randf_range(0.05, 0.09),
				randf_range(0.07, 0.11) * (0.7 + 0.4 * fs), Color(1.0, 0.44, 0.15, 0.48),
				{"hot": true, "grow": 0.55, "drag": 4.6, "cell": float(randi() % 4), "e": 1.15})
		for i in int(st.puffs):
			var sv := d * randf_range(0.35, 2.0) * (0.45 + 0.65 * fs) + side * randf_range(-0.45, 0.45) + Vector3.UP * randf_range(0.06, 0.55)
			_add_dust(p + d * randf_range(0.03, 0.2) + side * randf_range(-0.05, 0.05), sv,
				randf_range(0.045, 0.09) * (0.72 + 0.45 * fs), randf_range(0.7, 1.18),
				Color(0.6, 0.57, 0.52, 0.3), 0.62)
		for i in int(st.sparks):
			var kv := d * randf_range(4.0, 11.0) * fs + side * randf_range(-2.8, 2.8) + Vector3.UP * randf_range(-0.8, 2.1)
			_add_spark(p + d * 0.12, kv, randf_range(0.07, 0.2), randf_range(0.022, 0.034))
		_flash_light(p + d * 0.28 + Vector3.UP * 0.05, float(st.light) * fs, 0.085)
	else:
		# suppressed pistols: just a thin wisp and a little gas, no fireball
		for i in 2:
			_add_dust(p + d * 0.06, d * randf_range(0.4, 1.2) + Vector3.UP * randf_range(0.1, 0.45),
				0.055, randf_range(0.35, 0.55), Color(0.6, 0.58, 0.55, 0.2), 0.42)


## Impact burst at an exact 3D point: metal sparks, wood splinters, masonry chips and
## dust, straw flecks, or a ground splash. Called after the wall / ground decal is placed.
func impact3(p: Vector3, mat: String, power := 1.0, ground := false, normal := Vector3.UP, _n2 := Vector2.ZERO) -> void:
	var away := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	if ground:
		away = Vector3.UP
	var pw := clampf(power, 0.5, 2.2)
	var side := away.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	var side2 := away.cross(side).normalized()
	# helper to throw something around the surface normal
	var toss := func(base: float, spread: float, up: float) -> Vector3:
		return away * base + side * randf_range(-spread, spread) + side2 * randf_range(-spread, spread) + Vector3.UP * randf_range(0.0, up)

	if ground:
		var count := int(round(3.0 + 2.0 * pw))
		for i in count:
			var v: Vector3 = toss.call(randf_range(0.5, 2.4) * pw, 1.7 * pw, 2.8 * pw)
			_add_dust(p + Vector3(randf_range(-0.12, 0.12), 0.06, randf_range(-0.12, 0.12)), v,
				randf_range(0.1, 0.24) * (0.75 + 0.3 * pw), randf_range(0.42, 0.85),
				Color(0.56, 0.49, 0.4, 0.4), 0.85)
		for i in int(round(3.0 + pw * 2.0)):
			var v: Vector3 = toss.call(randf_range(1.2, 3.8) * pw, 2.2 * pw, 3.2 * pw)
			_add_chip(p + Vector3(randf_range(-0.08, 0.08), 0.04, randf_range(-0.08, 0.08)), v,
				randf_range(0.025, 0.055), randf_range(0.55, 0.95), Color(0.36, 0.3, 0.23, 0.95))
		if pw > 1.2:
			for i in 2:
				_add_dust(p + Vector3(randf_range(-0.2, 0.2), 0.1, randf_range(-0.2, 0.2)),
					Vector3(randf_range(-1.4, 1.4), randf_range(0.3, 0.9), randf_range(-1.4, 1.4)),
					0.2 * pw, randf_range(0.6, 1.0), Color(0.58, 0.52, 0.44, 0.3), 1.0)
		return

	match mat:
		"metal":
			_burst_add(4, p + away * 0.045, Vector3.ZERO, 0.06, 0.16 * pw, Color(1.0, 0.8, 0.44, 0.8), {"cell": 8.0, "e": 2.8})
			for i in int(round(5.0 + 3.0 * pw)):
				var v: Vector3 = toss.call(randf_range(2.4, 8.5) * pw, 3.6 * pw, 2.8 * pw)
				_add_spark(p + away * 0.04, v, randf_range(0.12, 0.28), randf_range(0.025, 0.04))
			for i in 2:
				_add_dust(p + away * 0.05, away * randf_range(0.3, 1.1) + Vector3.UP * randf_range(0.1, 0.35),
					randf_range(0.07, 0.12) * pw, randf_range(0.28, 0.48), Color(0.45, 0.45, 0.47, 0.32), 0.32)
		"wood":
			for i in int(round(3.0 + 2.0 * pw)):
				var v: Vector3 = toss.call(randf_range(0.9, 3.2) * pw, 2.2 * pw, 2.4 * pw)
				_add_chip(p + away * 0.03, v, randf_range(0.028, 0.065), randf_range(0.5, 0.85), Color(0.62, 0.44, 0.26, 0.96))
			for i in 2:
				_add_dust(p + away * 0.05, away * randf_range(0.3, 1.2) + Vector3.UP * randf_range(0.08, 0.42),
					randf_range(0.08, 0.15) * pw, randf_range(0.35, 0.62), Color(0.56, 0.44, 0.31, 0.38), 0.52)
			if randf() < 0.3:
				_add_spark(p + away * 0.03, toss.call(randf_range(1.5, 4.0), 1.6, 1.5), 0.12, 0.024)
		"straw":
			for i in int(round(3.0 + 1.5 * pw)):
				var v: Vector3 = toss.call(randf_range(0.8, 2.8) * pw, 2.0 * pw, 2.2 * pw)
				_add_chip(p + away * 0.03, v, randf_range(0.022, 0.05), randf_range(0.45, 0.8), Color(0.82, 0.68, 0.38, 0.96))
			_add_dust(p + away * 0.05, away * 0.8 + Vector3.UP * 0.25, 0.13 * pw, 0.45, Color(0.72, 0.59, 0.39, 0.36), 0.45)
		"sand":
			for i in int(round(2.0 + 1.5 * pw)):
				_add_dust(p + away * 0.05, away * randf_range(0.3, 1.3) + Vector3.UP * randf_range(0.1, 0.5),
					randf_range(0.09, 0.17) * pw, randf_range(0.4, 0.7), Color(0.62, 0.53, 0.38, 0.4), 0.6)
			for i in 2:
				_add_chip(p + away * 0.03, toss.call(randf_range(0.8, 2.2), 1.8, 1.8), 0.03, 0.5, Color(0.48, 0.4, 0.29, 0.9))
		"body":
			for i in 2:
				_add_dust(p + away * 0.04, away * randf_range(0.4, 1.2) + Vector3.UP * randf_range(0.1, 0.4),
					randf_range(0.05, 0.08), randf_range(0.25, 0.42), Color(0.5, 0.4, 0.34, 0.32), 0.35)
		_:
			# concrete / brick / masonry
			for i in int(round(3.0 + 2.5 * pw)):
				var v: Vector3 = toss.call(randf_range(1.0, 3.6) * pw, 2.4 * pw, 2.4 * pw)
				var cc := Color(0.5, 0.47, 0.43, 0.95) if mat == "brick" else Color(0.64, 0.62, 0.57, 0.95)
				_add_chip(p + away * 0.03, v, randf_range(0.025, 0.058), randf_range(0.45, 0.8), cc)
			for i in int(round(2.0 + pw)):
				_add_dust(p + away * 0.06, away * randf_range(0.3, 1.35) * pw + Vector3.UP * randf_range(0.08, 0.52),
					randf_range(0.09, 0.18) * pw, randf_range(0.4, 0.75),
					Color(0.62, 0.6, 0.56, 0.42) if mat != "brick" else Color(0.58, 0.44, 0.38, 0.42), 0.66)
			if randf() < 0.4:
				_add_spark(p + away * 0.03, toss.call(randf_range(1.6, 4.5) * pw, 2.0, 1.8), 0.12, 0.024)


## Lenses that shine (torches, the searchlight of the camp) and burning signal flares.
func _lenses() -> void:
	for q in view.beams:
		var k: float = q[1]
		hot.put(_face(0.75, 0.75), q[0], 8, Color(1.0, 0.93, 0.76, 0.3 * k), 1.3)
		hot.put(_face(0.15, 0.15), q[0], 9, Color(1.0, 0.97, 0.9, k), 4.0)
	for q in view.lamps.glows:              # [position, colour, size, strength, flame, seed]
		var p: Vector3 = q[0]
		var c: Color = q[1]
		var s: float = q[2]
		var k: float = q[3]
		var hot_c := c.lerp(Color.WHITE, 0.55)
		p += back * 0.12
		hot.put(_face(s * 4.2, s * 4.2), p, 8, Color(c, 0.1 * k), 1.0)
		hot.put(_face(s * 1.3, s * 1.3), p, 8, Color(c, 0.34 * k), 1.6)
		hot.put(_face(s * 0.42, s * 0.42), p, 8, Color(hot_c, 0.9 * k), 3.2)
		if not flakes and k > 0.3 and view.rain_k < 0.3:      # moths
			for j in 3:
				var ph := now * (2.1 + 0.6 * j) + float(q[5]) * 3.0 + j * 2.1
				var o := Vector3(sin(ph) * 0.26 + sin(ph * 2.7) * 0.1, -0.06 + sin(ph * 1.7 + j) * 0.17, cos(ph * 1.2) * 0.26)
				var fl := 0.5 + 0.5 * absf(sin(now * 23.0 + j * 2.0))
				hot.put(_face(0.034, 0.02 + 0.02 * fl), p + o, 9, Color(1.0, 0.88, 0.7, 0.55 * fl), 1.3)
	for f in view.flares:
		if not is_instance_valid(f):
			continue
		var p: Vector3 = f.global_position + Vector3(0.05, 0.34, 0)
		var k := 0.85 + 0.15 * sin(now * 31.0) * sin(now * 17.0)
		hot.put(_face(2.6, 2.6), p, 8, Color(1.0, 0.2, 0.12, 0.3 * k), 1.5)
		hot.put(_face(0.5, 0.5), p, 8, Color(1.0, 0.42, 0.3, 0.9 * k), 3.0)
		hot.put(_face(0.16, 0.16), p, 9, Color(1.0, 0.86, 0.8, 1.0), 6.0)
		if randf() < 0.5:
			embers.append([p, Vector3(randf_range(-0.7, 0.7), randf_range(0.6, 2.2), randf_range(-0.7, 0.7)), randf_range(0.15, 0.5)])


## Sound waves, blasts, the edge of a task's area: thin lines on the ground.
func _rings() -> void:
	ring_mesh.clear_surfaces()
	if raid.fx.rings.is_empty():
		return
	ring_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for rg in raid.fx.rings:
		var k: float = 1.0 - rg.t / rg.max
		var rr: float = rg.r * (1.0 - (1.0 - k) * (1.0 - k)) / 16.0
		var n := clampi(int(rr * 10.0), 20, 120)
		var c: Color = rg.col
		c.a *= 1.0 - k
		var o := View3D.to3(rg.pos + Vector2(0, 8), 0.07 + view.scenery.top((rg.pos + Vector2(0, 8)) / 16.0))
		var w := 0.035 + 0.004 * rr
		for i in n:
			if i % 4 == 3:
				continue
			if rg.has("wake") and Vector2.from_angle((i + 0.5) * TAU / n).dot(rg.wake) < 0.42:
				continue
			var a := Vector3(cos(i * TAU / n), 0, sin(i * TAU / n))
			var b := Vector3(cos((i + 1) * TAU / n), 0, sin((i + 1) * TAU / n))
			ring_mesh.surface_set_color(c)
			for v in [a * (rr - w), a * (rr + w), b * (rr + w), a * (rr - w), b * (rr + w), b * (rr - w)]:
				ring_mesh.surface_add_vertex(o + v)
	ring_mesh.surface_end()


func _grenades() -> void:
	var l: Array = raid.grenades.list if raid.grenades else []
	while nades.size() < l.size():
		nades.append(Mats.put(self, Props3D.mesh("grenade"), Mats.prop({"own": 1.0, "line": 0.01})))
	for i in nades.size():
		var g: MeshInstance3D = nades[i]
		g.visible = i < l.size()
		if not g.visible:
			continue
		var b: Dictionary = l[i]
		var to := View3D.to3(b.pos, 0.08 + float(b.z) / 16.0 + view.scenery.rest(b.pos / 16.0))
		var mv := to - g.position
		if mv.length() < 2.0 and mv.length() > 0.0005:
			g.rotate(Vector3(mv.z, 0, -mv.x).normalized() if absf(mv.x) + absf(mv.z) > 0.0005 else Vector3.RIGHT, clampf(mv.length() * 5.0, 0.0, 0.6))
		g.position = to


# ------------------------------------------------------------------ rain and snow
func _weather(_dt: float) -> void:
	var r: Rain = raid.rain
	var a := 0.0
	if r and is_instance_valid(r):
		a = r.modulate.a
	elif view.rain_k > 0.0:
		a = view.rain_k * view.rain_k
	if raid.is_hub():
		a = 0.0
	if a <= 0.01:
		if weather:
			weather.visible = false
			splash.visible = false
		return
	if weather == null:
		var sn := 1.0 if flakes else 0.0
		weather = _drops("rain", 2200 if sn < 0.5 else 2000, {"snow": sn})
		splash = _drops("splash", 420, {"terrain": view.scenery.terrain_tex})
	weather.visible = true
	splash.visible = not flakes
	for w in [weather, splash]:
		var m: ShaderMaterial = w.material_override
		m.set_shader_parameter("amount", a)
		m.set_shader_parameter("centre", view.mid)
		m.set_shader_parameter("light", Vector3(smoke_light.r, smoke_light.g, smoke_light.b))


func _drops(shader: String, n: int, o: Dictionary) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = QuadMesh.new()
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	o["cover"] = view.scenery.cover_tex
	o["map_m"] = view.scenery.size
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat(shader, -12, o)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = low.custom_aabb
	add_child(mi)
	return mi
