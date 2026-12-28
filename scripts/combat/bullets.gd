class_name Bullets
extends Node2D
## Hit-scan gunfire, built like the reference project (night-service):
## every pellet is cast at once from the shooter's centre at muzzle height to the
## cursor surface (3D slope), so walls, low props, ground and bodies all agree
## with the crosshair. A tracer record is kept for Fx3D to draw.
##
## Ballistics rules taken from the reference:
##  - the shot leaves from chest height and slopes to the clicked surface height;
##  - player single shots are exact; a shotgun lays its pellets in rings around
##    the cursor so the centre pellet hits where the cursor is;
##  - only a grazing hit ( -0.42 < v.n < -0.05 ) ricochets, at most once, with
##    25% energy and at most 2.5 m of remaining flight; square hits never bounce;
##  - all pellets of one shot are summed per victim (one hurt call / one number).

const PXM := 16.0
const GUN_H := 10.0
const GUN_Y := 1.25
const MUZZLE_FWD := 0.82
const WALL_H := 2.4
const MAX_TRACERS := 128
const MAX_HISTORY := 64
const WALL_MATS := ["concrete", "brick", "wood", "metal", "concrete", "brick", "concrete", "concrete"]
const HOLE_MATS := ["wood", "metal", "concrete", "brick", "sand"]

var list: Array = []        # recent shot records (kept for tests / old callers)
var tracers: Array = []     # visual tracer records drawn by Fx3D
var fx: Fx
var raid: Node
var _rounds := 0


func _ready() -> void:
	z_index = 15


func _process(delta: float) -> void:
	var i := tracers.size() - 1
	while i >= 0:
		var t: Dictionary = tracers[i]
		t.age = float(t.age) + delta
		if float(t.age) >= float(t.dur) + 0.012:
			tracers.remove_at(i)
		i -= 1
	if not tracers.is_empty():
		queue_redraw()


func _draw() -> void:
	if raid != null and raid.get("view3d") != null:
		return                      # Fx3D draws the real 3D tracers
	for t: Dictionary in tracers:
		var a: Vector3 = t.a
		var b: Vector3 = t.b
		var k: float = clampf(1.0 - float(t.age) / maxf(float(t.dur), 0.001), 0.0, 1.0)
		var c := Color(1.0, 0.82, 0.5, 0.7 * k)
		draw_line(Vector2(a.x * PXM, a.z * PXM - GUN_H), Vector2(b.x * PXM, b.z * PXM - GUN_H), c, 1.4)


## Fire one shot. `pos` is the 2D muzzle point when `shooter` is null (tests);
## `aim_hit` is the surface picked by View3D.cursor_surface() / Player.shot_surface().
## `spread_rad` is the cone half-angle; `exact` means the player is aiming with
## the cursor (no random drift; shotguns still open into a ring pattern).
func spawn(pos: Vector2, dir: Vector2, def: Dictionary, shooter, team: int, dmg_mul := 1.0,
		aim_hit := {}, spread_rad := 0.0, exact := false, spread_override := -1.0) -> void:
	var origin: Vector2
	if shooter != null and is_instance_valid(shooter) and shooter.has_method("take_hit"):
		origin = shooter.global_position               # actor's ground point in map px
	else:
		origin = pos
	var ox := origin.x / PXM
	var oz := origin.y / PXM

	var base_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var style_name := str(def.get("fx", "rifle"))
	var st: Dictionary = Fx3D.style_of(style_name)
	var pellets := maxi(1, int(def.get("pellets", 1)))
	var max_range := maxf(0.6, float(def.get("range", 500.0)) / PXM)
	var base_dmg := float(def.get("damage", 20.0)) * dmg_mul
	var pen := int(def.get("pen", 1))

	var has_surf := not aim_hit.is_empty() and str(aim_hit.get("kind", "")) != "far"
	var hd := 0.6
	var aim_slope := 0.0
	var th := 0.0
	if has_surf:
		var raw: Vector2 = aim_hit.get("raw", Vector2.INF)
		if raw != Vector2.INF:
			th = float(aim_hit.get("h", 0.0))
			var ex := raw.x / PXM - ox
			var ez := raw.y / PXM - oz
			hd = maxf(0.6, sqrt(ex * ex + ez * ez))
			aim_slope = clampf((th - GUN_Y) / hd, -3.2, 3.2)
			if ex * ex + ez * ez > 0.0001:
				base_dir = Vector2(ex, ez).normalized()
		else:
			has_surf = false

	var spread := deg_to_rad(spread_rad) if spread_override < 0.0 else spread_override
	if spread < 0.0:
		spread = 0.0
	if not has_surf:
		aim_slope = 0.0

	_rounds += 1
	var every := maxi(1, int(st.get("every", 1)))
	var lit := (_rounds % every) == 0
	var vis_mul := 1.0 if lit else 0.26

	# ---- pellet cone / exact ring pattern
	var pel: Array = []                  # [horizontal angle, vertical slope offset]
	if pellets <= 1:
		if exact or spread <= 0.0001:
			pel.append([0.0, 0.0])
		else:
			var c := randfn(0.0, spread * 0.5)
			var aa := randf() * TAU
			pel.append([c * cos(aa), c * sin(aa) * 0.75])
	elif exact:
		var off := randf() * TAU
		var ring_spec: Array = []
		if pellets >= 9:
			ring_spec = [[1, 0.0], [4, 0.22], [4, 0.62]]
			if pellets > 9:
				ring_spec.append([pellets - 9, 0.94])
		elif pellets >= 8:
			ring_spec = [[4, 0.24], [4, 0.72]]
		else:
			ring_spec = [[pellets, 0.55]]
		for rs: Array in ring_spec:
			var cnt := int(rs[0])
			var rr := float(rs[1])
			for j in cnt:
				var aa := off + TAU * float(j) / float(maxi(cnt, 1))
				if rr > 0.0:
					aa += randf_range(-0.14, 0.14)
				var c := rr * spread * (randf_range(0.93, 1.05) if rr > 0.0 else 0.0)
				pel.append([c * cos(aa), c * sin(aa) * 0.75 * (1.0 if rr > 0.0 else 0.0)])
	else:
		for i in pellets:
			var c := sqrt(randf()) * spread
			var aa := randf() * TAU
			pel.append([c * cos(aa), c * sin(aa) * 0.75])

	var victims: Dictionary = {}
	var seg_lines: Array = []            # world-space segments for suppression / whiz
	var bounces_max := 0
	var bounce_ok := not (pellets > 1)
	var team_col := Color(1.0, 0.74, 0.44, 0.72 * vis_mul) if team == 0 else Color(1.0, 0.55, 0.28, 0.72 * vis_mul)

	for p: Array in pel:
		var ha := float(p[0])
		var va := float(p[1])
		var cs := cos(ha)
		var sn := sin(ha)
		var E := base_dir.x * cs - base_dir.y * sn
		var D := base_dir.x * sn + base_dir.y * cs
		var T := aim_slope + va
		T = clampf(T, -3.2, 3.2)
		var first_line := seg_lines.size()
		var aim_actor = null
		var aim_p3 := Vector3.INF
		if pellets <= 1 and has_surf and str(aim_hit.get("kind", "")) == "actor":
			aim_actor = aim_hit.get("actor", null)
			aim_p3 = aim_hit.get("p3", Vector3.INF)
		var res := _fire_pellet(ox, oz, E, T, D, max_range, base_dmg, pen, def, st, style_name, shooter,
			team, exact or has_surf, victims, seg_lines, team_col, bounce_ok, aim_actor, aim_p3)
		if res.bounces > bounces_max:
			bounces_max = res.bounces
		var rec := {
			"pos": Vector2(res.end.x * PXM, res.end.z * PXM - GUN_H),
			"start": Vector2(ox * PXM, oz * PXM),
			"dir": res.dir,
			"speed": 170.0,
			"team": team,
			"hit": true,
			"kind": res.kind,
			"bounces": res.bounces,
			"tracer": true,
		}
		list.append(rec)
	while list.size() > MAX_HISTORY:
		list.pop_front()

	_apply_hits(victims, def, st, shooter, pen)
	_scare_and_whiz(seg_lines, shooter, team)


func _fire_pellet(ox: float, oz: float, E: float, T: float, D: float, max_range: float,
		dmg: float, pen: int, def: Dictionary, st: Dictionary, style_name: String, shooter,
		team: int, vertical_actors: bool, victims: Dictionary, seg_lines: Array,
		team_col: Color, bounce_ok: bool, aim_actor = null, aim_p3 := Vector3.INF) -> Dictionary:
	var cur_x := ox
	var cur_z := oz
	var cur_y := GUN_Y
	var rng := max_range
	var rw := 1.0
	var bounces := 0
	var first := true
	var last_kind := "air"
	var end3 := Vector3(cur_x, cur_y, cur_z)
	var guard := 0
	while guard < 3:
		guard += 1
		var res := _cast(cur_x, cur_z, cur_y, E, T, D, rng, rw, shooter, team, vertical_actors)
		var k := float(res.t)
		var hp := Vector3(cur_x + E * k, cur_y + T * k, cur_z + D * k)
		if res.kind == "ground":
			hp.y = 0.0
		last_kind = str(res.kind)
		end3 = hp

		# visual tracer (first segment starts a little ahead of the body at the muzzle)
		var a3 := Vector3(cur_x, cur_y, cur_z)
		if first:
			a3 += Vector3(E, T, D) * minf(MUZZLE_FWD, k)
		var dist := a3.distance_to(hp)
		if dist > 0.25:
			_add_tracer(a3, hp, style_name, st, team_col)
		seg_lines.append([Vector3(cur_x, cur_y, cur_z), hp])

		match str(res.kind):
			"body":
				var who = res.victim
				if who != null and is_instance_valid(who):
					var fall: float = clampf(1.25 - k / max_range, 0.55, 1.0)
					var e := dmg * fall * rw
					var key: int = who.get_instance_id()
					var hit3: Vector3 = res.get("hit3", Vector3.INF)
					if aim_actor != null and who == aim_actor and aim_p3.is_finite():
						hit3 = aim_p3
					if not victims.has(key):
						victims[key] = {"who": who, "dmg": 0.0, "dx": 0.0, "dz": 0.0, "pos": Vector2(hp.x * PXM, hp.z * PXM - GUN_H), "hits": 0, "h3": hit3}
					var v: Dictionary = victims[key]
					if hit3.is_finite():
						v.h3 = hit3
					v.dmg = float(v.dmg) + e
					v.dx = float(v.dx) + E * e
					v.dz = float(v.dz) + D * e
					v.hits = int(v.hits) + 1
				if first and raid != null and shooter != null and shooter == raid.get("player"):
					if raid.get("view3d") != null:
						var vfx = raid.view3d.get("fx")
						if vfx != null:
							vfx.impact3(hp, "body", 0.8, false, Vector3(-E, 0, -D), Vector2(-E, -D))
					elif fx != null:
						fx.ring(Vector2(hp.x * PXM, hp.z * PXM - GUN_H), 5.0, Color(1, 0.9, 0.7, 0.35), 0.14)
			"solid":
				_impact(res, hp, st, dmg, team, false)
			"ground":
				_impact(res, hp, st, dmg, team, true)

		# grazing ricochet: only once, never square, never for shotguns, never off invisible borders
		if bounces == 0 and bounce_ok and str(res.kind) != "body" and str(res.kind) != "air" and str(res.get("mat", "")) != "none":
			var nx := 0.0
			var ny := 0.0
			var nz := 0.0
			if str(res.kind) == "ground":
				ny = 1.0
			else:
				nx = float(res.get("nx", 0.0))
				nz = float(res.get("nz", 0.0))
				ny = float(res.get("ny", 0.0))
			var nl := sqrt(nx * nx + ny * ny + nz * nz)
			if nl > 0.001:
				nx /= nl
				ny /= nl
				nz /= nl
				var vn := E * nx + T * ny + D * nz
				var left := maxf(0.0, max_range - k)
				if vn > -0.42 and vn < -0.05 and left * rw > 0.9:
					bounces += 1
					E -= 2.0 * vn * nx
					T -= 2.0 * vn * ny
					D -= 2.0 * vn * nz
					rw *= 0.25
					rng = minf(left * 0.22, 2.5)
					cur_x = hp.x + E * 0.035
					cur_y = maxf(0.03, hp.y + T * 0.035)
					cur_z = hp.z + D * 0.035
					first = false
					Sfx.play("ricochet", Vector2(hp.x * PXM, hp.z * PXM - GUN_H), -8.0, 0.22)
					continue
		break
	return {"bounces": bounces, "kind": last_kind, "end": end3, "dir": Vector2(E, D)}


func _cast(ox: float, oz: float, oy: float, E: float, T: float, D: float, max_t: float,
		rw: float, shooter, team: int, vertical_actors: bool) -> Dictionary:
	var best := {"kind": "air", "t": max_t, "nx": 0.0, "nz": 0.0, "mat": "", "victim": null, "has_mat": false}
	var best_t := max_t

	var solid := _solid_hit(ox, oz, oy, E, D, T, max_t)
	if not solid.is_empty():
		var st := float(solid.t)
		if st <= best_t:
			best_t = st
			best = {"kind": "solid", "t": st, "nx": solid.nx, "ny": float(solid.get("ny", 0.0)), "nz": solid.nz,
				"mat": solid.mat, "victim": null, "has_mat": solid.has_mat, "top": solid.top,
				"top_hit": bool(solid.get("top_hit", false)), "pos": solid.pos}

	# ground plane at y = 0
	if T < -0.0001:
		var tg := oy / (-T)
		if tg > 0.02 and tg < best_t:
			best_t = tg
			best = {"kind": "ground", "t": tg, "nx": 0.0, "nz": 0.0, "mat": "ground", "victim": null, "has_mat": false}

	# straw training dummies: exact ray against the remaining part meshes so a
	# snapped-off arm/head leaves no invisible hit cylinder behind
	if raid != null and raid.get("view3d") != null and raid.view3d.has_method("ray_training_parts"):
		var hres: Dictionary = raid.view3d.ray_training_parts(Vector3(ox, oy, oz), Vector3(E, T, D), best_t)
		if not hres.is_empty():
			var ht := float(hres.get("t", best_t))
			if ht > 0.02 and ht < best_t:
				best_t = ht
				best = {"kind": "body", "t": ht, "nx": -E, "nz": -D, "mat": "", "victim": hres.get("actor", null),
					"has_mat": false, "hit3": hres.get("hit3", Vector3.INF)}

	# bodies: upright circles at their ground point, height-checked from the cast height
	var targets: Array = []
	if raid != null:
		var pl = raid.get("player")
		if pl != null and is_instance_valid(pl) and not pl.dead:
			targets.append(pl)
		for e in raid.enemies:
			if e != null and is_instance_valid(e) and not e.dead:
				targets.append(e)
		for t in raid.training_targets:
			if t != null and is_instance_valid(t) and not t.dead:
				targets.append(t)
		for n in raid.npcs:
			if n != null and is_instance_valid(n) and not n.dead:
				targets.append(n)
	for a in targets:
		if a == shooter:
			continue
		if a.has_method("part_at"):
			continue   # training dummy is hit through ray_training_parts() above
		# AI never shoots its own side; the player can hit anybody (friendly fire)
		if raid != null and shooter != raid.get("player") and shooter != null and is_instance_valid(shooter) and int(a.team) == int(shooter.team):
			continue
		var ax := float(a.global_position.x) / PXM - ox
		var az := float(a.global_position.y) / PXM - oz
		var along := ax * E + az * D
		if along < -0.15 or along > best_t + 0.4:
			continue
		var perp := absf(ax * (-D) + az * E)
		var rad := _radius_of(a)
		if perp > rad:
			continue
		var entry := maxf(0.0, along - sqrt(maxf(0.0, rad * rad - perp * perp)))
		if entry >= best_t:
			continue
		var yh := oy + T * entry
		if vertical_actors:
			var tall := _tall_of(a)
			if yh < -0.03 or yh > tall + 0.06:
				continue
		best_t = entry
		best = {"kind": "body", "t": entry, "nx": -E, "nz": -D, "mat": "", "victim": a, "has_mat": false,
			"hit3": Vector3(ox + E * along, oy + T * along, oz + D * along)}
	return best


func _radius_of(a) -> float:
	if raid != null and raid.get("view3d") != null:
		var v = raid.view3d
		if v.has_method("entry_of"):
			var e: Dictionary = v.entry_of(a)
			if not e.is_empty():
				return float(e.get("wide", 0.36))
	if a.get("target_kind") != null:
		return 0.42
	return 0.36


func _tall_of(a) -> float:
	if raid != null and raid.get("view3d") != null and raid.view3d.has_method("entry_of"):
		var e: Dictionary = raid.view3d.entry_of(a)
		if not e.is_empty():
			return float(e.get("tall", 1.85))
	if a.get("target_kind") != null:
		return 1.95
	return 1.85


## 2D solid blockers at the crosshair height: a ray that passes above a low
## prop keeps going; only shapes the ray actually meets in 3D stop it.
func _solid_hit(ox: float, oz: float, oy: float, E: float, D: float, T: float, max_t: float) -> Dictionary:
	if raid == null or not raid.is_inside_tree():
		return {}
	var space := get_world_2d().direct_space_state
	if space == null:
		return {}
	var l2 := sqrt(E * E + D * D)
	if l2 < 0.0001:
		return {}
	var dx := E / l2
	var dz := D / l2
	var start_px := Vector2(ox * PXM, oz * PXM)
	var dir_px := Vector2(dx, dz)
	var cur := start_px
	var far := start_px + dir_px * (max_t * l2 * PXM)
	var mask := Actor.LAYER_BULLET      # cover 1 (furniture), windows, fences and cloth stop people, not bullets
	# Open-frame props (notice board: panel, roof, posts) are real 3D boxes; space below or
	# between them is empty and lets the shot through instead of blocking the whole footprint.
	var band_t := INF
	var band_hit := {}
	var boxes_v = raid.get("cover_boxes")
	if boxes_v != null and not (boxes_v as Array).is_empty():
		var len3 := sqrt(E * E + D * D + T * T)
		var hb: Dictionary = View3D.hit_cover_boxes(boxes_v, Vector3(ox, oy, oz), Vector3(E, T, D) / maxf(len3, 0.0001), max_t * len3)
		if not hb.is_empty():
			band_t = float(hb.t) / maxf(len3, 0.0001)
			var pb: Vector3 = hb.p3
			var nb: Vector3 = hb.normal
			var bd: Dictionary = hb.box
			band_hit = {"t": band_t, "pos": Vector2(pb.x * PXM, pb.z * PXM),
				"nx": nb.x, "ny": nb.y, "nz": nb.z, "mat": str(bd.get("mat", "wood")), "has_mat": true,
				"top": float(bd.get("top", 0.0)), "top_hit": bool(hb.get("top_hit", false)),
				"bottom_hit": bool(hb.get("bottom_hit", false))}
	for i in 28:
		var q := PhysicsRayQueryParameters2D.create(cur, far, mask)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var hp: Vector2 = hit.position
		var t := (hp - start_px).dot(dir_px) / PXM / l2
		if t < 0.0:
			t = 0.0
		if t > max_t:
			break
		var y := oy + T * t
		var col = hit.collider
		var sh: CollisionShape2D = View3D.hit_shape(col, hit)
		if View3D.hit_transparent(col, sh):
			# Windows, fences, cloth shelters and clotheslines: the bullet simply passes on.
			cur = hp + dir_px * 2.0
			if cur.distance_to(far) < 1.0:
				break
			continue
		var v3: View3D = raid.view3d
		var info: Dictionary = v3.surface_info(sh, hp)
		var top := float(info.top)
		var mat_v = _hit_meta(col, hit, "mat")
		var mat := ""
		var has_mat := false
		if mat_v != null:
			mat = str(mat_v)
			has_mat = true
		var nrm: Vector2 = hit.normal
		# Can the bullet reach the horizontal top of this shape (eave lip, crate top)?
		# Walls use the roof lip height and overhang, so aiming at an eave hits its top
		# before the wall face. A roof without a collider is never considered.
		var top_t := -1.0
		var top_px := Vector2.ZERO
		if absf(T) > 0.0001 and sh != null:
			var tt := (top - oy) / T
			if tt > 0.02 and tt <= max_t:
				var p2 := Vector2((ox + E * tt) * PXM, (oz + D * tt) * PXM)
				if View3D.shape_contains(sh, p2, float(info.margin)):
					top_t = tt
					top_px = p2
		var side_ok := y >= -0.06 and y <= top + 0.05
		if top_t > 0.0 and (not side_ok or top_t <= t):
			if not has_mat:
				mat = _wall_mat(hp + dir_px * 1.5, nrm)
			if top_t <= band_t:
				return {"t": top_t, "pos": top_px, "nx": 0.0, "ny": 1.0, "nz": 0.0, "mat": mat,
					"has_mat": has_mat, "top": top, "top_hit": true}
			return band_hit
		if side_ok:
			if not has_mat:
				mat = _wall_mat(hp, nrm)
			if t <= band_t:
				return {"t": t, "pos": hp, "nx": nrm.x, "ny": 0.0, "nz": nrm.y, "mat": mat,
					"has_mat": has_mat, "top": top, "top_hit": false}
			return band_hit
		cur = hp + dir_px * 2.0
		if cur.distance_to(far) < 1.0:
			break
	return band_hit


## Per-shape metas ("mat", "top") first, then the collider body, else null.
func _hit_meta(col, hit: Dictionary, key: String):
	if col is CollisionObject2D and hit.has("shape"):
		var idx := int(hit.shape)
		if idx >= 0:
			var sh = col.shape_owner_get_owner(col.shape_find_owner(idx))
			if sh != null and is_instance_valid(sh) and sh.has_meta(key):
				return sh.get_meta(key)
	if col != null and is_instance_valid(col) and col.has_meta(key):
		return col.get_meta(key)
	return null


## Material of a collision shape that carries no explicit "mat". Real map walls
## resolve to their wall texture; other solid cells (facilities) to concrete;
## invisible boundary blockers return "none" so they stop the bullet without a mark.
func _wall_mat(hp: Vector2, nrm := Vector2.ZERO) -> String:
	if raid == null:
		return "none"
	var map = raid.get("map")
	if map != null:
		var probes: Array = [hp]
		if nrm.length_squared() > 0.001:
			probes = [hp - nrm * 2.0, hp, hp + nrm * 2.0]
		for p in probes:
			var c: Vector2i = map.cell_of(p)
			if map.in_bounds(c) and map.wall_at(c) >= 0:
				return WALL_MATS[map.wall_at(c) % WALL_MATS.size()]
		for p in probes:
			var c: Vector2i = map.cell_of(p)
			if map.in_bounds(c) and map.is_solid(c):
				return "concrete"
	return "none"


func _impact(res: Dictionary, hp: Vector3, st: Dictionary, dmg: float, team: int, ground: bool) -> void:
	var mat := "ground" if ground else str(res.get("mat", "none"))
	var raw_px := Vector2(hp.x * PXM, hp.z * PXM)
	var plane_px := raw_px - Vector2(0.0, GUN_H)
	var view = raid.get("view3d") if raid != null else null
	var big := clampf(0.72 + float(dmg) / 70.0, 0.8, 1.55) * float(st.get("hit", 1.0))
	if ground:
		if view != null:
			view.hit_ground(raw_px, big)
			if view.get("fx") != null:
				view.fx.impact3(hp, "ground", big, true, Vector3.UP, Vector2.ZERO)
		elif fx != null:
			fx.ground_hit(raw_px, Color(0.55, 0.47, 0.36), int(round(4.0 + 2.0 * big)))
		Sfx.play("hit_concrete", plane_px, -9.0, 0.12)
	else:
		if not (mat in HOLE_MATS):
			return                  # invisible boundaries / untyped blockers leave no mark, sound or sparks
		var nrm := Vector2(float(res.get("nx", 0.0)), float(res.get("nz", 0.0)))
		var n3 := Vector3(float(res.get("nx", 0.0)), float(res.get("ny", 0.0)), float(res.get("nz", 0.0)))
		if n3.length_squared() < 0.001:
			n3 = Vector3(nrm.x, 0.0, nrm.y)
		n3 = n3.normalized()
		if view != null:
			if bool(res.get("has_mat", false)):
				view.hit_thing(plane_px, nrm, hp.y, mat, n3)
			else:
				view.hit_wall(plane_px, nrm, hp.y, big, n3)
			if view.get("fx") != null:
				view.fx.impact3(hp, mat, big, false, n3, Vector2(nrm.x, nrm.y))
		elif fx != null:
			_2d_impact(plane_px, -nrm, mat, big)
		var snd := "hit_wood" if mat == "wood" else ("hit_concrete" if mat in ["concrete", "brick", "sand", "ground"] else "hit_metal")
		Sfx.play(snd, plane_px, -7.0, 0.1)


func _2d_impact(p: Vector2, away: Vector2, mat: String, big: float) -> void:
	if fx == null:
		return
	match mat:
		"metal":
			fx.sparks(p, -away, 5)
			fx.puff(p, -away, Color(0.5, 0.5, 0.55, 0.35))
		"wood":
			fx.chips(p, -away, Color(0.62, 0.45, 0.28), 5)
			fx.puff(p, -away, Color(0.6, 0.5, 0.38, 0.4))
		"concrete", "brick":
			fx.chips(p, -away, Color(0.72, 0.7, 0.66), 4)
			fx.puff(p, -away, Color(0.74, 0.72, 0.68, 0.5))
		_:
			fx.puff(p, -away, Color(0.65, 0.55, 0.4, 0.45))


func _apply_hits(victims: Dictionary, def: Dictionary, st: Dictionary, shooter, pen: int) -> void:
	for key in victims:
		var v: Dictionary = victims[key]
		var who = v.who
		if who == null or not is_instance_valid(who) or who.dead:
			continue
		var d := Vector2(float(v.dx), float(v.dz))
		if d.length_squared() < 0.0001:
			d = Vector2.RIGHT
		var h3: Vector3 = v.get("h3", Vector3.INF)
		if who.has_method("take_hit_at"):
			who.take_hit_at(float(v.dmg), d.normalized(), shooter, pen, v.pos, h3)
		else:
			who.take_hit(float(v.dmg), d.normalized(), shooter, pen, v.pos, h3)
		# woody / metal body hit particles in 3D
		if raid != null and raid.get("view3d") != null:
			var at := h3 if h3.is_finite() else Vector3(float(v.pos.x) / PXM, minf(GUN_Y, _tall_of(who) * 0.55), float(v.pos.y + GUN_H) / PXM)
			if who.has_method("take_hit") and who.get("target_kind") != null:
				raid.view3d.fx.impact3(at, "straw", 1.0, false, Vector3(-d.x, 0, -d.y), Vector2(-d.x, -d.y))


func _scare_and_whiz(seg_lines: Array, shooter, team: int) -> void:
	if raid == null or seg_lines.is_empty():
		return
	var pl = raid.get("player")
	var pl_raw := Vector2(INF, INF)
	if pl != null and is_instance_valid(pl) and not pl.dead:
		pl_raw = pl.global_position
	for seg: Array in seg_lines:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var a2 := Vector2(a.x, a.z) * PXM
		var b2 := Vector2(b.x, b.z) * PXM
		if shooter == pl and pl != null:
			for e in raid.around(Vector2((a2.x + b2.x) * 0.5, (a2.y + b2.y) * 0.5)):
				if e == null or not is_instance_valid(e) or e.dead or e == shooter:
					continue
				if e.has_method("suppress"):
					var ep: Vector2 = e.global_position + Vector2(0, -8)
					if _dist_to_seg2(ep, a2, b2) < 32.0:
						e.suppress(pl)
		if team != 0 and pl_raw.x != INF:
			# enemy bullet snapping past the player's chest area
			var chest := pl_raw + Vector2(0, -8)
			if _dist_to_seg2(chest, a2, b2) < 16.0 and Vector2(b2 - a2).length() > 20.0:
				if fx != null:
					fx.ring(chest + Vector2(-8, 0), 8.0, Color(1, 0.8, 0.5, 0.28), 0.16)
				if pl.has_method("add_trauma"):
					pl.add_trauma(0.05)


func _dist_to_seg2(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _add_tracer(a: Vector3, b: Vector3, style_name: String, st: Dictionary, col: Color) -> void:
	var dist := a.distance_to(b)
	if dist < 0.25:
		return
	var streak := str(st.get("streak", "dash"))
	var rec := {"a": a, "b": b, "style": streak, "name": style_name, "col": col,
		"age": 0.0, "dur": 0.034, "f": 0.0, "speed": 170.0, "dist": dist, "puffed": false}
	if streak == "dash":
		var f := minf(dist * 0.3, 0.8)
		var p := dist - 2.0 * f
		if p <= 0.25:
			return
		rec.f = f
		rec.speed = 170.0
		rec.dur = p / 170.0
	elif streak == "line":
		rec.dur = 0.05
	elif streak == "hair":
		rec.dur = 0.034
	tracers.append(rec)
	while tracers.size() > MAX_TRACERS:
		tracers.pop_front()