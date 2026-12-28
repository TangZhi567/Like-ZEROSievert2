extends Node
## Weapon attachments + skill tree: stats, UI screenshots, in-raid firing with a modded gun.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(5)
	var r := _scene_raid()
	var w: Dictionary = Game.gear.w0
	var base := Gunsmith.build_def("kr7", {})
	# give mods
	for id in ["opt_4x", "muz_sup762", "grip_v", "mag_kr45", "stock_tac", "opt_rd", "muz_brake"]:
		if Game.pockets.add(id, 1) > 0:
			Game.bag.add(id, 1)
	AutoTest.log_msg("slots kr7=%s pm9=%s" % [str(Gunsmith.slots_of("kr7")), str(Gunsmith.slots_of("pm9"))])
	# open inventory -> mod ui
	r.hud.open_inventory(null)
	await AutoTest.frames(2)
	var inv: InvUI = r.hud.inv_ui
	inv.open_mods(w)
	await AutoTest.frames(2)
	var mu: ModUI = inv.mod_ui
	for id in ["opt_4x", "muz_sup762", "grip_v", "mag_kr45", "stock_tac"]:
		var ok := mu.install(id)
		AutoTest.log_msg("install %s -> %s" % [id, str(ok)])
	mu.sel_slot = "muzzle"
	mu.mouse = mu._row_rect(2).get_center()  # hover brake (row0 = remove)
	await AutoTest.seconds(0.5)               # the picture of the gun with its new parts takes a few frames
	await AutoTest.shot("modui")
	var d := Gunsmith.build_def("kr7", Gunsmith.mods_of(w))
	AutoTest.log_msg("kr7 base mag=%d recoil=%.3f noise=%.2f -> modded mag=%d recoil=%.3f noise=%.2f scope=%s sprite=%s" % [
		base.mag, base.recoil, base.noise, d.mag, d.recoil, d.noise, str(d.get("scope", false)), d.sprite])
	mu.close()
	await AutoTest.frames(2)
	inv.mouse = inv.slot_rects.w0.get_center()
	await AutoTest.frames(2)
	await AutoTest.shot("inv_tooltip")
	inv.close()
	await AutoTest.frames(2)
	AutoTest.log_msg("player weapon mods=%s mag=%d" % [str(r.player.weapon.def.get("mods", {})), r.player.weapon.def.mag])
	# skills
	Game.add_xp(2000, "测试")
	AutoTest.log_msg("level=%d points=%d" % [Game.level, Game.skill_points])
	r.hud.open_skills()
	await AutoTest.frames(2)
	var su: SkillUI = r.hud.inv_ui
	for id in ["steady", "steady", "reload", "breath", "vitality", "endurance", "packmule", "search", "barter"]:
		AutoTest.log_msg("learn %s -> %s" % [id, str(su.try_learn(id))])
	su.mouse = su.node_rect("control").get_center()
	await AutoTest.frames(3)
	await AutoTest.shot("skills")
	su.close()
	await AutoTest.frames(2)
	var pd: Dictionary = r.player.weapon.def
	AutoTest.log_msg("after skills recoil=%.3f reload=%.2f maxhp=%d carry=%d" % [pd.recoil, pd.reload, r.player.max_hp, Skills.carry_limit()])
	# fire the modded rifle
	r.player.test_aim = r.player.global_position + Vector2(60, -40)
	r.player.test_fire = true
	await AutoTest.seconds(0.25)
	await AutoTest.shot("firing")
	r.player.test_fire = false
	await AutoTest.seconds(0.2)
	AutoTest.log_msg("ammo=%d" % r.player.weapon.ammo)
	AutoTest.finish(0)
