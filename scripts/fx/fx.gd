class_name Fx
extends Node2D
## Pixel particle system + flashes + floating numbers. One instance per raid (z above world).
## Particles have a pseudo height z (drawn offset up) for casings/blood arcs.

const MAX_P := 1400

var decals: Decals
var light_pool: Array[PointLight2D] = []
var _lit: Array = []          # [light, seconds left]
var light_tex: Texture2D

# particle SoA
var p_pos: PackedVector2Array = []
var p_vel: PackedVector2Array = []
var p_z: PackedFloat32Array = []
var p_vz: PackedFloat32Array = []
var p_life: PackedFloat32Array = []
var p_max: PackedFloat32Array = []
var p_col: PackedColorArray = []
var p_size: PackedFloat32Array = []
var p_h: PackedFloat32Array = []  # baked logic height of the spawn point (3D view)
var cur_h := 10.0
var lift := 0.0                   # 3D view: px a thing that falls starts higher per px of baked height
var p_flags: PackedInt32Array = []  # 1 gravity, 2 bounce->decal, 4 fade, 8 glow, 16 grow(smoke), 32 blood-decal

var eye := Vector2.INF    # where the camera looks (3D view)
var casing_snd_t := 0.0   # throttle: casings tinking on hard floors
var flashes: Array = []   # {pos, dir, t, size}
var numbers: Array = []   # {pos, text, t, col}
var rings: Array = []     # {pos, r, t, max, col}

const MAX_PARTICLES := 700
const F_GRAV := 1
const F_LAND := 2
const F_FADE := 4
const F_GLOW := 8
const F_GROW := 16
const F_BLOOD := 32
const F_RISE := 64


func _ready() -> void:
	z_index = 20
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	light_tex = gt
	for i in 6:
		var l := PointLight2D.new()
		l.texture = light_tex
		l.enabled = false
		l.energy = 1.4
		l.texture_scale = 1.6
		l.color = Color(1.0, 0.8, 0.45)
		add_child(l)
		light_pool.append(l)


func _add(pos: Vector2, vel: Vector2, z: float, vz: float, life: float, col: Color, size: float, flags: int) -> void:
	if flags & F_LAND == 0 and eye != Vector2.INF and pos.distance_squared_to(eye) > 560.0 * 560.0:
		return               # nobody sees it (cartridge cases stay: they tell that there was a fight)
	if p_pos.size() >= MAX_PARTICLES:
		_remove(randi() % p_pos.size())
	if p_pos.size() >= MAX_P:
		return
	p_pos.append(pos)
	p_vel.append(vel)
	p_z.append(z + (cur_h * lift if flags & F_GRAV else 0.0))
	p_vz.append(vz)
	p_life.append(life)
	p_max.append(life)
	p_col.append(col)
	p_size.append(size)
	p_flags.append(flags)
	p_h.append(cur_h)


func _remove(i: int) -> void:
	var last := p_pos.size() - 1
	p_pos[i] = p_pos[last]; p_pos.resize(last)
	p_vel[i] = p_vel[last]; p_vel.resize(last)
	p_z[i] = p_z[last]; p_z.resize(last)
	p_vz[i] = p_vz[last]; p_vz.resize(last)
	p_life[i] = p_life[last]; p_life.resize(last)
	p_max[i] = p_max[last]; p_max.resize(last)
	p_col[i] = p_col[last]; p_col.resize(last)
	p_size[i] = p_size[last]; p_size.resize(last)
	p_flags[i] = p_flags[last]; p_flags.resize(last)
	p_h[i] = p_h[last]; p_h.resize(last)


func _process(delta: float) -> void:
	casing_snd_t -= delta
	for k in range(_lit.size() - 1, -1, -1):
		_lit[k][1] -= delta
		if _lit[k][1] <= 0.0:
			_lit[k][0].enabled = false
			_lit.remove_at(k)
	var i := 0
	while i < p_pos.size():
		p_life[i] -= delta
		if p_life[i] <= 0.0:
			_remove(i)
			continue
		var f := p_flags[i]
		p_pos[i] += p_vel[i] * delta
		p_vel[i] *= pow(0.02, delta) if (f & F_GRAV) == 0 else pow(0.5, delta)
		if f & F_GRAV:
			p_vz[i] -= 380.0 * delta
			p_z[i] += p_vz[i] * delta
			if p_z[i] <= 0.0:
				p_z[i] = 0.0
				if f & F_LAND and abs(p_vz[i]) > 40.0:
					if casing_snd_t <= 0.0:
						_casing_tink(p_pos[i] + Vector2(0, p_h[i]))
					p_vz[i] = -p_vz[i] * 0.35
					p_vel[i] *= 0.5
				else:
					p_vz[i] = 0.0
					p_vel[i] *= 0.2
					if f & F_BLOOD:
						if decals:
							decals.add_px(p_pos[i] + Vector2(0, p_h[i]), p_col[i].darkened(0.25), int(p_size[i]))
						_remove(i)
						continue
					if f & F_LAND and decals and p_vel[i].length() < 5.0:
						decals.add_tex("casing", p_pos[i] + Vector2(0, p_h[i]), randf() * TAU)
						_remove(i)
						continue
		if f & F_RISE:
			p_z[i] += p_vz[i] * delta
		if f & F_GROW:
			p_size[i] += delta * 6.0
		i += 1
	for fl in flashes:
		fl.t -= delta
	flashes = flashes.filter(func(x): return x.t > 0.0)
	for n in numbers:
		n.t -= delta
		n.pos.y -= delta * 18.0 * (n.t / 0.9)
	numbers = numbers.filter(func(x): return x.t > 0.0)
	for r in rings:
		r.t -= delta
	rings = rings.filter(func(x): return x.t > 0.0)
	queue_redraw()


func _draw() -> void:
	for i in p_pos.size():
		var f := p_flags[i]
		var c := p_col[i]
		var k := p_life[i] / p_max[i]
		if f & F_FADE:
			c.a *= clamp(k * 1.5, 0.0, 1.0)
		var s := p_size[i]
		var p := (p_pos[i] - Vector2(0, p_z[i])).floor()
		if f & F_GROW:
			# chunky pixel puff: plus-shaped blob, cheaper than draw_circle
			var r := floorf(s)
			draw_rect(Rect2(p - Vector2(r, r - 1), Vector2(r * 2 + 1, r * 2 - 1)), c)
			draw_rect(Rect2(p - Vector2(r - 1, r), Vector2(r * 2 - 1, 1)), c)
			draw_rect(Rect2(p + Vector2(-r + 1, r - 1), Vector2(r * 2 - 1, 1)), c)
		else:
			draw_rect(Rect2(p, Vector2(s, s)), c)
	for fl in flashes:
		_draw_flash(fl)
	for r in rings:
		var k: float = 1.0 - r.t / r.max
		var col: Color = r.col
		col.a *= 1.0 - k
		draw_arc(r.pos, r.r * k, 0, TAU, 24, col, 1.0)
	for n in numbers:
		var a: float = clamp(n.t / 0.3, 0.0, 1.0)
		var col: Color = n.col
		col.a = a
		var pos: Vector2 = n.pos.floor()
		draw_string_outline(Game.font, pos, n.text, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, 2, Color(0.08, 0.04, 0.02, a))
		draw_string(Game.font, pos, n.text, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, col)


func _draw_flash(fl: Dictionary) -> void:
	var d: Vector2 = fl.dir
	if d.length_squared() < 0.0001 or fl.size <= 0:
		return
	var n := Vector2(-d.y, d.x)
	var s: float = fl.size * (0.7 + 0.6 * fl.t / 0.05)
	# Triangulate the tiny flash in local coordinates, even at the map boundary.
	draw_set_transform(fl.pos, d.angle())
	var p := Vector2.ZERO
	d = Vector2.RIGHT
	n = Vector2.DOWN
	var pts := PackedVector2Array([p + n * s * 0.45, p + d * s * 1.6, p - n * s * 0.45, p - d * s * 0.2])
	draw_colored_polygon(pts, Color(2.2, 1.7, 0.9))
	var pts2 := PackedVector2Array([p + d * s * 0.5 + n * s * 0.9, p + d * s * 0.7, p + d * s * 0.5 - n * s * 0.9, p + d * s * 0.3])
	draw_colored_polygon(pts2, Color(2.0, 1.4, 0.6))
	draw_circle(p + d * 1.5, s * 0.45, Color(3.0, 2.8, 2.2))
	draw_set_transform(Vector2.ZERO)


func _light(pos: Vector2, col: Color, energy: float, dur: float, scale_ := 1.6) -> void:
	for l in light_pool:
		if not l.enabled:
			l.enabled = true
			l.global_position = pos
			l.color = col
			l.energy = energy
			l.texture_scale = scale_
			_lit.append([l, dur])
			return


# ------------------------------------------------------------------ spawners
func muzzle(pos: Vector2, dir: Vector2, big := 1.0, src: Node = null) -> void:
	flashes.append({"pos": pos, "dir": dir, "t": 0.05, "size": 4.0 * big, "src": src})
	_light(pos, Color(1.0, 0.78, 0.42), 1.5 * big, 0.06, 1.2 + big * 0.5)
	var raid := get_parent()
	if raid != null and ("view3d" in raid) and raid.view3d != null:
		# The 3D view has its own full muzzle blast (Fx3D.muzzle_burst): forward/side
		# tongues, gas, smoke, sparks and a real OmniLight. No 2D smoke doubled on top.
		return
	for i in int(4 * big):
		var v := dir.rotated(randf_range(-0.5, 0.5)) * randf_range(30, 90)
		_add(pos, v, 2.0, 0.0, randf_range(0.25, 0.5), Color(0.75, 0.75, 0.72, 0.5), randf_range(1.0, 2.0), F_FADE | F_GROW)
	for i in int(3 * big):
		var v := dir.rotated(randf_range(-0.35, 0.35)) * randf_range(120, 260)
		_add(pos, v, 2.0, 0.0, randf_range(0.04, 0.1), Color(2.0, 1.6, 0.7), 1.0, F_FADE)


## A casing bouncing on a hard floor near the player: a tiny metallic tink (grass swallows it).
func _casing_tink(pos: Vector2) -> void:
	var r: Node = get_parent()
	if r == null or not ("player" in r) or r.player == null or r.map == null:
		return
	if pos.distance_squared_to(r.player.global_position) > 170.0 * 170.0:
		return
	var t: int = r.map.t_at_px(pos)
	var db := -17.0
	if t == MapData.T.DIRT:
		db = -27.0
	elif not (t == MapData.T.CONCRETE or t == MapData.T.ASPHALT or t == MapData.T.WOOD):
		return
	casing_snd_t = 0.06
	Sfx.play("casing", pos, db, 0.15)


func casing(pos: Vector2, dir: Vector2, shell := false) -> void:
	var side := Vector2(-dir.y, dir.x)
	if side.y > 0:
		side = -side
	var v := (side * randf_range(40, 70) - dir * randf_range(5, 25))
	var col := Color(0.86, 0.68, 0.3) if not shell else Color(0.72, 0.18, 0.14)
	_add(pos, v, 8.0, randf_range(60, 110), 3.0, col, 1.0, F_GRAV | F_LAND)


func sparks(pos: Vector2, normal: Vector2, n := 6) -> void:
	for i in n:
		var v := normal.rotated(randf_range(-1.1, 1.1)) * randf_range(60, 200)
		_add(pos, v, 2.0, randf_range(10, 60), randf_range(0.08, 0.25), Color(2.2, 1.8, 0.9), 1.0, F_FADE | F_GRAV)
	for i in 3:
		var v := normal.rotated(randf_range(-0.8, 0.8)) * randf_range(10, 40)
		_add(pos, v, 2.0, 0.0, randf_range(0.4, 0.8), Color(0.62, 0.6, 0.56, 0.55), randf_range(1.5, 2.5), F_FADE | F_GROW)


## Leaves shaken off a bush someone pushes through.
func leaves(pos: Vector2, n := 3) -> void:
	var up := 14.0 if lift > 0.0 else 0.0
	cur_h = 0.0
	for i in n:
		var v := Vector2(randf_range(-30, 30), randf_range(-20, 10))
		var col := Color(0.32, 0.47, 0.22).lightened(randf() * 0.2)
		_add(pos + Vector2(randf_range(-6, 6), randf_range(-3, 3)), v, up + randf_range(4.0, 10.0), randf_range(10, 40),
			randf_range(0.6, 1.1), col, randf_range(1.3, 1.9), F_GRAV | F_FADE)
	cur_h = 10.0


## Bullet impact debris: small chips flying off the surface and dropping to the ground.
func chips(pos: Vector2, normal: Vector2, col: Color, n := 5) -> void:
	for i in n:
		var v := normal.rotated(randf_range(-1.0, 1.0)) * randf_range(40, 130)
		_add(pos, v, 2.0, randf_range(30, 80), randf_range(0.4, 0.8), col.lightened(randf() * 0.25), randf_range(1.6, 2.4), F_GRAV | F_FADE)


## Bullet impact dust puff (concrete / brick / sandbags).
func puff(pos: Vector2, normal: Vector2, col: Color) -> void:
	for i in 5:
		var v := normal.rotated(randf_range(-0.8, 0.8)) * randf_range(10, 45)
		_add(pos + normal * 2.0, v, 2.0, randf_range(2, 10), randf_range(0.6, 1.0), col, randf_range(3.0, 4.5), F_FADE | F_GROW)


## Bullet hitting the ground: dirt dust, crumbs kicked up and a low puff of dust at ground level.
func ground_hit(pos: Vector2, col := Color(0.55, 0.47, 0.36), n := 6) -> void:
	cur_h = 0.0
	for i in n:
		var v := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(30, 110)
		_add(pos, v, 1.0, randf_range(35, 85), randf_range(0.35, 0.7), col.darkened(randf() * 0.25), randf_range(1.5, 2.3), F_GRAV | F_FADE)
	for i in 4:
		var v := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(8, 30)
		_add(pos, v, 0.5, randf_range(8, 20), randf_range(0.45, 0.8), Color(col.r, col.g, col.b, 0.42), randf_range(2.6, 4.0), F_FADE | F_GROW)
	cur_h = 10.0


func dust(pos: Vector2, n := 2, col := Color(0.55, 0.5, 0.4, 0.5)) -> void:
	cur_h = 0.0
	for i in n:
		var v := Vector2(randf_range(-14, 14), randf_range(-8, 2))
		_add(pos + Vector2(randf_range(-3, 3), 0), v, 0.0, 0.0, randf_range(0.3, 0.55), col, randf_range(0.8, 1.6), F_FADE | F_GROW)
	cur_h = 10.0


func blood(pos: Vector2, dir: Vector2, n := 8, z := 8.0) -> void:
	for i in n:
		var v := dir.rotated(randf_range(-0.7, 0.7)) * randf_range(20, 110)
		var c := Color(randf_range(0.45, 0.62), 0.06, 0.05)
		_add(pos, v, z + randf_range(-2, 2), randf_range(20, 80), 2.0, c, randf_range(1.0, 2.0), F_GRAV | F_BLOOD)
	if decals and randf() < 0.6:
		# on the ground below the wound
		decals.add_tex("blood_%d" % (randi() % 4), pos + Vector2(0, 8.0 if lift > 0.0 else 0.0) + dir * randf_range(4, 14), randf() * TAU, Color(1, 1, 1, 0.85))


func number(pos: Vector2, text: String, col := Color(1.0, 0.84, 0.38)) -> void:
	numbers.append({"pos": pos + Vector2(randf_range(-4, 4), 0), "text": text, "t": 0.9, "col": col})


func ring(pos: Vector2, r: float, col: Color, dur := 0.4) -> void:
	rings.append({"pos": pos, "r": r, "t": dur, "max": dur, "col": col})


## Rising smoke. pos is a ground point; h0 = start height (logic px).
func smoke(pos: Vector2, col: Color, n := 1, vel := Vector2(6, -16), h0 := 6.0) -> void:
	cur_h = 0.0
	for i in n:
		_add(pos + Vector2(randf_range(-2, 2), 0), Vector2(vel.x + randf_range(-5, 5), randf_range(-2, 2)), h0, -vel.y + randf_range(-4, 4),
			randf_range(1.8, 3.2), col, randf_range(1.5, 2.5), F_FADE | F_GROW | F_RISE)
	cur_h = 10.0
