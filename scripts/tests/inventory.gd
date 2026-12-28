extends Node
## Opens a loot box and the inventory UI, simulates moves, captures screenshots.


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(5)
	var r := _raid()
	r.fog_enabled = false
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var box: LootBox = null
	for b in r.boxes:
		if b.kind != "corpse" and b.inv.items.size() >= 2:
			box = b
			break
	# a valuable first in line: its reveal chimes and flashes gold
	if box.inv.add("gold_chain", 1) == 0:
		box.inv.items.push_front(box.inv.items.pop_back())
	r.player.global_position = box.global_position + Vector2(0, 14)
	await AutoTest.seconds(0.3)
	await AutoTest.shot("near_box")
	r.hud.open_inventory(box)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("searching")
	await AutoTest.seconds(0.45)
	AutoTest.log_msg("rare find: flashes=%d first=%s" % [r.hud.inv_ui.rare_flash.size(), str(box.inv.items[0].id)])
	await AutoTest.shot("rare_find")
	await AutoTest.seconds(2.05)
	var ui: InvUI = r.hud.inv_ui
	var studio := ui.doll
	var preview_ok := studio == null or (studio.is_processing() and studio.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	# hover first item for tooltip
	var it: Dictionary = box.inv.items[0]
	ui.mouse = ui._grid_pos(box.inv) + Vector2(it.x + 0.4, it.y + 0.4) * InvUI.CELL
	await AutoTest.seconds(0.1)
	await AutoTest.shot("loot_tooltip")
	# quick move all loot to player
	for x in box.inv.items.duplicate():
		ui._quick_move(x, box.inv)
	ui.mouse = Vector2(40, 30)
	await AutoTest.seconds(0.1)
	await AutoTest.shot("looted")
	AutoTest.log_msg("box left=%d pockets=%d bag=%d" % [box.inv.items.size(), Game.pockets.items.size(), Game.bag.items.size() if Game.bag else -1])
	# drag weapon from slot w1 to grid and back
	ui.mouse = ui.slot_rects.w1.get_center()
	ui._pick(false, false)
	AutoTest.log_msg("held=%s" % ui.held.get("id", "none"))
	ui.mouse = ui._grid_pos(Game.bag) + Vector2(3.5, 0.5) * InvUI.CELL
	await AutoTest.seconds(0.1)
	await AutoTest.shot("dragging")
	ui._drop()
	AutoTest.log_msg("after drop held=%s w1=%s" % [ui.held.get("id", "none"), Game.gear.w1.get("id", "")])
	ui.close()
	await AutoTest.seconds(0.2)
	if studio:
		preview_ok = preview_ok and not studio.is_processing() and studio.render_target_update_mode == SubViewport.UPDATE_DISABLED
	AutoTest.log_msg("player slots=%s weapon=%s" % [str(r.player.slots), r.player.weapon.id if r.player.weapon else "none"])
	AutoTest.log_msg("rare: gold_chain=%s documents=%s kr7=%s bandage=%s opt_4x=%s" % [str(Items.is_rare("gold_chain")),
		str(Items.is_rare("documents")), str(Items.is_rare("kr7")), str(Items.is_rare("bandage")), str(Items.is_rare("opt_4x"))])
	# Real key presses must close every screen. They used to be swallowed: each screen grabbed focus and its
	# _gui_input accepted every event (keys too) - and Tab is also Godot's "focus next" key.
	var res := []
	for k in [KEY_TAB, KEY_I, KEY_ESCAPE, KEY_E]:
		r.hud.open_inventory(null)
		await AutoTest.frames(3)
		if studio:
			preview_ok = preview_ok and r.hud.inv_ui.doll == studio and studio.is_processing()
		res.append("inv %s:%s" % [OS.get_keycode_string(k), await _key_closes(r, k)])
	for k in [KEY_TAB, KEY_K, KEY_ESCAPE]:
		r.hud.open_skills()
		await AutoTest.frames(3)
		res.append("skills %s:%s" % [OS.get_keycode_string(k), await _key_closes(r, k)])
	var wpn: Dictionary = Game.gear.get("w1", {})
	if wpn.is_empty():    # the drag test above moved it into the pockets
		for inv in Game.carried_invs():
			for wit in inv.items:
				if Items.get_def(wit.id).get("type", "") == "weapon":
					wpn = wit
	if not wpn.is_empty():
		r.hud.open_inventory(null)
		await AutoTest.frames(3)
		var iu: InvUI = r.hud.inv_ui
		iu.open_mods(wpn)
		await AutoTest.frames(3)
		_tap(KEY_ESCAPE)
		await AutoTest.frames(4)
		res.append("mods Esc:%s" % ("ok" if iu.mod_ui == null and r.hud.inv_ui == iu else "STUCK"))
		if iu.mod_ui:
			iu.mod_ui.close()
			await AutoTest.frames(3)
		res.append("inv after mods Tab:%s" % await _key_closes(r, KEY_TAB))
	# the pause menu: Esc closes it and unpauses
	r.hud._pause_menu()
	await AutoTest.frames(3)
	var was_paused := r.get_tree().paused
	res.append("pause Esc:%s" % await _key_closes(r, KEY_ESCAPE))
	res.append("unpaused:%s" % ("ok" if was_paused and not r.get_tree().paused else "NO"))
	AutoTest.log_msg("key close: %s" % str(res))
	AutoTest.log_msg("after the Esc checks: tree paused=%s screen open=%s (Esc that closes a screen must not also pause)" % [
		str(r.get_tree().paused), str(r.hud.inv_ui != null)])
	AutoTest.log_msg("preview reused and suspended=%s" % preview_ok)
	AutoTest.finish(0 if preview_ok and res.all(func(s: String): return s.ends_with(":ok")) else 1)


func _tap(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var u: InputEventKey = e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)


## Press a key with a screen open: "ok" if it closed, else "STUCK" (then closed directly so the next check starts clean).
func _key_closes(r: Raid, k: Key) -> String:
	if r.hud.inv_ui == null:
		return "not-open"
	_tap(k)
	await AutoTest.frames(4)
	if r.hud.inv_ui == null:
		return "ok"
	r.hud.inv_ui.close()
	await AutoTest.frames(3)
	return "STUCK"
