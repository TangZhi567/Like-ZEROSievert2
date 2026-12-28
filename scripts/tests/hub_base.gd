extends Node
## Camp building: build facilities, craft, daily production, stash expansion, 3D models, radio intel.


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _find(r: Raid, kind: String, fac := "") -> Dictionary:
	for it in r.interacts:
		if it.kind == kind and (fac == "" or it.get("fac", "") == fac):
			r.player.global_position = it.pos + Vector2(0, 8)
			return it
	return {}


func run() -> void:
	await AutoTest.frames(5)
	var r := _raid()
	Game.money = 420000
	for m in [["scrap", 45], ["wires", 20], ["battery", 12], ["tools", 9], ["cloth", 30], ["radio_parts", 6],
			["gas_filter", 6], ["gunpowder", 8], ["painkiller", 2]]:
		var left := Game.stash.add(m[0], m[1])
		if left > 0:
			AutoTest.log_msg("stash full for %s (%d left)" % [m[0], left])
	r.player.global_position = Vector2(24 * 16, 13 * 16)
	await AutoTest.seconds(0.6)
	await AutoTest.shot("unbuilt")
	var it := _find(r, "plot", "workbench")
	await AutoTest.seconds(0.3)
	r.hud.hub_interact(it)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("plot_dialog")
	r.hud.inv_ui.choose(0)
	AutoTest.log_msg("workbench lv=%d money=%d scrap=%d label=%s" % [Base.level("workbench"), Game.money, Base.have("scrap"), it.label])
	await AutoTest.seconds(0.2)
	if r.hud.inv_ui:
		r.hud.inv_ui.close()
	await AutoTest.seconds(0.1)
	r.hud.hub_interact(it)
	await AutoTest.seconds(0.1)
	r.hud.inv_ui.choose(1)
	await AutoTest.seconds(0.1)
	var c: CraftUI = r.hud.inv_ui
	c.select_out("bandage")
	var b0 := Game.stash.count("bandage")
	var ok := c.craft_selected()
	AutoTest.log_msg("craft bandage ok=%s %d -> %d cloth=%d" % [ok, b0, Game.stash.count("bandage"), Base.have("cloth")])
	c.select_out("a_762x39")
	ok = c.craft_selected()
	AutoTest.log_msg("craft 762 ok=%s ammo=%d gunpowder=%d" % [ok, Game.stash.count("a_762x39"), Base.have("gunpowder")])
	c.select_out("muz_brake")
	c.mouse = c.craft_btn.get_center()
	await AutoTest.seconds(0.2)
	await AutoTest.shot("craft")
	ok = c.craft_selected()
	AutoTest.log_msg("craft locked brake ok=%s (expect false)" % ok)
	# a real Esc must close the workbench screen (keys used to be swallowed by the focused screen)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ESCAPE
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	Input.parse_input_event(ev)
	var evu: InputEventKey = ev.duplicate()
	evu.pressed = false
	Input.parse_input_event(evu)
	await AutoTest.frames(4)
	AutoTest.log_msg("craft Esc closes: %s" % ("ok" if r.hud.inv_ui == null else "STUCK"))
	if r.hud.inv_ui:
		r.hud.inv_ui.close()
	await AutoTest.seconds(0.1)
	var order := ["generator", "generator", "workbench", "workbench", "radio", "radio", "medbay", "medbay", "medbay",
		"water", "water", "water", "smokehouse", "smokehouse", "tent", "tent", "tent", "storage", "storage"]
	for fid in order:
		var why: String = Base.can_build(fid)[1]
		var b := Base.build(fid)
		if b:
			r.on_facility_built(fid)
		AutoTest.log_msg("build %s -> %s lv%d %s" % [fid, b, Base.level(fid), why])
	AutoTest.log_msg("money left %d · stash %dx%d · max_hp %.0f · max_st %.0f" % [Game.money, Game.stash.w, Game.stash.h,
		Skills.max_hp(), Skills.max_stamina()])
	# the last levels need goods from the town
	for m in [["power_cell", 4], ["fuse", 2], ["documents", 1], ["microscope", 1], ["mut_gland", 1], ["med_records", 1], ["wires", 8],
			["tools", 4], ["radio_parts", 4], ["scrap", 6]]:
		Game.pockets.add(m[0], m[1]) if Game.stash.add(m[0], m[1]) > 0 else null
	for fid in ["workbench", "generator", "workbench", "radio", "medbay", "storage"]:
		var why: String = Base.can_build(fid)[1]
		var b := Base.build(fid)
		if b:
			r.on_facility_built(fid)
		AutoTest.log_msg("build %s -> %s lv%d %s" % [fid, b, Base.level(fid), why])
	for fid in Base.FAC:
		AutoTest.log_msg("%s %s lv%d of %d" % ["ok  " if Base.level(fid) == Base.max_level(fid) else "FAIL", fid, Base.level(fid), Base.max_level(fid)])
	r.player.global_position = Vector2(24 * 16, 11 * 16)
	await AutoTest.seconds(1.0)
	await AutoTest.shot("built_north")
	r.player.global_position = Vector2(29 * 16, 20 * 16)
	await AutoTest.seconds(0.8)
	await AutoTest.shot("built_south")
	r.player.global_position = Vector2(14 * 16, 9 * 16)
	await AutoTest.seconds(0.8)
	await AutoTest.shot("storage")
	var w0 := Game.stash.count("water")
	var m0 := Game.stash.count("medkit")
	Game.hp = 50.0
	Game.next_day()
	AutoTest.log_msg("day=%d water %d -> %d medkit %d -> %d hp=%.0f log=%s" % [Game.day, w0, Game.stash.count("water"), m0,
		Game.stash.count("medkit"), Game.hp, str(Game.base_log)])
	AutoTest.log_msg("world=%s" % str(Game.world))
	r.hud.show_camp_report()
	r.player.global_position = Vector2(30 * 16, 16 * 16)
	await AutoTest.seconds(0.5)
	await AutoTest.shot("report")
	var rd := _find(r, "plot", "radio")
	await AutoTest.seconds(0.2)
	r.hud.hub_interact(rd)
	await AutoTest.seconds(0.1)
	r.hud.inv_ui.choose(0)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("intel")
	if r.hud.inv_ui:
		r.hud.inv_ui.close()
	var gd := _find(r, "guard")
	await AutoTest.seconds(0.2)
	r.hud.hub_interact(gd)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("guard")
	if r.hud.inv_ui:
		r.hud.inv_ui.close()
	var dp := _find(r, "deploy")
	await AutoTest.seconds(0.2)
	r.hud.hub_interact(dp)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("deploy")
	r.hud.inv_ui.close()
	AutoTest.finish(0)
