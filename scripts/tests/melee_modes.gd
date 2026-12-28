extends Node
## Unarmed punch, firearm butt strike, knife slash and pistol butt strike:
## distinct damage / reach / reactions, plus left click attacks with empty hands
## and no knife mesh during gun strikes.

var r: Raid
var p: Player
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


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


func run() -> void:
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 5121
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

	# ---- 1. empty hands: left click throws a punch (no weapon, no blade mesh)
	Game.gear.w0 = {}
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	_check(p.weapon == null, "both slots empty => weapon is null")
	_reset_target(target, 18.0)
	await AutoTest.seconds(0.15)
	var fist_stats := p._active_melee_stats()
	var hp0 := target.hp
	p.test_fire = true
	await AutoTest.seconds(0.06)
	p.test_fire = false
	await AutoTest.seconds(0.08)
	var fist_dmg := hp0 - target.hp
	_check(fist_dmg > 10.0 and fist_dmg < 20.0 and absf(fist_dmg - float(fist_stats.melee_damage)) < 0.2,
		"unarmed left click damage = %.1f (expect %.0f)" % [fist_dmg, float(fist_stats.melee_damage)])
	_check(target.melee_react_style == "punch", "unarmed reaction style = %s" % target.melee_react_style)
	_check(rig.strike_kind == "punch" and rig.held_melee == "" and rig.item_mi.mesh == null,
		"unarmed rig kind=%s melee='%s' item=%s" % [rig.strike_kind, rig.held_melee, str(rig.item_mi.mesh != null)])
	_check(rig.strike_left and p.melee_swing_left, "unarmed left click plays the left-fist punch")

	# ---- 2. firearm in hand: V is a butt strike, harder than a fist, gun stays
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 30})
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("kr7", false, {})
	p.weapon.ammo = 30
	_reset_target(target, 22.0)
	await AutoTest.seconds(0.15)
	var butt_stats := p._active_melee_stats()
	hp0 = target.hp
	p.melee()
	await AutoTest.seconds(0.08)
	var butt_dmg := hp0 - target.hp
	_check(absf(butt_dmg - float(butt_stats.melee_damage)) < 0.2,
		"gun butt damage = %.1f (expect %.0f)" % [butt_dmg, float(butt_stats.melee_damage)])
	_check(butt_dmg > float(fist_stats.melee_damage), "gun butt hits harder than fist")
	_check(target.melee_react_style == "butt", "gun reaction style = %s" % target.melee_react_style)
	_check(rig.g != null and rig.held_melee == "" and rig.item_mi.mesh == null,
		"gun butt keeps gun and shows no blade (g=%s held='%s' item=%s)" % [str(rig.g != null), rig.held_melee, str(rig.item_mi.mesh != null)])
	_check(rig.strike_kind == "butt", "gun rig strike kind = %s" % rig.strike_kind)

	# ---- 2b. pistol in hand: V also triggers a butt / grip strike
	Game.gear.w0 = Inventory.new_item("pm9", 1, {"ammo": 15})
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("pm9", false, {})
	p.weapon.ammo = 15
	_reset_target(target, 22.0)
	await AutoTest.seconds(0.15)
	hp0 = target.hp
	p.melee()
	await AutoTest.seconds(0.08)
	var pistol_dmg := hp0 - target.hp
	_check(pistol_dmg > float(fist_stats.melee_damage) and absf(pistol_dmg - float(butt_stats.melee_damage)) < 0.2,
		"pistol butt damage = %.1f (expect %.0f)" % [pistol_dmg, float(butt_stats.melee_damage)])
	_check(target.melee_react_style == "butt" and rig.strike_kind == "butt" and rig.g != null and rig.g.style == "pistol",
		"pistol V plays butt strike with pistol still in hand")

	# ---- 3. knife: wider reach and stronger than both hands/butt
	Game.gear.w1 = Inventory.new_item("knife", 1, {"cond": 100.0})
	r.sync_player_from_gear()
	p.slot_i = 1
	p.equip("knife", false, {})
	_reset_target(target, 38.0)
	await AutoTest.seconds(0.1)
	_check(p.melee_target() == null, "knife misses at 38 px")
	_reset_target(target, 31.0)
	await AutoTest.seconds(0.1)
	_check(p.melee_target() == target, "knife reaches 31 px (old 28 px limit)")
	_reset_target(target, 30.0)
	await AutoTest.seconds(0.15)
	var knife_stats: Dictionary = Items.get_def("knife")
	hp0 = target.hp
	p.melee()
	await AutoTest.seconds(0.08)
	var knife_dmg := hp0 - target.hp
	_check(knife_dmg > butt_dmg and absf(knife_dmg - float(knife_stats.melee_damage)) < 0.2,
		"knife damage = %.1f > butt %.1f" % [knife_dmg, butt_dmg])
	_check(target.melee_react_style == "stab", "knife reaction style = %s" % target.melee_react_style)
	_check(float(knife_stats.melee_reach) > float(butt_stats.melee_reach) and float(butt_stats.melee_reach) > float(fist_stats.melee_reach),
		"reach knife %.0f > butt %.0f > fist %.0f" % [float(knife_stats.melee_reach), float(butt_stats.melee_reach), float(fist_stats.melee_reach)])
	_check(rig.strike_kind == "tool" and rig.held_melee == "knife" and rig.item_mi.mesh != null,
		"knife rig kind=%s held='%s' blade=%s" % [rig.strike_kind, rig.held_melee, str(rig.item_mi.mesh != null)])

	AutoTest.log_msg("melee_modes %s fist=%.0f/%.0f butt=%.0f/%.0f knife=%.0f/%.0f (%d problems)" % [
		"PASS" if bad == 0 else "FAIL",
		float(fist_stats.melee_damage), float(fist_stats.melee_reach),
		float(butt_stats.melee_damage), float(butt_stats.melee_reach),
		float(knife_stats.melee_damage), float(knife_stats.melee_reach), bad])
	AutoTest.finish(0 if bad == 0 else 1)