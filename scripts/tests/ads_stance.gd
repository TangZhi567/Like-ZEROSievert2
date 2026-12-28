extends Node
## Iron-sight aiming and firearm butt strike:
## - camp firearm is hip-ready (two-handed), holding right raises it smoothly to ADS
## - ADS shrinks the reticle ring, adds four cross ticks, and slows movement
## - releasing right lowers smoothly back to hip; pistol stays two-handed
## - V with any firearm plays the butt strike while keeping the gun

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


func _equip(id: String) -> void:
	Game.gear.w0 = Inventory.new_item(id, 1, {"ammo": 60})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip(id, false, {})
	p.weapon.ammo = int(p.weapon.def.get("mag", 10)) * 2
	p.melee_cd = 0.0
	p.cancel_melee_charge()
	p.test_fire = false
	p.test_move = Vector2.ZERO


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
	if r.hud:
		r.hud._show_map(false)
		if r.hud.inv_ui != null:
			r.hud.inv_ui.close()
	p.hp = 99999.0
	p.global_position = Vector2(200, 248)
	var target = null
	for t in r.training_targets:
		if is_instance_valid(t) and not t.dead and t.target_kind != "melee":
			target = t
			break
	_check(target != null, "range target exists for aiming view")
	if target != null:
		p.test_aim = target.global_position + Vector2(0, -12)
	await AutoTest.seconds(0.25)
	var rig: Rig3D = r.view3d.rig_of(p) as Rig3D
	_check(rig != null, "player Rig3D exists")
	if rig == null:
		AutoTest.finish(1)
		return

	for id in ["kr7", "pm9", "mr3"]:
		_equip(id)
		await AutoTest.seconds(0.95)      # let the look-ahead camera settle before comparing the crosshair anchor
		var hip_deg: float = p.aim_spread_deg(0.0)
		var ads_deg: float = p.aim_spread_deg(1.0)
		_check(hip_deg > ads_deg + 0.1, "%s hip spread %.2f > ADS %.2f" % [id, hip_deg, ads_deg])
		_check(rig.stance == Rig3D.READY, "%s in camp is hip-ready (%d)" % [id, rig.stance])
		_check(p.aim_k < 0.05 and rig.aim_k < 0.1, "%s starts lowered (aim %.2f / rig %.2f)" % [id, p.aim_k, rig.aim_k])
		var hip_r: float = p.reticle_radius()
		var hip_scr: Vector2 = r.hud._aim_screen(p.aim_point)
		var hip_speed: float = p.current_speed()
		var hip_y: float = rig.g_pos.y

		Input.action_press("aim")
		p._unhandled_input(_aim_event(true))
		await AutoTest.seconds(0.06)
		var mid_r: float = p.reticle_radius()
		_check(p.aim_k > 0.05 and p.aim_k < 0.98, "%s aim blends smoothly (k=%.2f)" % [id, p.aim_k])
		_check(mid_r < hip_r - 0.2, "%s reticle shrinks during the raise (%.1f -> %.1f)" % [id, hip_r, mid_r])
		if id == "kr7":
			await AutoTest.shot("raising")
		await AutoTest.seconds(0.32)
		_check(p.aiming and p.aim_k > 0.95, "%s holds iron sights (aiming=%s k=%.2f)" % [id, str(p.aiming), p.aim_k])
		_check(rig.stance == Rig3D.AIM and rig.aim_k > 0.85, "%s rig is shouldered (stance=%d k=%.2f)" % [id, rig.stance, rig.aim_k])
		var ads_r: float = p.reticle_radius()
		_check(ads_r < hip_r - 0.8, "%s ADS reticle tightens (%.1f -> %.1f)" % [id, hip_r, ads_r])
		var ads_scr: Vector2 = r.hud._aim_screen(p.aim_point)
		_check(hip_scr.distance_to(ads_scr) < 1.2, "%s crosshair stays put while raising (%.1f,%.1f -> %.1f,%.1f)" % [id, hip_scr.x, hip_scr.y, ads_scr.x, ads_scr.y])
		var ads_speed: float = p.current_speed()
		_check(ads_speed <= hip_speed * 0.45, "%s ADS slows movement (%.1f -> %.1f)" % [id, hip_speed, ads_speed])
		_check(rig.g_pos.y > hip_y + 0.06, "%s gun raises toward the eye (%.3f -> %.3f)" % [id, hip_y, rig.g_pos.y])
		if id == "kr7":
			await AutoTest.shot("kr7_ads")
		elif id == "pm9":
			await AutoTest.shot("pm9_ads")
		elif id == "mr3":
			await AutoTest.shot("mr3_ads")

		# release: back to hip-ready
		Input.action_release("aim")
		p._unhandled_input(_aim_event(false))
		await AutoTest.seconds(0.35)
		_check(not p.aiming and p.aim_k < 0.05, "%s releases ADS (k=%.2f)" % [id, p.aim_k])
		_check(rig.stance == Rig3D.READY and rig.aim_k < 0.12, "%s rig lowers back to hip (k=%.2f)" % [id, rig.aim_k])

	# ---- butt strike in camp: V keeps the gun and swings the stock
	_equip("kr7")
	await AutoTest.seconds(0.3)
	var ev := InputEventAction.new()
	ev.action = "melee"
	ev.pressed = true
	p.global_position = target.global_position + Vector2(-24, 0) if target != null else Vector2(200, 248)
	if target != null:
		p.test_aim = target.global_position + Vector2(0, -10)
	await AutoTest.frames(3)
	p.melee_cd = 0.0
	p.stamina = p.max_stamina
	p._unhandled_input(ev)
	await AutoTest.seconds(0.1)
	_check(p.gun_butt_active(), "V starts a firearm butt strike")
	_check(rig.strike >= 0.0 and rig.strike_kind == "butt", "rig plays butt strike (kind=%s strike=%.2f)" % [rig.strike_kind, rig.strike])
	_check(rig.g != null and rig.held_melee == "" and rig.item_mi.mesh == null, "butt strike keeps the gun and shows no blade")
	await AutoTest.shot("butt_swing")
	await AutoTest.seconds(0.7)
	_check(not p.gun_butt_active(), "butt strike finishes and control returns")

	# ---- ADS pauses during butt strike and resumes if right is still held
	_equip("pm9")
	await AutoTest.seconds(0.25)
	Input.action_press("aim")
	p._unhandled_input(_aim_event(true))
	await AutoTest.seconds(0.3)
	_check(p.aiming and p.aim_k > 0.9, "pistol ADS engaged before V")
	p.melee_cd = 0.0
	p._unhandled_input(ev)
	await AutoTest.seconds(0.05)
	_check(not p.aiming, "butt strike pauses ADS")
	_check(rig.strike_kind == "butt" and rig.g.style == "pistol", "pistol V still uses the butt strike")
	await AutoTest.seconds(0.8)
	_check(p.aiming and p.aim_k > 0.8, "holding right re-enters ADS after the strike")
	Input.action_release("aim")
	p._unhandled_input(_aim_event(false))
	await AutoTest.seconds(0.25)

	AutoTest.log_msg("ads_stance %s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)