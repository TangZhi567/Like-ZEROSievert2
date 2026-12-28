extends Node
## Camp attacks: both unarmed/knife melee (right-click click and charge) and
## shooting work in the hub just like in a raid.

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


func _now() -> float:
	return Game.ms() / 1000.0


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
	_check(r.is_hub(), "camp map is loaded")
	_check(not r.ui_open, "camp is in playable state")
	p.hp = 99999.0
	p.stamina = p.max_stamina
	p.test_aim = p.global_position + Vector2(80, 0)
	p.input_enabled = true
	p.test_fire = false

	# ---- 1. unarmed melee works in the hub: quick swing starts cooldown
	Game.gear.w0 = {}
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("", false, {})
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	p.test_move = Vector2.ZERO
	await AutoTest.frames(2)
	var st0 := p.stamina
	p.melee()
	_check(p.melee_cd > _now(), "unarmed melee in camp starts cooldown")
	_check(p.stamina < st0, "unarmed melee in camp spends stamina")
	_check(p.weapon == null, "still empty-handed after camp swing")
	await AutoTest.frames(2)
	var rig: Rig3D = r.view3d.rig_of(p) as Rig3D
	_check(rig != null and rig.strike >= 0.0 and rig.strike_kind == "punch",
		"camp unarmed swing plays the punch animation")

	# ---- 2. right-click charge melee works in the hub
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	await AutoTest.frames(2)
	Input.action_press("aim")
	p._unhandled_input(_aim_event(true))
	await AutoTest.seconds(0.4)
	_check(p.melee_charging and p.melee_charge_k > 0.2, "right-click holding charges in camp (%.2f)" % p.melee_charge_k)
	_check(rig != null and rig.charge > 0.2, "camp rig shows charge wind-up")
	Input.action_release("aim")
	p._unhandled_input(_aim_event(false))
	_check(not p.melee_charging and p.melee_cd > _now(), "releasing right click swings in camp")
	_check(p.melee_swing_charged, "camp charged release uses direct strike")
	await AutoTest.frames(2)

	# ---- 3. knife melee in the hub (right click) does not degrade the tool
	Game.gear.w0 = Inventory.new_item("knife", 1, {"cond": 100.0})
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("knife", false, {})
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	await AutoTest.frames(2)
	Input.action_press("aim")
	p._unhandled_input(_aim_event(true))
	await AutoTest.frames(2)
	Input.action_release("aim")
	p._unhandled_input(_aim_event(false))
	_check(p.melee_cd > _now(), "knife right click swings in camp")
	_check(rig != null and rig.held_melee == "knife" and rig.item_mi.mesh != null,
		"knife stays visible in camp hand")
	_check(absf(Items.cond_of(Game.gear.w0) - 100.0) < 0.01, "camp swing does not wear the knife")
	await AutoTest.frames(2)

	# ---- 4. shooting works in the hub: infinite ammo, no reload, no reserve spent
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 30})
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("kr7", false, {})
	p.weapon.ammo = 30
	p.weapon.trigger_was_down = false
	await AutoTest.frames(2)
	var shots0: int = r.shots
	var ammo0: int = p.weapon.ammo
	var reserve0: int = r.inv_count_caliber("762x39")
	p.test_fire = true
	await AutoTest.seconds(0.35)
	p.test_fire = false
	await AutoTest.frames(2)
	_check(r.shots > shots0, "gun fires in camp (shots %d -> %d)" % [shots0, r.shots])
	_check(p.weapon.ammo == ammo0 and not p.weapon.is_reloading() and r.inv_count_caliber("762x39") == reserve0,
		"camp shooting is infinite ammo with no reload/reserve spend (%d -> %d)" % [ammo0, p.weapon.ammo])

	# ---- 5. gun right click in camp stays aim, not melee
	p.melee_cd = 0.0
	Input.action_press("aim")
	p._unhandled_input(_aim_event(true))
	await AutoTest.seconds(0.1)
	_check(p.aiming and not p.melee_charging, "camp gun right click aims instead of charging")
	Input.action_release("aim")
	p._unhandled_input(_aim_event(false))
	await AutoTest.frames(2)

	AutoTest.log_msg("hub_attack %s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)