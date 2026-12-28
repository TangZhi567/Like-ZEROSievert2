extends Node
## Camp training ground: one melee dummy in the wood yard plus three live
## shooting-range targets lined up in the lit south lane below the institute.
## Every hit must pop its damage number (red "-N" above the yellow hit X, stored
## on Player.hit_fx), for fists, knife, charged fists and firearms.

var r: Raid
var p: Player
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _now() -> float:
	return Game.ms() / 1000.0


func _aim_event(pressed: bool) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = "aim"
	ev.pressed = pressed
	return ev


func _last_number() -> String:
	if p == null or p.hit_fx.is_empty():
		return ""
	var hm: Dictionary = p.hit_fx.back()
	var label := str(hm.get("label", ""))
	if label != "":
		return label
	return str(int(round(float(hm.get("dmg", 0.0)))))


func _clear_numbers() -> void:
	p.hit_fx.clear()


func _arm_empty() -> void:
	Game.gear.w0 = {}
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("", false, {})
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	p.cancel_melee_charge()


func _face(t, dist: float) -> void:
	p.global_position = t.global_position + Vector2(-dist, 0)
	p.test_aim = t.global_position + Vector2(0, -10)
	await AutoTest.frames(3)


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
	r.hud._show_map(false)
	if r.hud.inv_ui != null:
		r.hud.inv_ui.close()
	await AutoTest.frames(3)
	_check(r.mode == "hub", "camp hub is loaded")
	p.hp = 99999.0
	p.test_move = Vector2.ZERO
	p.test_fire = false

	# ---- 1. one melee dummy in the warehouse yard, three range targets far away
	_check(r.training_targets.size() == 4, "four training targets exist (%d)" % r.training_targets.size())
	var melee = null
	var ranges: Array = []
	var still_scenery := 0
	for pr in r.map.props:
		if pr.kind == "model" and str(pr.get("m", "")) == "dummy":
			still_scenery += 1
	for t in r.training_targets:
		if not is_instance_valid(t) or t.dead:
			continue
		if t.target_kind == "melee":
			melee = t
		else:
			ranges.append(t)
	_check(still_scenery == 0, "old static dummy props were replaced")
	_check(melee != null, "melee dummy exists")
	_check(ranges.size() == 3, "three shooting range targets exist")
	if melee != null:
		var mc := r.map.cell_of(melee.global_position)
		_check(mc.x >= 17 and mc.x <= 20 and mc.y >= 14 and mc.y <= 17,
			"melee dummy was moved out of the new range yard (cell %s)" % str(mc))
		_check(not Raid.RANGE_ZONE.has_point(melee.global_position), "melee dummy stands outside the shooting range zone")
		_check(not r.map.is_solid(mc), "melee dummy cell is walkable ground")
	for t in ranges:
		_check(Raid.RANGE_ZONE.has_point(t.global_position),
			"range target is inside the new west-yard range (%s)" % str(t.global_position))
		_check(melee == null or t.global_position.distance_to(melee.global_position) > 100.0,
			"range targets are away from the melee dummy (%s vs %s)" % [str(t.global_position), str(melee.global_position)])
		_check(t.global_position.y < 300.0, "old south range lane has no live targets (%s)" % str(t.global_position))
	var old_clutter := 0
	for pr in r.map.props:
		var pp: Vector2 = pr.get("pos", Vector2.ZERO)
		if pp.x > 90 and pp.x < 340 and pp.y > 400 and pp.y < 450:
			if pr.get("kind", "") == "hay" or (pr.get("kind", "") == "model" and str(pr.get("m", "")) in ["sandbag", "ammobox", "firebarrel"]):
				old_clutter += 1
	_check(old_clutter == 0, "old south range scenery was moved out (%d left)" % old_clutter)
	var table_it := {}
	for it in r.interacts:
		if it.get("kind", "") == "range_table":
			table_it = it
	_check(not table_it.is_empty() and (table_it.pos as Vector2).distance_to(Raid.RANGE_TABLE_INTERACT) < 2.0,
		"range weapon table interact exists")
	var table_prop := false
	for pr in r.map.props:
		if pr.get("kind", "") == "model" and str(pr.get("m", "")) == "camptable" and (pr.pos as Vector2).distance_to(Raid.RANGE_TABLE_POS) < 2.0:
			table_prop = true
	_check(table_prop, "range weapon table model exists")
	if r.view3d:
		_check(r.view3d.training_nodes.size() == r.training_targets.size(),
			"3D dummies match the live targets (%d)" % r.view3d.training_nodes.size())

	if melee == null or ranges.is_empty():
		AutoTest.finish(1)
		return

	# ---- 1b. range weapon table: free test guns, removed on leaving the range
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 30})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.global_position = Vector2(200, 248)
	await AutoTest.frames(2)
	r.hud.hub_interact({"kind": "range_table", "pos": Raid.RANGE_TABLE_INTERACT, "label": "靶场武器台"})
	await AutoTest.frames(2)
	_check(r.hud.inv_ui is Dialog and (r.hud.inv_ui as Dialog).title == "靶场武器台",
		"range table opens the weapon dialog")
	if r.hud.inv_ui is Dialog:
		var dlg: Dialog = r.hud.inv_ui
		var pick := -1
		for i in dlg.options.size():
			if str(dlg.options[i][0]).begins_with(Items.name_of("mr3")):
				pick = i
				break
		_check(pick >= 0, "range dialog lists firearms")
		if pick >= 0:
			dlg.choose(pick)
	await AutoTest.frames(3)
	_check(r.range_test_weapon == "mr3", "choosing a gun in the table dialog equips it as test weapon")
	_check(p.weapon != null and p.weapon.id == "mr3" and p.slots[p.slot_i] == "mr3",
		"test weapon is held in the player slot")
	_check(Game.gear_weapon_id(0) == "kr7" and Game.gear_weapon_id(1) == "",
		"test weapon does not touch the real gear")
	_check(p.weapon != null and p.weapon.ammo == int(Items.get_def("mr3").get("mag", 5)),
		"test weapon comes with a full magazine")
	p.global_position = Vector2(300, 300)
	await AutoTest.frames(4)
	_check(r.range_test_weapon == "" and p.weapon != null and p.weapon.id == "kr7" and p.slots[p.slot_i] == "kr7",
		"leaving the range removes the test weapon and restores real gear")

	# ---- 2. unarmed left punch: damage number matches the fist damage
	_arm_empty()
	await _face(melee, 20.0)
	await AutoTest.seconds(0.2)
	_clear_numbers()
	var d0: float = melee.total_damage
	var h0: int = melee.hits
	p.melee_cd = 0.0
	p.test_fire = true
	await AutoTest.seconds(0.06)
	p.test_fire = false
	await AutoTest.frames(3)
	var fist_dmg: float = melee.total_damage - d0
	_check(melee.hits == h0 + 1, "left punch hits the melee dummy (%d -> %d)" % [h0, melee.hits])
	_check(fist_dmg > 10.0 and fist_dmg < 20.0, "fist damages the dummy (%.1f)" % fist_dmg)
	_check(_last_number() == str(int(round(fist_dmg))), "fist shows damage number '%s' (got '%s')" % [str(int(round(fist_dmg))), _last_number()])
	_check(melee.melee_react_style == "punch", "dummy plays a punch reaction")

	# ---- 3. charged right punch: harder hit, number equals the larger damage
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	p.cancel_melee_charge()
	await AutoTest.frames(2)
	d0 = melee.total_damage
	_clear_numbers()
	Input.action_press("aim")
	p._unhandled_input(_aim_event(true))
	await AutoTest.seconds(0.55)
	_check(p.melee_charging and p.melee_charge_k > 0.4, "right-click holds a charge (k=%.2f)" % p.melee_charge_k)
	Input.action_release("aim")
	p._unhandled_input(_aim_event(false))
	await AutoTest.frames(3)
	var charged_dmg: float = melee.total_damage - d0
	_check(charged_dmg > fist_dmg + 2.0, "charged punch hurts more (%.1f > %.1f)" % [charged_dmg, fist_dmg])
	_check(_last_number() == str(int(round(charged_dmg))), "charged punch shows its damage number ('%s' vs '%s')" % [str(int(round(charged_dmg))), _last_number()])

	# ---- 4. knife strike on the same dummy: knife damage and number
	Game.gear.w0 = Inventory.new_item("knife", 1, {"cond": 100.0})
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("knife", false, {})
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	await _face(melee, 26.0)
	await AutoTest.seconds(0.15)
	d0 = melee.total_damage
	_clear_numbers()
	p.melee()
	await AutoTest.frames(3)
	var knife_dmg: float = melee.total_damage - d0
	_check(knife_dmg > charged_dmg, "knife hurts more than fists (%.1f)" % knife_dmg)
	_check(_last_number() == str(int(round(knife_dmg))), "knife shows its damage number ('%s' vs '%s')" % [str(int(round(knife_dmg))), _last_number()])
	_check(melee.hp == melee.max_hp, "melee dummy never loses its stock health")

	# ---- 4b. half-circle auto-aim: a dummy 75° off the pointer still gets
	# picked and turns the swing, while one behind the 180° line does not.
	var home: Vector2 = melee.global_position
	_arm_empty()
	await AutoTest.seconds(0.3)
	p.global_position = home + Vector2(-6, -22)
	p.test_aim = p.global_position + Vector2(100, 0)
	await AutoTest.frames(2)
	var to_home: Vector2 = home - p.global_position
	_check(absf(p.aim_dir.angle_to(to_home)) > 0.8 and p.melee_target() == melee,
		"half-circle finds the dummy 75° off the pointer")
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	var side_hits: int = melee.hits
	var side_was_hit: Actor = p.melee()
	_check(side_was_hit == melee and melee.hits == side_hits + 1, "side swing hits the dummy")
	_check(p.aim_dir.dot(to_home.normalized()) > 0.999 and p.melee_face_lock > 0.0,
		"swing auto-turns the player toward the dummy")
	await AutoTest.frames(2)
	_check(p.aim_dir.dot(to_home.normalized()) > 0.999, "auto-facing holds through the swing even when the pointer stays right")
	await AutoTest.seconds(0.35)
	p.global_position = home + Vector2(6, -22)
	p.test_aim = p.global_position + Vector2(100, 0)
	await AutoTest.frames(2)
	_check(p.melee_target() == null, "dummy behind the 180° front line is not auto-targeted")

	# ---- 5. gun shot across the range: target takes damage, number pops
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 30})
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("kr7", false, {})
	p.weapon.ammo = 30
	p.weapon.trigger_was_down = false
	var tgt = ranges[2]
	p.global_position = tgt.global_position + Vector2(84, 0)
	p.test_aim = tgt.global_position + Vector2(0, -10)
	await AutoTest.seconds(0.25)
	d0 = tgt.total_damage
	_clear_numbers()
	var shots0: int = r.shots
	var res0: int = r.inv_count_caliber("762x39")
	p.test_aim_hold = true   # iron-sight shot: exact aim at the target, no hip spread
	p.test_fire = true
	await AutoTest.seconds(0.06)
	p.test_fire = false
	await AutoTest.seconds(0.35)
	var gun_dmg: float = tgt.total_damage - d0
	_check(r.shots > shots0, "gun fired at the range")
	_check(p.weapon.ammo == int(p.weapon.def.get("mag", 30)) and not p.weapon.is_reloading()
		and r.inv_count_caliber("762x39") == res0, "camp shooting uses infinite ammo and no reload/reserve")
	_check(gun_dmg > 5.0, "gunshot hits the range target (%.1f)" % gun_dmg)
	_check(_last_number() == str(int(round(gun_dmg))), "gunshot shows its damage number ('%s' vs '%s')" % [str(int(round(gun_dmg))), _last_number()])
	_check(tgt.hp == tgt.max_hp, "range target stays standing after gunfire")

	# ---- 5a. pointer on the target's torso pixel: the cursor snaps to the target
	# (not the ground behind it) and the shot really takes health off.
	# Use the northmost range target: the southern lane target sits at the exact grazing
	# line of a nearby wall top from the far camera, so a torso pixel can honestly hit the wall first.
	var rt = tgt
	for rr in ranges:
		if rr.global_position.y < rt.global_position.y:
			rt = rr
	tgt = rt
	var v: View3D = r.view3d
	_check(v != null, "camp uses the 3D view")
	if v != null:
		p.test_aim = Vector2.INF
		p.global_position = tgt.global_position + Vector2(56, 0)
		await AutoTest.seconds(0.35)
		var tpos: Vector2 = tgt.global_position
		var mp_t: Vector2 = v.cam.unproject_position(Vector3(tpos.x / View3D.PXM, 0.95, tpos.y / View3D.PXM))
		var s_t: Dictionary = v.cursor_surface(mp_t)
		_check(str(s_t.get("kind", "")) == "actor" and (s_t.get("raw", Vector2.ZERO) as Vector2).distance_to(tpos) < 4.0,
			"pointer on the target torso snaps to the target (kind=%s raw=%s want=%s)" % [str(s_t.get("kind", "")), str(s_t.get("raw", Vector2.ZERO)), str(tpos)])
		_check(float(s_t.get("h", -1.0)) > 0.5 and v.cursor_world(mp_t) != Vector2.ZERO,
			"target torso aim reads body height (h=%.2f)" % float(s_t.get("h", -1.0)))
		p.test_surface = s_t
		p.weapon.trigger_was_down = false
		p.weapon.cooldown = 0.0
		await AutoTest.frames(2)
		d0 = tgt.total_damage
		var h1: int = tgt.hits
		p.test_fire = true
		await AutoTest.seconds(0.06)
		p.test_fire = false
		await AutoTest.seconds(0.35)
		p.test_surface = {}
		var torso_dmg: float = tgt.total_damage - d0
		_check(tgt.hits == h1 + 1 and torso_dmg > 5.0,
			"shot at the target's torso pixel hits it (hits %d -> %d, dmg %.1f)" % [h1, tgt.hits, torso_dmg])

		# Pointer pixel overlap, not axis locking: the crossbar tip at the edge of the
		# dummy mesh is hit at its own pixel, while a pixel 0.32 m beside the torso (inside
		# the old 0.42 m lock radius but on empty air) must fall through to the ground.
		var t_mi: MeshInstance3D = null
		for tn in v.training_nodes:
			if tn.t == tgt:
				t_mi = tn.get("parts", {}).get("arm_r")
		_check(t_mi != null, "range target has a visible 3D mesh")
		if t_mi != null:
			# arm_r mesh is built around its own pivot (0.24, 1.27, 0): tip is +0.14 on local x.
			var arm3: Vector3 = t_mi.global_transform * Vector3(0.14, 0.0, 0.0)
			var arm_mp: Vector2 = v.cam.unproject_position(arm3)
			var s_arm: Dictionary = v.cursor_surface(arm_mp)
			var arm_want := Vector2(arm3.x * View3D.PXM, arm3.z * View3D.PXM)
			_check(str(s_arm.get("kind", "")) == "actor" and (s_arm.get("raw", Vector2.ZERO) as Vector2).distance_to(arm_want) < 6.0,
				"crossbar pixel hits the crossbar itself (kind=%s raw=%s want=%s)" % [str(s_arm.get("kind", "")), str(s_arm.get("raw", Vector2.ZERO)), str(arm_want)])
			p.test_surface = s_arm
			p.weapon.trigger_was_down = false
			p.weapon.cooldown = 0.0
			await AutoTest.frames(2)
			d0 = tgt.total_damage
			h1 = tgt.hits
			p.test_fire = true
			await AutoTest.seconds(0.06)
			p.test_fire = false
			await AutoTest.seconds(0.35)
			p.test_surface = {}
			_check(tgt.hits == h1 + 1 and tgt.total_damage > d0,
				"shot at the crossbar pixel hits the target (hits %d -> %d)" % [h1, tgt.hits])
		var to_t := Vector3(tpos.x / View3D.PXM, 1.0, tpos.y / View3D.PXM) - v.cam.global_position
		var lat := Vector3(-to_t.z, 0.0, to_t.x).normalized()
		var air3 := Vector3(tpos.x / View3D.PXM, 1.0, tpos.y / View3D.PXM) + lat * 0.32
		var air_mp: Vector2 = v.cam.unproject_position(air3)
		var s_air: Dictionary = v.cursor_surface(air_mp)
		_check(str(s_air.get("kind", "")) != "actor",
			"pixel beside the mesh is not locked to the target (kind=%s raw=%s)" % [str(s_air.get("kind", "")), str(s_air.get("raw", Vector2.ZERO))])
		p.test_aim_hold = false

	# ---- 5b. pointer surface: ground hit stops exactly under the cursor with a crater;
	# wall probe reads the real face height; bullets can scatter-ricochet off walls.
	if v != null:
		p.global_position = Vector2(200, 240)
		p.test_aim = Vector2.INF
		await AutoTest.seconds(0.35)
		# bare ground that is actually visible (not hidden behind a roof eave)
		var gp := Vector2.ZERO
		var gs := {}
		for cand: Vector2 in [Vector2(214, 248), Vector2(218, 244), Vector2(200, 256), Vector2(186, 248), Vector2(230, 250)]:
			var mp: Vector2 = v.cam.unproject_position(Vector3(cand.x / View3D.PXM, 0.0, cand.y / View3D.PXM))
			var s0: Dictionary = v.cursor_surface(mp)
			if str(s0.get("kind", "")) == "ground" and (s0.get("raw", Vector2.ZERO) as Vector2).distance_to(cand) < 4.0:
				gp = cand
				gs = s0
				break
		_check(not gs.is_empty(), "pointer on bare ground picks that point")
		p.test_surface = gs
		p.weapon.trigger_was_down = false
		p.weapon.cooldown = 0.0
		var marks0: int = v.fx.marks.total
		var holes0: int = v.fx.holes.total
		var blasts0: int = v.fx.shot_events
		r.bullets.list.clear()
		r.bullets.tracers.clear()
		p.test_fire = true
		await AutoTest.frames(2)
		p.test_fire = false
		var had_tracer: bool = not r.bullets.tracers.is_empty()
		await AutoTest.seconds(0.4)
		p.test_surface = {}
		await AutoTest.shot("hub_training_crater")
		_check(v.fx.marks.total >= marks0 + 6 and v.fx.holes.total == holes0,
			"cursor ground shot leaves a crater at the pointer (marks +%d holes +%d)" % [v.fx.marks.total - marks0, v.fx.holes.total - holes0])
		var last_shot: Dictionary = r.bullets.list.back() if not r.bullets.list.is_empty() else {}
		_check(not last_shot.is_empty() and str(last_shot.get("kind", "")) == "ground"
			and (last_shot.get("pos", Vector2.INF) as Vector2).distance_to(gp - Vector2(0, View3D.GUN_H)) < 8.0,
			"cursor ground shot lands at the pointer (%s pos=%s want=%s)" % [str(last_shot.get("kind", "")), str(last_shot.get("pos", Vector2.ZERO)), str(gp - Vector2(0, View3D.GUN_H))])
		_check(v.fx.shot_events >= blasts0 + 1, "firing spawns the new 3D muzzle blast")
		_check(had_tracer, "firing leaves a 3D tracer record for Fx3D")

		# wall probe: a real colliding wall cell with open cells below it; stand there and aim
		# at the face the camera can see
		var m := r.map
		var space2 := r.get_world_2d().direct_space_state
		var wall := Vector2i(-1, -1)
		var stand2 := Vector2i(-1, -1)
		for y in range(4, m.ch - 5):
			for x in range(6, m.cw - 6):
				if m.wall_at(Vector2i(x, y)) < 0 or m.windows.has(Vector2i(x, y)):
					continue
				var south := Vector2i(x, y + 1)
				if m.wall_at(south) >= 0 or m.is_solid(south):
					continue
				# exposed end of a wall run, so the collider really has a face at this cell
				if m.wall_at(Vector2i(x - 1, y)) >= 0 or m.wall_at(Vector2i(x + 1, y)) >= 0:
					continue
				if m.is_solid(Vector2i(x - 1, y)) or m.is_solid(Vector2i(x + 1, y)):
					continue
				if m.is_solid(Vector2i(x - 1, y + 1)) or m.is_solid(Vector2i(x + 1, y + 1)):
					continue
				var pq := PhysicsPointQueryParameters2D.new()
				pq.position = (Vector2(x, y) + Vector2(0.5, 0.5)) * MapData.CELL
				pq.collision_mask = Actor.LAYER_SOLID | Actor.LAYER_BULLET
				var ph := space2.intersect_point(pq, 12)
				var real := false
				for h in ph:
					if h.collider is CollisionObject2D and (int(h.collider.collision_layer) & Actor.LAYER_BULLET) != 0:
						var sc: Object = h.collider.shape_owner_get_owner(h.collider.shape_find_owner(int(h.shape)))
						var ssz: Vector2 = (sc.shape as RectangleShape2D).size if sc != null and sc.shape is RectangleShape2D else Vector2.ZERO
						# only a wall block about this one cell wide (not the middle of a long wall row)
						if ssz.x <= MapData.CELL + 1.0:
							real = true
						break
				if real:
					wall = Vector2i(x, y)
					stand2 = south
					break
			if wall.x >= 0:
				break
		_check(wall.x >= 0, "found a camp wall to probe")
		if wall.x >= 0:
			p.global_position = m.cell_center(stand2) + Vector2(0, 6)
			p.test_aim = Vector2.INF
			await AutoTest.seconds(0.4)
			# probe the wall face the camera is on (any other face would be hidden by the wall itself)
			var wc := (Vector2(wall) + Vector2(0.5, 0.5)) * MapData.CELL
			var cam_xz := Vector2(v.cam.global_position.x, v.cam.global_position.z) * View3D.PXM
			var wdir := cam_xz - wc
			var wr := Rect2(Vector2(wall) * MapData.CELL, Vector2.ONE * MapData.CELL)
			var wp := wc
			if absf(wdir.x) > absf(wdir.y):
				wp.x = wr.end.x if wdir.x > 0.0 else wr.position.x
			else:
				wp.y = wr.end.y if wdir.y > 0.0 else wr.position.y
			var mpw: Vector2 = v.cam.unproject_position(Vector3(wp.x / View3D.PXM, 1.6, wp.y / View3D.PXM))
			var ws: Dictionary = v.cursor_surface(mpw)
			_check(str(ws.get("kind", "")) == "wall" and wr.grow(4.0).has_point(ws.get("raw", Vector2.ZERO))
				and absf(float(ws.get("h", -1.0)) - 1.6) < 0.5,
				"pointer on a wall reads its face height (kind=%s h=%.2f raw=%s want=%s)" % [str(ws.get("kind", "")), float(ws.get("h", -1.0)), str(ws.get("raw", Vector2.ZERO)), str(wp)])

		# grazing ricochet (reference rule): a shallow hit on a wall bounces once;
		# a square hit and a shotgun pellet never bounce.
		var run_x := -1
		var run_end := -1
		var run_y := -1
		for yy in range(4, m.ch - 5):
			var xx := 6
			while xx < m.cw - 8:
				if m.wall_at(Vector2i(xx, yy)) < 0 or m.windows.has(Vector2i(xx, yy)):
					xx += 1
					continue
				var s := xx
				while xx < m.cw - 6 and m.wall_at(Vector2i(xx + 1, yy)) >= 0 and not m.windows.has(Vector2i(xx + 1, yy)):
					xx += 1
				var e := xx
				var clear_south := true
				for k in range(s, e + 1):
					var sc := Vector2i(k, yy + 1)
					if m.wall_at(sc) >= 0 or m.is_solid(sc):
						clear_south = false
						break
				if e - s >= 1 and clear_south:
					run_x = s
					run_end = e
					run_y = yy
					break
				xx += 1
			if run_x >= 0:
				break
		_check(run_x >= 0 and run_end - run_x >= 1, "found a wall run at least two cells long for the graze test")
		if run_x >= 0 and run_end - run_x >= 1:
			var face_y := (run_y + 1) * MapData.CELL
			var gdef := {"range": 180.0, "damage": 20.0, "pen": 1, "fx": "smg"}
			var graze_dir := Vector2(1.0, -tan(deg_to_rad(12.0))).normalized()
			var gstart := Vector2(run_x * MapData.CELL + 14.0, face_y + 2.0)
			r.bullets.list.clear()
			r.bullets.spawn(gstart, graze_dir, gdef, null, 0, 1.0, {})
			var gb: Dictionary = r.bullets.list.back() if not r.bullets.list.is_empty() else {}
			_check(not gb.is_empty() and int(gb.get("bounces", 0)) == 1,
				"shallow hit on a wall ricochets once (bounces=%d)" % int(gb.get("bounces", 0)))
			_check(not gb.is_empty() and (gb.get("dir", Vector2.ZERO) as Vector2).y > 0.05,
				"ricochet turns the bullet away from the wall (%s)" % str(gb.get("dir", Vector2.ZERO)))
			r.bullets.list.clear()
			r.bullets.spawn(gstart, Vector2(0.0, -1.0), gdef, null, 0, 1.0, {})
			var sb: Dictionary = r.bullets.list.back() if not r.bullets.list.is_empty() else {}
			_check(not sb.is_empty() and int(sb.get("bounces", 0)) == 0, "square wall hit never ricochets")
			r.bullets.list.clear()
			r.bullets.spawn(gstart, graze_dir, {"range": 180.0, "damage": 20.0, "pen": 1, "pellets": 8, "fx": "shotgun"}, null, 0, 1.0, {})
			var any_bounce := false
			for b in r.bullets.list:
				if int(b.get("bounces", 0)) > 0:
					any_bounce = true
			_check(not any_bounce, "shotgun pellets never ricochet")
		for b in r.bullets.list.duplicate():
			r.bullets.list.erase(b)

	# ---- 6. screenshot evidence of both areas
	_arm_empty()
	await _face(melee, 28.0)
	await AutoTest.seconds(0.3)
	await AutoTest.shot("hub_training_melee")
	p.global_position = Vector2(240, 248)
	p.test_aim = ranges[1].global_position + Vector2(0, -16)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("hub_training_range")

	AutoTest.log_msg("hub_training %s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)