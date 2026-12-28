class_name Bullets
extends Node2D
## Fast projectiles with ray-swept collision and tracer drawing.

const MASK := 2 | 4  # actors (layer 2) + bullet blockers (layer 3)

var list: Array = []  # dict: pos, prev, dir, speed, dmg, range, dist, shooter, pen, team, life
var fx: Fx
var raid: Node
var _q: PhysicsRayQueryParameters2D
var _ex := false                 # it leaves somebody out


func _ready() -> void:
	z_index = 15


func spawn(pos: Vector2, dir: Vector2, def: Dictionary, shooter: Node, team: int, dmg_mul := 1.0) -> void:
	list.append({"pos": pos, "prev": pos, "dir": dir, "speed": def.get("speed", 700.0) * randf_range(0.96, 1.04),
		"dmg": def.get("damage", 20) * dmg_mul, "range": def.get("range", 500.0), "dist": 0.0, "shooter": shooter,
		"pen": def.get("pen", 1), "team": team, "whizzed": false})


func _same_side(col: Object, team: int) -> bool:
	if col == null or not ("owner_actor" in col):
		return false
	var a = col.owner_actor
	return is_instance_valid(a) and a.team == team


func _physics_process(delta: float) -> void:
	if list.is_empty():
		return
	if _q == null:
		_q = PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ONE, MASK)
	var space := get_world_2d().direct_space_state
	var keep: Array = []
	var player: Node2D = raid.player if raid and is_instance_valid(raid.player) else null
	for b in list:
		if b.get("hit", false):
			keep.append(b)
			continue
		if not is_instance_valid(b.shooter):     # its owner has left the raid
			b.shooter = null
		var step: float = b.speed * delta
		var from: Vector2 = b.pos
		var to: Vector2 = from + b.dir * step
		var q := _q
		q.from = from
		q.to = to
		if b.dist < 40.0 and b.shooter != null and "hitbox" in b.shooter and b.shooter.hitbox:      # out of his own arms
			q.exclude = [b.shooter.hitbox.get_rid()]
			_ex = true
		elif _ex:
			q.exclude = []
			_ex = false
		var hit := space.intersect_ray(q)
		# AI bullets pass through their own side (the player's bullets still hit friendlies)
		var guard := 0
		while hit and guard < 3 and b.shooter != player and _same_side(hit.collider, b.team):
			var ex: Array[RID] = q.exclude
			ex.append(hit.rid)
			q.exclude = ex
			_ex = true
			hit = space.intersect_ray(q)
			guard += 1
		b.prev = from
		if hit:
			var col: Object = hit.collider
			b.pos = hit.position
			if col.has_method("take_hit"):
				var falloff: float = clamp(1.25 - b.dist / b.range, 0.55, 1.0)
				col.take_hit(b.dmg * falloff, b.dir, b.shooter, b.pen, hit.position)
			else:
				_impact(hit, col)
			b.hit = true
			b.life = 0.03
			keep.append(b)
			continue
		b.pos = to
		b.dist += step
		# the player's near misses suppress enemies they crack past
		if player and b.shooter == player and not b.get("supped", false):
			var mid := (from + to) * 0.5
			var rr := step * 0.5 + 30.0
			for e in raid.around(mid):
				if not is_instance_valid(e) or e.dead or not e.has_method("suppress"):
					continue
				var ep: Vector2 = e.global_position + Vector2(0, -8)
				if ep.distance_squared_to(mid) > rr * rr:
					continue
				if Geometry2D.get_closest_point_to_segment(ep, from, to).distance_to(ep) < 26.0:
					b.supped = true
					e.suppress(player)
					break
		# near-miss whiz for the player
		if player and b.team != 0 and not b.whizzed and to.distance_squared_to(player.global_position) < (step + 40.0) * (step + 40.0):
			var cp := Geometry2D.get_closest_point_to_segment(player.global_position + Vector2(0, -8), from, to)
			if cp.distance_to(player.global_position + Vector2(0, -8)) < 18.0:
				b.whizzed = true
				Sfx.play("whiz", cp, -4.0, 0.15)
				if player.has_method("add_trauma"):
					player.add_trauma(0.12)
		if b.dist < b.range:
			keep.append(b)
	# bullets that hit linger 1 frame so the tracer reaches the impact
	var out: Array = []
	for b in keep:
		if b.get("hit", false):
			b.life -= delta
			if b.life > 0.0:
				out.append(b)
		else:
			out.append(b)
	list = out
	queue_redraw()


func _draw() -> void:
	for b in list:
		var tail: Vector2 = b.pos - b.dir * min(14.0, b.dist + 4.0)
		var c := Color(2.2, 1.9, 1.1) if b.team == 0 else Color(2.2, 1.3, 0.7)
		draw_line(tail.floor(), b.pos.floor(), Color(c.r, c.g, c.b, 0.35), 3.0)
		draw_line(tail.floor(), b.pos.floor(), c, 1.0)


## Bullet hitting the world: chips / dust / sparks and a sound by material - tagged on the collision
## shape ("mat" meta: trees, crates, props), else the wall material under the hit (concrete, brick,
## wood, metal).
func _impact(hit: Dictionary, col: Object) -> void:
	var pos: Vector2 = hit.position
	var nrm: Vector2 = hit.normal
	var mat := ""
	if col is CollisionObject2D:
		var sh: Object = col.shape_owner_get_owner(col.shape_find_owner(int(hit.shape)))
		if sh:
			mat = str(sh.get_meta("mat", ""))
	if raid and raid.view3d and mat != "":
		raid.view3d.hit_thing(pos, nrm)
	if mat == "" and raid:
		if raid.view3d:
			raid.view3d.hit_wall(pos, nrm)
		var w: int = raid.map.wall_at(raid.map.cell_of(pos - nrm * 2.0))
		mat = ["concrete", "brick", "wood", "metal", "concrete", "brick", "concrete", "concrete"][w] if w >= 0 and w < 8 else "metal"
	match mat:
		"wood":
			fx.chips(pos, nrm, Color(0.8, 0.64, 0.42), 7)
			fx.puff(pos, nrm, Color(0.66, 0.55, 0.4, 0.4))
			if raid == null or raid.view3d == null:
				fx.decals.add_px(pos - nrm, Color(0.2, 0.14, 0.08, 0.8), 1)
			Sfx.play("hit_wood", pos, -7.0, 0.15)
		"concrete", "brick", "sand":
			var dc := Color(0.8, 0.78, 0.74, 0.65)
			if mat == "brick":
				dc = Color(0.78, 0.52, 0.42, 0.65)
			elif mat == "sand":
				dc = Color(0.8, 0.7, 0.52, 0.65)
			fx.chips(pos, nrm, dc.darkened(0.15), 5)
			fx.puff(pos, nrm, dc)
			if mat != "sand":
				fx.sparks(pos, nrm, 1)
			if raid == null or raid.view3d == null:
				fx.decals.add_px(pos - nrm, Color(0.12, 0.12, 0.12, 0.8), 1)
			Sfx.play("hit_concrete", pos, -7.0, 0.15)
		_:
			fx.sparks(pos, nrm, 5)
			if raid == null or raid.view3d == null:
				fx.decals.add_px(pos - nrm, Color(0.12, 0.12, 0.12, 0.8), 1)
			Sfx.play("ricochet", pos, -8.0, 0.2)
