extends Node
## Regression for equipped hand tools. This deliberately checks the route from an
## empty firearm to a tool, condition loss, distinct stats, and the fist fallback.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _near_raider(r: Raid, p: Vector2) -> Raider:
	var out: Raider = null
	for e in r.enemies:
		if e is Raider and e.team == 1 and not e.dead:
			var a: Raider = e
			# Keep the demonstration target inside the calibrated knife reach.
			a.global_position = p + Vector2(24, 0)
			a.target = r.player
			a.state = Raider.S.COMBAT
			a.aim_dir = Vector2.RIGHT
			if out == null:
				out = a
			else:
				a.global_position = p + Vector2(400, 400)
	return out


func _reset_target(r: Raid, target: Raider, distance: float) -> void:
	target.dead = false
	target.hp = target.max_hp
	target.hitbox.collision_layer = Actor.LAYER_ACTOR
	target.body.visible = true
	target.arms.visible = true
	target.gun.visible = true
	target.global_position = r.player.global_position + Vector2(distance, 0)
	target.target = r.player
	target.state = Raider.S.COMBAT
	target.aim_dir = Vector2.RIGHT
	r._sorted_f = -100
	r.player.test_aim = target.global_position + Vector2(0, -8)


func _equip_tool(r: Raid, target: Raider, id: String, distance: float) -> void:
	Game.gear.w1 = Inventory.new_item(id, 1, {"cond": 100.0})
	r.sync_player_from_gear()
	r.player.slot_i = 1
	r.player.equip(id, false, {})
	r.player.melee_cd = 0.0
	_reset_target(r, target, distance)


func _demo_tool(r: Raid, target: Raider, id: String, label: String, distance: float) -> bool:
	_equip_tool(r, target, id, distance)
	if OS.get_cmdline_user_args().has("--melee-demo"):
		r.hud.toast(label, 2.4)
		await AutoTest.seconds(2.5)
	var hp0 := target.hp
	r.player.melee_cd = 0.0
	r.player.test_aim = target.global_position + Vector2(0, -8)
	var hit := r.player.melee()
	await AutoTest.seconds(0.08)
	return hit == target and target.hp < hp0


func run() -> void:
	var demo_hold := OS.get_cmdline_user_args().has("--melee-demo")
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 5121
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.7)
	var r := _scene_raid()
	# The close-up recording is intentionally tighter than normal play so the
	# hand, tool head and opponent recoil can be inspected frame by frame. It is
	# limited to this isolated demo and never changes the shipped camera.
	if demo_hold and r.view3d:
		r.view3d.step_back = 0.58
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	r.player.hp = 99999.0

	# Put an empty firearm in the active slot and a fresh knife in the other one.
	Game.gear.w0 = Inventory.new_item("pm9", 1, {"ammo": 0})
	Game.gear.w1 = Inventory.new_item("knife", 1, {"cond": 100.0})
	r.sync_player_from_gear()
	r.player.slot_i = 0
	r.player.equip("pm9", false, {})
	r.player.weapon.ammo = 0
	var target := _near_raider(r, r.player.global_position)
	if target == null:
		AutoTest.log_msg("no raider")
		AutoTest.finish(1)
		return
	r.player.test_aim = target.global_position + Vector2(0, -8)
	await AutoTest.seconds(0.1)
	var firearm_empty: bool = r.player.weapon.ammo == 0 and not bool(r.player.weapon.def.get("melee", false))
	if demo_hold:
		r.hud.toast("演示 1/7：当前枪械弹匣已打空，另一槽位携带野外直刀", 2.6)
		await AutoTest.seconds(2.8)
	# The emergency V path must select the carried object instead of punching.
	var quick_switch := r.player.switch_to_empty_melee()
	var knife_ready: bool = quick_switch and bool(r.player.weapon.def.get("melee", false)) and r.player.weapon.id == "knife"
	if not demo_hold:
		await AutoTest.shot("knife")
	if demo_hold:
		r.hud.toast("演示 2/7：按 V 后切换到野外直刀", 2.6)
		await AutoTest.seconds(2.8)
	# The visual reach cue and the gameplay query must share the same boundary.
	# At 31 px the calibrated 28 px knife cannot reach the target.
	var knife_origin := r.player.global_position
	target.global_position = knife_origin + Vector2(31, 0)
	r.player.test_aim = target.global_position + Vector2(0, -8)
	var knife_far: bool = r.player.melee_target() == null
	target.global_position = knife_origin + Vector2(24, 0)
	r.player.test_aim = target.global_position + Vector2(0, -8)
	var c0 := Items.cond_of(Game.gear.w1)
	var hit := r.player.melee()
	await AutoTest.seconds(0.05)
	var knife_worn := Items.cond_of(Game.gear.w1) < c0
	var knife_react := target.melee_react_style == "stab"
	if demo_hold:
		r.hud.toast("演示 3/7：直刀前刺命中，耐久从 %.0f%% 降到 %.0f%%" % [c0, Items.cond_of(Game.gear.w1)], 2.6)
		await AutoTest.seconds(2.8)
	AutoTest.log_msg("empty firearm=%s switched_to_knife=%s knife_far_misses=%s hit=%s knife_react=%s cond %.1f->%.1f" % [firearm_empty, knife_ready, knife_far, hit == target, knife_react, c0, Items.cond_of(Game.gear.w1)])

	# A hatchet must use a downward chop and make the target react as a chop.
	var hatchet_hit := await _demo_tool(r, target, "hatchet", "演示 4/7：短柄斧从上往下劈，目标右侧下沉", 26.0)
	var hatchet_react := target.melee_react_style == "chop"
	if demo_hold:
		await AutoTest.seconds(0.5)

	# A crowbar must have different reach/damage/noise and be usable from the same slot.
	_equip_tool(r, target, "crowbar", 30.0)
	var crowbar_stats: bool = float(r.player.weapon.def.get("melee_damage", 0)) > float(Items.get_def("knife").get("melee_damage", 0))
	if demo_hold:
		r.hud.toast("演示 5/7：撬棍横向甩击，目标双臂外张", 2.4)
		await AutoTest.seconds(2.5)
	var hp0 := target.hp
	r.player.melee_cd = 0.0
	r.player.test_aim = target.global_position + Vector2(0, -8)
	r.player.melee()
	await AutoTest.seconds(0.08)
	var hit_harder := target.hp < hp0
	var crowbar_react := target.melee_react_style == "swing"
	if demo_hold:
		r.hud.toast("撬棍已横向甩过，目标受击姿态同步", 1.8)
		await AutoTest.seconds(1.9)

	# A shovel is a low forward push with a longer reach and a push reaction.
	var shovel_hit := await _demo_tool(r, target, "shovel", "演示 6/7：工兵铲低位前推，目标后仰击退", 34.0)
	var shovel_react := target.melee_react_style == "push"
	if demo_hold:
		await AutoTest.seconds(0.5)

	# At zero condition the item stays equipped, but the attack becomes a small fist hit.
	Game.gear.w1.data.cond = 0.0
	r.sync_player_from_gear()
	r.player.slot_i = 1
	r.player.equip("crowbar", false, {})
	r.player.melee_cd = 0.0
	# Reuse the same enemy even if the crowbar's first hit killed it. The test
	# restores only this isolated enemy, without touching any saved player state.
	var fallback_target: Raider = target
	fallback_target.dead = false
	fallback_target.hp = fallback_target.max_hp
	fallback_target.hitbox.collision_layer = Actor.LAYER_ACTOR
	fallback_target.body.visible = true
	fallback_target.arms.visible = true
	fallback_target.gun.visible = true
	fallback_target.global_position = r.player.global_position + Vector2(20, 0)
	fallback_target.target = r.player
	fallback_target.state = Raider.S.COMBAT
	fallback_target.aim_dir = Vector2.RIGHT
	r._sorted_f = -100
	r.player.test_aim = fallback_target.global_position + Vector2(0, -8)
	if demo_hold:
		r.hud.toast("演示 7/7：撬棍耐久为 0，攻击时只保留低伤害拳头兜底", 2.4)
		await AutoTest.seconds(2.6)
	await AutoTest.seconds(0.1)
	var fist_hp := fallback_target.hp
	var prompt := r.player.melee_target() == fallback_target
	var attack := r.player.melee()
	await AutoTest.seconds(0.05)
	var fallback_small := fallback_target.hp < fist_hp and fallback_target.hp > fist_hp - 25.0
	if demo_hold:
		r.hud.toast("拳头兜底已生效，近战物体仍需回营维修", 2.4)
		await AutoTest.seconds(2.6)
	AutoTest.log_msg("hatchet_hit=%s hatchet_react=%s crowbar_stats=%s damage_landed=%s crowbar_react=%s shovel_hit=%s shovel_react=%s broken_fist_fallback=%s prompt=%s attack=%s hp %.1f->%.1f" % [hatchet_hit, hatchet_react, crowbar_stats, hit_harder, crowbar_react, shovel_hit, shovel_react, fallback_small, prompt, attack == fallback_target, fist_hp, fallback_target.hp])
	var ok := firearm_empty and knife_ready and knife_far and hit == target and knife_worn and knife_react and hatchet_hit and hatchet_react and crowbar_stats and hit_harder and crowbar_react and shovel_hit and shovel_react and fallback_small
	if demo_hold:
		await AutoTest.seconds(0.5)
	AutoTest.finish(0 if ok else 1)
