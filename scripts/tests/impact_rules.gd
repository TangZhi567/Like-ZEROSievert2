extends Node
## Bullet impact surface rules:
## - only real material surfaces (walls, wood, metal, brick, concrete, sand) get impact holes;
## - invisible boundary blockers stop the bullet without any mark;
## - solid-only cover (furniture, fences, cloth/rope edges) and training targets never get holes;
## - ground craters are half their old size.

var r: Raid
var p: Player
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


func _box(pos: Vector2, layer: int, mat := "") -> StaticBody2D:
	var sb := StaticBody2D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(8, 30)
	cs.shape = rs
	if mat != "":
		cs.set_meta("mat", mat)
	sb.add_child(cs)
	sb.position = pos
	r.add_child(sb)
	return sb


func _shot(target: Vector2, h := View3D.GUN_Y) -> Dictionary:
	var raw := target
	var aim := {"raw": raw, "h": h, "p3": Vector3(raw.x / Bullets.PXM, h, raw.y / Bullets.PXM),
		"normal": Vector2.UP, "kind": "prop" if h > 0.05 else "ground"}
	var before: int = r.view3d.fx.holes.total
	r.bullets.spawn(p.global_position, (target - p.global_position).normalized(), p.weapon.def, p, 0, 1.0, aim, 0.0, true)
	return {"holes": r.view3d.fx.holes.total - before}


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
	var v: View3D = r.view3d
	var vfx = v.fx
	if r.hud:
		r.hud._show_map(false)
		if r.hud.inv_ui != null:
			r.hud.inv_ui.close()
	p.hp = 99999.0
	_equip()
	await AutoTest.frames(3)
	_check(r.mode == "hub", "camp hub loaded")

	# ---- 1. untyped bullet blocker on open ground: stops, no hole
	p.global_position = Vector2(200, 240)
	var body := _box(Vector2(238, 240), Actor.LAYER_BULLET)
	await AutoTest.frames(2)
	var sh1 := _shot(Vector2(238, 240))
	_check(sh1.holes == 0, "invisible/untyped blocker leaves no hole (%d)" % sh1.holes)
	_check(r.bullets._wall_mat(Vector2(-16, -16)) == "none", "out-of-map border resolves to no material")

	# ---- 2. explicit material: wood leaves a hole; "none" leaves none
	(body.get_child(0) as CollisionShape2D).set_meta("mat", "wood")
	var sh2 := _shot(Vector2(238, 240))
	_check(sh2.holes > 0, "wood prop leaves an impact hole (%d)" % sh2.holes)
	(body.get_child(0) as CollisionShape2D).set_meta("mat", "none")
	var sh3 := _shot(Vector2(238, 240))
	_check(sh3.holes == 0, "explicit no-mark blocker leaves no hole (%d)" % sh3.holes)
	body.queue_free()
	await AutoTest.frames(1)

	# ---- 3. SOLID-only cover (furniture, fence, cloth/rope) does not stop the bullet
	var cover := _box(Vector2(232, 240), Actor.LAYER_SOLID)
	var target_body := _box(Vector2(246, 240), Actor.LAYER_BULLET, "wood")
	await AutoTest.frames(2)
	var sh4 := _shot(Vector2(246, 240))
	_check(sh4.holes > 0, "bullet passes SOLID-only cloth/cover and hits wood behind (%d)" % sh4.holes)
	cover.queue_free()
	target_body.queue_free()
	await AutoTest.frames(1)

	# ---- 3b. real map wall still gets its material hole
	var wp := Vector2.INF
	var op := Vector2.INF
	for cy in r.map.ch:
		for cx in r.map.cw:
			var c := Vector2i(cx, cy)
			if r.map.wall_at(c) < 0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if r.map.in_bounds(n) and r.map.wall_at(n) < 0 and not r.map.is_solid(n):
					wp = r.map.cell_center(c)
					op = r.map.cell_center(n)
					break
			if wp != Vector2.INF:
				break
		if wp != Vector2.INF:
			break
	_check(wp != Vector2.INF, "found a real wall with an open neighbour")
	if wp != Vector2.INF:
		p.global_position = op
		var wh := _shot(wp, 1.25)
		_check(wh.holes > 0, "real map wall leaves a material hole (%d)" % wh.holes)

	# ---- 4. straw training target takes damage, never gets a wall hole
	var tt = null
	for t in r.training_targets:
		if is_instance_valid(t) and not t.dead and t.target_kind != "melee":
			tt = t
			break
	_check(tt != null, "range target exists")
	if tt != null:
		var hp0: float = tt.total_damage
		p.global_position = tt.global_position + Vector2(-26, 0)
		var h0: int = vfx.holes.total
		var m0: int = vfx.marks.total
		_shot(tt.global_position, 1.25)
		await AutoTest.frames(2)
		_check(tt.total_damage > hp0, "training target still takes bullet damage (%.0f -> %.0f)" % [hp0, tt.total_damage])
		_check(vfx.holes.total == h0, "training target gets no wall hole (%d -> %d)" % [h0, vfx.holes.total])
		_check(vfx.marks.total == m0, "training target gets no ground mark (%d -> %d)" % [m0, vfx.marks.total])

	# ---- 5. ground craters and wall holes pick a random 0.3-0.8x texture size
	p.global_position = Vector2(200, 240)
	var m_before: int = vfx.marks.total
	vfx.crater(Vector2(210, 246), 1.0)
	var added: int = vfx.marks.total - m_before
	_check(added >= 9, "crater leaves its marks (%d)" % added)
	var cmin := 1e9
	var cmax := 0.0
	for n in 24:
		var mb: int = vfx.marks.total
		vfx.crater(Vector2(210, 246), 1.0)
		var ad: int = vfx.marks.total - mb
		var hs := 0.0
		for i in range(mb, mb + ad):
			var idx: int = i % vfx.marks.cap
			hs = maxf(hs, vfx.marks.mm.get_instance_transform(idx).basis.x.length())
		cmin = minf(cmin, hs)
		cmax = maxf(cmax, hs)
	AutoTest.log_msg("crater: halo=%.3f..%.3f (0.3-0.8x of 0.90)" % [cmin, cmax])
	_check(cmin >= 0.9 * 0.3 - 0.02 and cmax <= 0.9 * 0.8 + 0.02, "crater halo stays within 0.3-0.8x (%.3f..%.3f)" % [cmin, cmax])
	_check(cmax - cmin > 0.15, "crater halo size is randomized (%.3f..%.3f)" % [cmin, cmax])

	var hmin := 1e9
	var hmax := 0.0
	for n in 24:
		var hb: int = vfx.holes.total
		vfx.hole(Vector2(210, 246), Vector2.LEFT, 1.0)
		var had: int = vfx.holes.total - hb
		var mxs := 0.0
		for i in range(hb, hb + had):
			var idx: int = i % vfx.holes.cap
			mxs = maxf(mxs, vfx.holes.mm.get_instance_transform(idx).basis.x.length())
		hmin = minf(hmin, mxs)
		hmax = maxf(hmax, mxs)
	AutoTest.log_msg("hole: max layer=%.3f..%.3f (0.3-0.8x of <=1.20)" % [hmin, hmax])
	_check(hmin >= 0.95 * 0.3 - 0.03 and hmax <= 1.2 * 0.8 + 0.03, "wall hole stays within 0.3-0.8x (%.3f..%.3f)" % [hmin, hmax])
	_check(hmax - hmin > 0.15, "wall hole size is randomized (%.3f..%.3f)" % [hmin, hmax])

	if bad == 0:
		AutoTest.log_msg("PASS impact_rules")
	AutoTest.finish(1 if bad > 0 else 0)