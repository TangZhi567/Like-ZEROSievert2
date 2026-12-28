class_name Grenades
extends Node2D
## Thrown grenades: arc with bounces (2D position + height z in logic px), fuse, explosion with
## line-of-sight damage falloff, fx, light, sound, camera shake, noise. Rendered by View3D._sync_grenades().

const G := 420.0        # gravity (px/s^2)
const FUSE := 2.6
const RADIUS := 80.0    # lethal radius (px); damage falls off to 0 at the edge
const DMG := 125.0

var raid: Raid
var list: Array = []    # {pos, vel, z, vz, fuse, thrower, team}


func throw(from: Vector2, to: Vector2, thrower: Node, team: int, fuse := FUSE) -> void:
	var d: float = clampf(from.distance_to(to), 24.0, 200.0)
	var dir := (to - from).normalized() if from.distance_to(to) > 1.0 else Vector2.RIGHT
	var t_air := 0.42 + d / 540.0
	list.append({"pos": from, "vel": dir * d / t_air * 0.84, "z": 12.0, "vz": G * t_air * 0.5 - 12.0 / t_air,
		"fuse": fuse, "thrower": thrower, "team": team})


func _physics_process(delta: float) -> void:
	if list.is_empty():
		return
	var space := get_world_2d().direct_space_state
	var keep: Array = []
	for g in list:
		g.fuse -= delta
		if g.fuse <= 0.0:
			explode(g.pos, g.thrower if is_instance_valid(g.thrower) else null)
			continue
		var to: Vector2 = g.pos + g.vel * delta
		if to != g.pos:
			var q := PhysicsRayQueryParameters2D.create(g.pos, to, Actor.LAYER_SOLID)
			var hit := space.intersect_ray(q)
			if hit:
				g.vel = (g.vel as Vector2).bounce(hit.normal) * 0.45
				to = hit.position + hit.normal * 1.5
				Sfx.play("grenade_bounce", to, -8.0, 0.15)
		g.pos = to
		g.vz -= G * delta
		g.z += g.vz * delta
		if g.z <= 0.0:
			g.z = 0.0
			if absf(g.vz) > 45.0:
				Sfx.play("grenade_bounce", g.pos, -10.0, 0.15)
				g.vz = -g.vz * 0.3
				g.vel *= 0.55
			else:
				g.vz = 0.0
				g.vel = (g.vel as Vector2).move_toward(Vector2.ZERO, 300.0 * delta)
		keep.append(g)
	list = keep


func explode(pos: Vector2, thrower: Node) -> void:
	var fx: Fx = raid.fx
	fx._light(pos - Vector2(0, 10 if raid.view3d else 0), Color(1.0, 0.68, 0.32), 3.4, 0.16, 3.4)
	if raid.view3d:
		fx.cur_h = 0.0
	else:
		fx.ring(pos, RADIUS * 0.7, Color(1.0, 0.86, 0.6, 0.7), 0.22)
	for i in 12:  # fireball (big glowing quads)
		var v := Vector2.from_angle(randf() * TAU) * randf_range(4.0, 46.0)
		fx._add(pos + Vector2(randf_range(-7, 7), randf_range(-5, 5)), v, randf_range(4.0, 18.0), randf_range(14.0, 44.0),
			randf_range(0.22, 0.42), Color(2.9, randf_range(1.2, 1.9), 0.45), randf_range(14.0, 26.0), Fx.F_FADE | Fx.F_GROW | Fx.F_RISE)
	for i in 5:  # white-hot core
		fx._add(pos + Vector2(randf_range(-3, 3), randf_range(-2, 2)), Vector2.ZERO, randf_range(6.0, 12.0), 20.0,
			randf_range(0.08, 0.14), Color(3.0, 2.8, 2.2), randf_range(10.0, 16.0), Fx.F_FADE | Fx.F_RISE)
	for i in 22:  # shrapnel sparks
		var v := Vector2.from_angle(randf() * TAU) * randf_range(150.0, 360.0)
		fx._add(pos, v, 4.0, randf_range(20.0, 100.0), randf_range(0.12, 0.34), Color(2.2, 1.8, 0.9), randf_range(1.0, 2.0), Fx.F_FADE | Fx.F_GRAV)
	for i in (30 if raid.view3d else 14):  # dirt clods
		var v := Vector2.from_angle(randf() * TAU) * randf_range(30.0, 130.0)
		fx._add(pos, v, 2.0, randf_range(80.0, 190.0), randf_range(0.6, 1.1), Color(0.3, 0.25, 0.19), randf_range(1.5, 3.0),
			Fx.F_GRAV | Fx.F_LAND)
	# rolling smoke rises once the fireball has burnt out
	get_tree().create_timer(0.05 if raid.view3d else 0.14, false).timeout.connect(func():
		var big := 1.0
		if raid.view3d:
			fx.cur_h = 0.0
			big = 1.5
		for i in int(12 * big):
			var v := Vector2.from_angle(randf() * TAU) * randf_range(8.0, 40.0) * big * big
			var g := randf_range(0.2, 0.3)
			fx._add(pos + Vector2(randf_range(-10, 10), randf_range(-6, 6)), v, randf_range(8.0, 22.0), randf_range(6.0, 16.0) * big * big,
				randf_range(2.0, 3.6) * big, Color(g, g * 0.96, g * 0.9, 0.85), randf_range(10.0, 16.0) * big, Fx.F_FADE | Fx.F_GROW | Fx.F_RISE)
		fx.cur_h = 10.0)
	for i in (30 if raid.view3d else 18):  # dust ring
		var v := Vector2.from_angle(i * TAU / (30.0 if raid.view3d else 18.0) + randf_range(-0.1, 0.1)) * randf_range(90.0, 150.0) * (2.3 if raid.view3d else 1.0)
		fx._add(pos, v, 1.0, 0.0, randf_range(0.6, 1.0), Color(0.5, 0.45, 0.36, 0.6), randf_range(5.0, 8.0), Fx.F_FADE | Fx.F_GROW)
	fx.cur_h = 10.0
	if raid.view3d:
		raid.view3d.fx.scorch(pos)
	for i in 0 if raid.view3d else 46:  # scorch
		var q := pos + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * 20.0
		raid.decals.add_px(q, Color(0.07, 0.06, 0.05, 0.6), 2)
	# sound
	var pl: Player = raid.player
	var dp := pos.distance_to(pl.global_position) if pl else 9999.0
	if dp < 1000.0:
		Sfx.play("explosion", pos, 4.0, 0.08)
	if dp > 650.0:
		Sfx.play_far("explosion_far", pos, -2.0 - (dp - 650.0) / 180.0)
	# damage: everything in the radius with a clear line to the blast
	var space := get_world_2d().direct_space_state
	var victims: Array = raid.enemies.duplicate()
	if pl:
		victims.append(pl)
	for a in victims:
		if not is_instance_valid(a) or a.dead:
			continue
		var ap: Vector2 = a.global_position
		var d := ap.distance_to(pos)
		if d > RADIUS:
			continue
		var q := PhysicsRayQueryParameters2D.create(pos + Vector2(0, -3), ap + Vector2(0, -6), Actor.LAYER_SOLID)
		if not space.intersect_ray(q).is_empty():
			continue
		var dmg := DMG * pow(1.0 - d / RADIUS, 0.8) + 6.0
		var dir := (ap - pos).normalized() if d > 1.0 else Vector2.RIGHT
		a.take_hit(dmg, dir, thrower, 3, ap + Vector2(0, -6))
	if pl and not pl.dead:
		pl.add_trauma(clampf(1.0 - dp / 340.0, 0.0, 1.0) * 0.8)
		if dp < 130.0 and not pl.dead:
			Sfx.deafen(clampf(1.0 - dp / 130.0, 0.3, 1.0))
		if dp < 220.0:
			Game.hitstop(0.05)
	raid.make_noise(pos, 950.0, thrower)
