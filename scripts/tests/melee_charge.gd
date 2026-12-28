extends Node
## Right mouse button melee: quick click strikes immediately, holding charges
## up to a stronger release, with empty hands and with a knife. A firearm
## still uses right mouse for precision aim, and the old swing-range overlay
## lines are gone.

var r: Raid
var p: Player
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _aim_event(pressed: bool) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = "aim"
	ev.pressed = pressed
	return ev


func _fire_event(pressed: bool) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = "fire"
	ev.pressed = pressed
	return ev


func _press_aim() -> void:
	Input.action_press("aim")
	p._unhandled_input(_aim_event(true))


func _release_aim() -> void:
	Input.action_release("aim")
	p._unhandled_input(_aim_event(false))


func _press_fire() -> void:
	Input.action_press("fire")
	p._unhandled_input(_fire_event(true))


func _release_fire() -> void:
	Input.action_release("fire")
	p._unhandled_input(_fire_event(false))


func _reset_target(t: Raider, dist: float) -> void:
	t.dead = false
	t.hp = t.max_hp
	t.armor = {}
	t.hitbox.collision_layer = Actor.LAYER_ACTOR
	t.global_position = p.global_position + Vector2(dist, 0)
	t.target = p
	t.state = Raider.S.COMBAT
	t.aim_dir = Vector2.RIGHT
	p.test_aim = t.global_position + Vector2(0, -8)
	r._sorted_f = -100
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	p.cancel_melee_charge()


func run() -> void:
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 5217
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.8)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r == null:
		AutoTest.log_msg("no raid")
		AutoTest.finish(1)
		return
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	p = r.player
	p.hp = 99999.0
	var target: Raider = null
	for e in r.enemies:
		if e is Raider and e.team == 1:
			if target == null:
				target = e
			else:
				e.global_position = p.global_position + Vector2(400, 400)
	var rig: Rig3D = r.view3d.rig_of(p) as Rig3D
	_check(target != null and rig != null, "target and rig exist")
	if target == null or rig == null:
		AutoTest.finish(1)
		return

	# ---- 0. no attack-range overlay cue is drawn or exposed any more
	_check(not r.view3d.has_method("melee_swing") and r.view3d.get("melee_swings") == null,
		"swing range overlay cues removed")

	# ---- 0b. charge wind-up path: elbow bends first, hand arcs back later; the
	# IK pole never lines up with the shoulder-hand axis (which used to flip the
	# elbow and twist the upper arm late in the hold).
	for sd: float in [-1.0, 1.0]:
		var worst := 0.0
		for i in 21:
			var u := float(i) / 20.0
			var h := Rig3D._charge_hand_offset(sd, u).normalized()
			var pl := Rig3D._charge_pole(sd, u).normalized()
			worst = maxf(worst, absf(h.dot(pl)))
		_check(worst < 0.9, "charge pole stays off the arm axis (side %.0f worst dot %.2f)" % [sd, worst])
		_check(Rig3D._charge_hand_offset(sd, 0.35).z > Rig3D._charge_hand_offset(sd, 0.0).z,
			"charge fist stays forward while the elbow bends back")
		_check(Rig3D._charge_hand_offset(sd, 0.82).z < Rig3D._charge_hand_offset(sd, 0.35).z,
			"charge fist moves back only after the elbow leads")
	_check(Rig3D._charge_hand_offset(-1.0, 1.0).is_equal_approx(Vector3(-0.11, 0.08, -0.17)),
		"right charge end pose matches the charged swing wind")
	_check(Rig3D._charge_hand_offset(1.0, 1.0).is_equal_approx(Vector3(0.11, 0.08, -0.17)),
		"left charge end pose mirrors the charged swing wind")

	# ---- 1. empty hands, quick right click: strikes at once with base fist damage
	Game.gear.w0 = {}
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	_check(p.weapon == null, "both slots empty => weapon is null")
	var fist: Dictionary = p._active_melee_stats()
	_reset_target(target, 16.0)
	await AutoTest.seconds(0.15)
	var hp0 := target.hp
	_press_aim()
	await AutoTest.seconds(0.04)
	_check(p.melee_charging and p.melee_charge_k < 0.2, "quick click charges only briefly (%.2f)" % p.melee_charge_k)
	_check(not p.aiming, "unarmed right click is not precision aim")
	hp0 = target.hp
	_release_aim()
	await AutoTest.seconds(0.1)
	var fist_quick := hp0 - target.hp
	_check(absf(fist_quick - float(fist.melee_damage)) < 0.4,
		"quick right click damage = %.1f (expect %.0f)" % [fist_quick, float(fist.melee_damage)])
	_check(target.melee_react_style == "punch", "quick click reaction = %s" % target.melee_react_style)
	_check(not p.melee_charging and p.melee_charge_k == 0.0, "charge cleared after release")
	_check(not p.melee_swing_charged, "quick click swing is not flagged as charged release")
	_check(not p.melee_swing_left and not rig.strike_left, "right click swings the right fist")

	# ---- 1L. empty hands, left click / left hold: mirrored left-fist punch
	_reset_target(target, 16.0)
	await AutoTest.seconds(0.15)
	hp0 = target.hp
	_press_fire()
	await AutoTest.seconds(0.04)
	_check(p.melee_charging and p.melee_charge_left and p.melee_charge_k < 0.2,
		"left quick click charges left fist briefly (%.2f)" % p.melee_charge_k)
	_check(rig.charge_left, "rig shows left-fist wind-up flag while holding left")
	_check(not p.aiming, "unarmed left click is not precision aim")
	_release_fire()
	await AutoTest.seconds(0.1)
	var left_quick := hp0 - target.hp
	_check(absf(left_quick - float(fist.melee_damage)) < 0.4,
		"quick left click damage = %.1f (expect %.0f)" % [left_quick, float(fist.melee_damage)])
	_check(p.melee_swing_left and rig.strike_left, "left click flags the left-fist swing")
	_check(rig.strike_kind == "punch" and rig.held_melee == "", "left fist stays a bare-hand punch")

	_reset_target(target, 16.0)
	await AutoTest.seconds(0.15)
	_press_fire()
	await AutoTest.seconds(0.25)
	_check(p.melee_charging and p.melee_charge_left and rig.charge > 0.1 and rig.charge_left,
		"holding left winds up the left fist (%.2f)" % rig.charge)
	# Pressing the other mouse button must not steal or cancel the active charge.
	Input.action_press("aim")
	p._unhandled_input(_aim_event(true))
	_check(p.melee_charging and p.melee_charge_left, "right press does not replace left charge")
	Input.action_release("aim")
	p._unhandled_input(_aim_event(false))
	_check(p.melee_charging and p.melee_charge_left, "right release does not fire left charge")
	await AutoTest.seconds(0.85)
	_check(p.melee_charge_k >= 0.999 and rig.charge_left, "left charge fills to max")
	hp0 = target.hp
	_release_fire()
	_check(p.melee_swing_charged and p.melee_swing_left, "charged left release skips second wind-up")
	await AutoTest.seconds(0.05)
	_check(rig.strike >= 0.0 and rig.strike_charged and rig.strike_left, "rig left swing carries charged flag")
	await AutoTest.seconds(0.05)
	var left_heavy := hp0 - target.hp
	var expected_left_heavy := float(fist.melee_damage) * (1.0 + Player.MELEE_CHARGE_MAX_BONUS)
	_check(absf(left_heavy - expected_left_heavy) < 0.5,
		"charged left fist damage = %.1f (expect %.1f)" % [left_heavy, expected_left_heavy])
	_check(left_heavy > left_quick * 1.5, "charged left fist %.1f much harder than quick %.1f" % [left_heavy, left_quick])

	# ---- 2. empty hands, hold right: wind-up pose builds, release hits harder
	_reset_target(target, 16.0)
	await AutoTest.seconds(0.15)
	_press_aim()
	await AutoTest.seconds(0.25)
	_check(p.melee_charging and not p.aiming, "holding right keeps charge and not aim")
	_check(rig.charge > 0.1 and rig.charge < 0.85, "rig charge winds up at %.2f" % rig.charge)
	_check(p.melee_charge_k > 0.1 and p.melee_charge_k < 0.8, "charge ratio mid-hold = %.2f" % p.melee_charge_k)
	await AutoTest.seconds(0.85)
	_check(p.melee_charge_k >= 0.999, "charge fills to max (%.2f)" % p.melee_charge_k)
	_check(rig.charge >= 0.99, "rig holds full wind-up (%.2f)" % rig.charge)
	# Sample the elbow while the hold builds to full: a pole/axis alignment
	# flip used to move it ~0.2 m in one step and twist the upper arm.
	_reset_target(target, 16.0)
	await AutoTest.seconds(0.15)
	_press_aim()
	var prev_elbow := rig.sk.get_bone_pose_position(Rig3D.P.FORE_R)
	var max_elbow_step := 0.0
	for i in 23:
		await AutoTest.seconds(0.04)
		var elbow_pos := rig.sk.get_bone_pose_position(Rig3D.P.FORE_R)
		max_elbow_step = maxf(max_elbow_step, elbow_pos.distance_to(prev_elbow))
		prev_elbow = elbow_pos
	_check(max_elbow_step < 0.10, "charge elbow/arm moves smoothly (max step %.3f)" % max_elbow_step)
	_check(p.melee_charge_k >= 0.999, "second hold fills to max (%.2f)" % p.melee_charge_k)
	_reset_target(target, 16.0)
	await AutoTest.seconds(0.15)
	_press_aim()
	await AutoTest.seconds(0.25)
	await AutoTest.seconds(0.85)
	hp0 = target.hp
	_release_aim()
	_check(p.melee_swing_charged, "charged release is flagged so the swing skips the second wind-up")
	await AutoTest.seconds(0.05)
	_check(rig.strike >= 0.0 and rig.strike_charged, "rig swing carries charged flag (strike %.2f)" % rig.strike)
	await AutoTest.seconds(0.05)
	var fist_heavy := hp0 - target.hp
	var expected_heavy := float(fist.melee_damage) * (1.0 + Player.MELEE_CHARGE_MAX_BONUS)
	_check(absf(fist_heavy - expected_heavy) < 0.5,
		"charged fist damage = %.1f (expect %.1f)" % [fist_heavy, expected_heavy])
	_check(fist_heavy > fist_quick * 1.5, "charged fist %.1f much harder than quick %.1f" % [fist_heavy, fist_quick])
	_check(target.melee_react_style == "punch", "charged fist reaction = %s" % target.melee_react_style)
	_check(rig.held_melee == "" and rig.item_mi.mesh == null, "charged fist still shows no blade")
	_check(not p.melee_swing_left and not rig.strike_left, "right charge swings the right fist")
	_check(not p.melee_charging, "release ends charging state")

	# ---- 3. firearm in hand: right click stays precision aim, never a fist
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 30})
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("kr7", false, {})
	p.weapon.ammo = 30
	_reset_target(target, 26.0)
	await AutoTest.seconds(0.1)
	hp0 = target.hp
	_press_aim()
	await AutoTest.seconds(0.15)
	_check(p.aiming, "holding right with a gun still precision-aims")
	_check(not p.melee_charging and p.melee_charge_k == 0.0, "gun right click does not charge melee")
	_check(absf(target.hp - hp0) < 0.01, "gun right click does not punch")
	_release_aim()
	await AutoTest.seconds(0.08)
	_check(absf(target.hp - hp0) < 0.01 and not p.melee_charging, "gun right release stays non-melee")

	# ---- 4. knife in hand: right click swings the visible knife, charge applies
	Game.gear.w1 = Inventory.new_item("knife", 1, {"cond": 100.0})
	r.sync_player_from_gear()
	p.slot_i = 1
	p.equip("knife", false, {})
	var knife: Dictionary = Items.get_def("knife")
	_reset_target(target, 30.0)
	await AutoTest.seconds(0.15)
	_check(rig.held_melee == "knife" and rig.item_mi.mesh != null and rig.strike_kind == "tool",
		"knife is visible in hand before swing")
	hp0 = target.hp
	_press_aim()
	await AutoTest.seconds(0.04)
	_check(p.melee_charging and not p.aiming, "knife right click charges (not aim)")
	_release_aim()
	await AutoTest.seconds(0.1)
	var knife_quick := hp0 - target.hp
	_check(absf(knife_quick - float(knife.melee_damage)) < 0.4,
		"quick knife right click damage = %.1f (expect %.0f)" % [knife_quick, float(knife.melee_damage)])
	_check(target.melee_react_style == "stab", "quick knife reaction = %s" % target.melee_react_style)

	_reset_target(target, 30.0)
	await AutoTest.seconds(0.15)
	_press_aim()
	await AutoTest.seconds(0.55)
	_check(rig.charge > 0.45 and rig.held_melee == "knife" and rig.item_mi.mesh != null,
		"knife wind-up holds visible blade at charge %.2f" % rig.charge)
	await AutoTest.seconds(0.6)
	_check(p.melee_charge_k >= 0.999 and rig.charge >= 0.99, "knife charge fills to max")
	hp0 = target.hp
	_release_aim()
	_check(p.melee_swing_charged, "charged knife release is flagged to skip the second wind-up")
	await AutoTest.seconds(0.05)
	_check(rig.strike >= 0.0 and rig.strike_charged, "knife rig swing carries charged flag")
	await AutoTest.seconds(0.05)
	var knife_heavy := hp0 - target.hp
	var expected_knife := float(knife.melee_damage) * (1.0 + Player.MELEE_CHARGE_MAX_BONUS)
	_check(absf(knife_heavy - expected_knife) < 0.5,
		"charged knife damage = %.1f (expect %.1f)" % [knife_heavy, expected_knife])
	_check(knife_heavy > knife_quick * 1.5, "charged knife %.1f much harder than quick %.1f" % [knife_heavy, knife_quick])
	_check(target.melee_react_style == "stab", "charged knife reaction = %s" % target.melee_react_style)
	_check(rig.held_melee == "knife" and rig.item_mi.mesh != null, "charged knife keeps blade in hand")

	Input.action_release("aim")
	AutoTest.log_msg("melee_charge %s fist R %.0f->%.0f L %.0f->%.0f knife %.0f->%.0f (%d problems)" % [
		"PASS" if bad == 0 else "FAIL", fist_quick, fist_heavy, left_quick, left_heavy, knife_quick, knife_heavy, bad])
	AutoTest.finish(0 if bad == 0 else 1)