extends Node
## Aim surface rules (0.15.4):
## - roof eave lips are solid bullet surfaces; aiming at one picks EAVE_H and shoots there;
## - transparent colliders (windows/fences/cloth/laundry or marked shapes) never stop aim or bullets;
## - the 3D gun and arms tilt up to a high surface (eave) and down when the cursor is by the feet.

const EAVE_H := View3D.EAVE_H
const PXM := 16.0
var r: Raid
var p: Player
var v: View3D
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _equip() -> void:
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 60})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("kr7", false, {})
	p.weapon.ammo = 99
	p.melee_cd = 0.0
	p.test_fire = false
	p.test_move = Vector2.ZERO
	p.test_aim = Vector2.INF
	p.test_surface = {}


func _box(pos: Vector2, layer: int, mat := "", transparent := false) -> StaticBody2D:
	var sb := StaticBody2D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(8, 30)
	cs.shape = rs
	if mat != "":
		cs.set_meta("mat", mat)
	if transparent:
		cs.set_meta("transparent", true)
	sb.add_child(cs)
	sb.position = pos
	r.add_child(sb)
	return sb


func _cast_to(raw: Vector2, h: float) -> Dictionary:
	var ox := p.global_position.x / PXM
	var oz := p.global_position.y / PXM
	var ex := raw.x / PXM - ox
	var ez := raw.y / PXM - oz
	var hd := maxf(0.6, sqrt(ex * ex + ez * ez))
	var E := ex / hd
	var D := ez / hd
	var T := clampf((h - View3D.GUN_Y) / hd, -3.2, 3.2)
	return r.bullets._cast(ox, oz, View3D.GUN_Y, E, T, D, 80.0, 1.0, p, 0, true)


func _find_eave() -> Dictionary:
	var m := r.map
	var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	for cy in range(3, m.ch - 3):
		for cx in range(3, m.cw - 3):
			var c := Vector2i(cx, cy)
			if m.wall_at(c) < 0 or m.windows.has(c):
				continue
			for d: Vector2i in dirs:
				var n1 := c + d
				var n2 := c + d * 2
				if not (m.in_bounds(n1) and m.in_bounds(n2)):
					continue
				if m.wall_at(n1) >= 0 or m.is_solid(n1) or m.wall_at(n2) >= 0 or m.is_solid(n2):
					continue
				# Stand on the second open cell; aim at the roof lip overhanging the first one.
				p.global_position = m.cell_center(n2)
				await AutoTest.seconds(0.32)
				var dir := Vector2(d)
				var lip := m.cell_center(c) + dir * (MapData.CELL * 0.5 + View3D.EAVE_OVER * PXM * 0.8)
				var mp: Vector2 = v.cam.unproject_position(Vector3(lip.x / PXM, EAVE_H, lip.y / PXM))
				if mp.x < 20.0 or mp.y < 20.0 or mp.x > Game.VIEW.x - 20.0 or mp.y > Game.VIEW.y - 20.0:
					continue
				var s: Dictionary = v.cursor_surface(mp)
				if absf(float(s.get("h", 0.0)) - EAVE_H) > 0.08 or str(s.get("kind", "")) != "wall":
					continue
				if (s.raw as Vector2).distance_to(lip) > 14.0:
					continue
				var res := _cast_to(s.raw, float(s.h))
				if str(res.get("kind", "")) == "solid" and bool(res.get("top_hit", false)) and str(res.get("mat", "")) in ["wood", "metal", "concrete", "brick", "sand"]:
					return {"surf": s, "cell": c, "dir": d, "res": res}
	return {}


func run() -> void:
	await AutoTest.seconds(0.8)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r == null:
		AutoTest.log_msg("no raid")
		AutoTest.finish(1)
		return
	p = r.player
	v = r.view3d
	if r.hud:
		r.hud._show_map(false)
		if r.hud.inv_ui != null:
			r.hud.inv_ui.close()
	p.hp = 99999.0
	_equip()
	await AutoTest.frames(3)
	_check(r.mode == "hub", "camp hub loaded")

	# ---- 1. roof eave lip: cursor picks its top, bullet hits that top
	var eave := {}
	for attempt in 30:
		eave = await _find_eave()
		if not eave.is_empty():
			break
	_check(not eave.is_empty(), "found a roof eave lip that cursor_surface and the bullet ray both hit")
	if not eave.is_empty():
		var s: Dictionary = eave.surf
		var res: Dictionary = eave.res
		var end_y := View3D.GUN_Y + float((s.h - View3D.GUN_Y) / maxf(0.6, Vector2(s.raw.x - p.global_position.x, s.raw.y - p.global_position.y).length() / PXM)) * float(res.t)
		AutoTest.log_msg("eave: raw=%s h=%.2f kind=%s top_hit=%s res_t=%.2f end_y=%.2f mat=%s" % [str(s.raw), float(s.h), str(s.kind), str(res.get("top_hit", false)), float(res.t), end_y, str(res.get("mat", ""))])
		_check(absf(float(s.h) - EAVE_H) <= 0.08, "eave cursor height is the roof lip (%.2f)" % float(s.h))
		_check(str(res.get("kind", "")) == "solid" and bool(res.get("top_hit", false)), "bullet hits the eave top before the wall face")
		_check(absf(end_y - EAVE_H) <= 0.08, "bullet ends on the eave lip height (%.2f)" % end_y)
		var h0: int = v.fx.holes.total
		var m0: int = v.fx.marks.total
		r.bullets.spawn(p.global_position, (s.raw - p.global_position).normalized(), p.weapon.def, p, 0, 1.0, s, 0.0, true)
		await AutoTest.frames(2)
		_check(v.fx.holes.total > h0, "eave top impact leaves a decal (%d -> %d)" % [h0, v.fx.holes.total])
		_check(v.fx.marks.total == m0, "eave impact is not a ground crater (%d -> %d)" % [m0, v.fx.marks.total])
		await AutoTest.shot("eave_visible")
		# the same roof, faded because the player now stands inside: its eave lip must stop catching the cursor
		var hs: Houses3D = v.scenery.walls.houses
		var c2: Vector2i = eave.cell
		var idx := hs.at[c2.y * r.map.cw + c2.x]
		if idx > 0 and idx <= hs.list.size():
			var hh: Houses3D.House = hs.list[idx - 1]
			var inside := Vector2i(-1, -1)
			for ry in range(hh.rect.position.y, hh.rect.end.y):
				for rx in range(hh.rect.position.x, hh.rect.end.x):
					var cc := Vector2i(rx, ry)
					if r.map.in_bounds(cc) and r.map.wall_at(cc) < 0 and not r.map.is_solid(cc):
						inside = cc
						break
				if inside.x >= 0:
					break
			_check(inside.x >= 0, "found a walkable cell inside the house")
			if inside.x >= 0:
				p.global_position = r.map.cell_center(inside)
				await AutoTest.seconds(0.5)
				var k_val := float(hh.k)
				var mp2: Vector2 = v.cam.unproject_position(Vector3((s.raw as Vector2).x / PXM, EAVE_H, (s.raw as Vector2).y / PXM))
				var s2: Dictionary = v.cursor_surface(mp2)
				AutoTest.log_msg("faded roof: house_k=%.2f surface_h=%.2f kind=%s" % [k_val, float(s2.get("h", -1.0)), str(s2.get("kind", ""))])
				_check(k_val < 0.5, "roof fades when the player stands inside the house (k=%.2f)" % k_val)
				_check(float(s2.get("h", 0.0)) < EAVE_H - 0.005, "faded roof eave is no longer a surface (h=%.2f)" % float(s2.get("h", 0.0)))
				await AutoTest.shot("faded_roof")

	# ---- 2. transparent blocker on the bullet layer is passed through; opaque prop behind is hit
	p.global_position = Vector2(200, 240)
	p.test_surface = {}
	p.test_aim = Vector2.INF
	var clear_body := _box(Vector2(232, 240), Actor.LAYER_BULLET, "wood", true)
	var real_body := _box(Vector2(248, 240), Actor.LAYER_BULLET, "wood")
	await AutoTest.frames(2)
	var glass_mp: Vector2 = v.cam.unproject_position(Vector3(232.0 / PXM, 1.2, 240.0 / PXM))
	var gs: Dictionary = v.cursor_surface(glass_mp)
	_check(not (str(gs.kind) == "prop" and (gs.raw as Vector2).distance_to(Vector2(232, 240)) < 12.0), "transparent collider is not a cursor surface (got h=%.2f raw=%s)" % [float(gs.get("h", 0.0)), str(gs.get("raw", Vector2.ZERO))])
	var before_h: int = v.fx.holes.total
	r.bullets.spawn(p.global_position, Vector2.RIGHT, p.weapon.def, p, 0, 1.0,
		{"raw": Vector2(248, 240), "h": 1.25, "p3": Vector3(248.0 / PXM, 1.25, 240.0 / PXM), "normal": Vector2.LEFT, "kind": "prop"}, 0.0, true)
	await AutoTest.frames(2)
	_check(v.fx.holes.total > before_h, "bullet passes a transparent blocker and holes the wood behind (%d -> %d)" % [before_h, v.fx.holes.total])
	clear_body.queue_free()
	real_body.queue_free()
	await AutoTest.frames(1)

	# ---- 3. gun/arms tilt down at the feet, up at an eave
	p.global_position = Vector2(200, 240)
	p.test_aim = Vector2(214, 240)
	await AutoTest.seconds(0.32)
	AutoTest.log_msg("down: aim_pitch=%.2f gun_fwd_y=%.2f" % [p.aim_pitch, v.rig_of(p).gun_root.basis.z.y])
	_check(p.aim_pitch < -0.5, "cursor by the feet tilts the aim down (%.2f rad)" % p.aim_pitch)
	_check(v.rig_of(p).gun_root.basis.z.y < -0.30, "gun points down at the feet (fwd.y=%.2f)" % v.rig_of(p).gun_root.basis.z.y)
	await AutoTest.shot("aim_down")

	p.test_surface = {"raw": Vector2(200, 240) + Vector2(20, 0), "h": EAVE_H, "kind": "wall"}
	p.test_aim = Vector2(200, 240) + Vector2(20, 0) - Vector2(0, View3D.GUN_H)
	await AutoTest.seconds(0.42)
	AutoTest.log_msg("up: aim_pitch=%.2f gun_fwd_y=%.2f" % [p.aim_pitch, v.rig_of(p).gun_root.basis.z.y])
	_check(p.aim_pitch > 0.45, "cursor on an eave tilts the aim up (%.2f rad)" % p.aim_pitch)
	_check(v.rig_of(p).gun_root.basis.z.y > 0.30, "gun points up at the eave (fwd.y=%.2f)" % v.rig_of(p).gun_root.basis.z.y)
	await AutoTest.shot("aim_up")
	p.test_surface = {}
	p.test_aim = Vector2.INF

	if bad == 0:
		AutoTest.log_msg("PASS aim_surface")
	AutoTest.finish(1 if bad > 0 else 0)