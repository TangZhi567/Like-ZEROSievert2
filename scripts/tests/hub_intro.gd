extends "res://scripts/tests/hub_pause.gd"
## One new save, from the first step in camp to the gate. Game input only.

func _at(r: Raid, what: String) -> Vector2:
	for it in r.interacts:
		if it.kind == what:
			return it.pos
	return Vector2.INF


func _walk(r: Raid, to: Vector2) -> void:
	var p := r.player
	for tick in 460:
		await get_tree().physics_frame
		if p.global_position.distance_to(to) < 16:
			break
		var path := r.find_path(p.global_position, to)
		if path.size() < 2:
			break
		p.test_move = p.global_position.direction_to(path[1])
		p.test_aim = to
	p.test_move = Vector2.ZERO
	await AutoTest.seconds(0.35)


func _map_button(at: Vector2, button: MouseButton) -> void:
	var h = _raid().hud
	var screen: Vector2 = get_viewport().get_screen_transform() * (h.get_global_transform_with_canvas() * at)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.position = screen
		ev.global_position = screen
		ev.pressed = down
		Input.parse_input_event(ev)
		await AutoTest.frames(3)


func run() -> void:
	await AutoTest.seconds(0.7)
	var r := _raid()
	Game.save_path = AutoTest.shot_dir.path_join("guide_test.json")
	var h = r.hud
	var g = h.guide
	_check(g.enabled() and g.step == 1 and h.report_t <= 0, "one introduction card for a new player")
	await AutoTest.shot("start")
	await _key(KEY_F1)
	var d = h.inv_ui
	if not d is Dialog:
		_check(false, "guide opens")
		AutoTest.finish(1)
		return
	_check(d.page == "guide" and get_tree().paused and d.chapter == 0, "F1 pauses for the handbook")
	await AutoTest.shot("guide")
	await _key(KEY_RIGHT)
	_check(d.chapter == 1, "guide keyboard navigation")
	await _click(d, d._guide_tab(2).get_center())
	_check(d.chapter == 2, "guide chapter click")
	await AutoTest.shot("mission")
	await _click(d, d._guide_button().get_center())
	_check(not g.enabled() and not Game.read_save(Game.save_path).hints.beginner, "skip stored with test save")
	await _key(KEY_ESCAPE)
	_check(not get_tree().paused and h.inv_ui == null, "shortcut returns directly to game")
	await _key(KEY_ESCAPE)
	d = h.inv_ui
	await _click(d, d._guide_button().get_center())
	_check(d.page == "guide", "pause menu also opens guide")
	await _key(KEY_H)
	await _key(KEY_ESCAPE)
	_check(g.enabled() and d.page == "home" and get_tree().paused, "enable and return to pause menu")
	await _key(KEY_ESCAPE)
	r.player.test_move = Vector2.LEFT
	await AutoTest.seconds(0.55)
	r.player.test_move = Vector2.ZERO
	_check(g.step == 2, "actual movement advances step")
	await _key(KEY_M)
	_check(h.big_map, "map opened")
	_check(get_viewport().disable_3d and h._map_cursor.visible, "camp map covers 3D with a live cursor")
	await AutoTest.shot("map")
	for hit in h.map_hits:
		if hit.pin.label == "仓库":
			await _map_button(hit.box.get_center(), MOUSE_BUTTON_LEFT)
			break
	await AutoTest.seconds(0.2)
	_check(not h.big_map and g.destination.get("label", "") == "仓库" and g.waypoint.is_finite(), "label starts a walking route")
	_check(not get_viewport().disable_3d and not h._map_cursor.visible, "3D restored after navigation")
	await AutoTest.shot("custom_route")
	await _key(KEY_M)
	await _map_button(Vector2(350, 160), MOUSE_BUTTON_RIGHT)
	_check(not h.big_map and g.destination.is_empty(), "right click cancels route")
	await _key(KEY_M)
	for hit in h.map_hits:
		if hit.pin.kind == "story":
			await _map_button(hit.at, MOUSE_BUTTON_LEFT)
			break
	_check(not h.big_map and g.destination.get("label", "") == "林博士", "click quest diamond")
	await _key(KEY_M)
	await _map_button(h.MAP_CLOSE.get_center(), MOUSE_BUTTON_LEFT)
	_check(not h.big_map and not g.destination.is_empty(), "map close button keeps route")
	await _key(KEY_M)
	await _map_button(Vector2(340, 160), MOUSE_BUTTON_RIGHT)
	await AutoTest.seconds(0.2)
	_check(not h.big_map and g.step == 3, "close map to see scientist directions")
	await _walk(r, _at(r, "scientist"))
	_check(r.nearest_interact().get("kind", "") == "scientist", "walked through the laboratory door")
	await AutoTest.shot("scientist")
	await _key(KEY_E)
	d = h.inv_ui
	if not d is Dialog or d.cursor != 1:
		_check(false, "scientist highlights tasks")
		AutoTest.finish(1)
		return
	await AutoTest.shot("conversation")
	await _key(KEY_DOWN)
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	_check(h.inv_ui is QuestUI and h.inv_ui.current().get("id", "") == "m_listen", "enter opens main assignment")
	await _key(KEY_E)
	await _key(KEY_ESCAPE)
	await AutoTest.seconds(0.4)
	_check(Game.quest_active("m_listen") and g.step == 4, "accepted mission advances to equipment check")
	await _key(KEY_TAB)
	_check(h.inv_ui is InvUI, "inventory open")
	await _key(KEY_TAB)
	await AutoTest.seconds(0.4)
	_check(g.step == 5, "equipment check points to gate")
	await _walk(r, _at(r, "deploy"))
	_check(r.nearest_interact().get("kind", "") == "deploy", "walked to the working side of the gate")
	await AutoTest.shot("gate")
	await _key(KEY_E)
	d = h.inv_ui
	if not d is Dialog:
		_check(false, "gate choices available")
		AutoTest.finish(1)
		return
	await AutoTest.shot("gate_options")
	await _key(KEY_1)
	_check(h.inv_ui != null and h.inv_ui.title.contains("第四林场"), "combat opens loadout, no automatic deployment")
	await AutoTest.shot("deploy")
	await _key(KEY_ESCAPE)
	_check(r.mode == "hub" and not r.ui_open, "loadout can be cancelled")
	var long_text := Dialog.new()
	long_text.set_content("情报", "行动详情\n".repeat(34), [["不可用", long_text.close, false], ["返回", long_text.close, true]])
	h._open_modal(long_text)
	await AutoTest.frames(3)
	await _key(KEY_PAGEDOWN)
	_check(long_text.rect.end.y <= Game.VIEW.y - 8 and long_text.first_line > 0, "long briefings scroll without moving actions off screen")
	await _key(KEY_DOWN)
	_check(long_text.cursor == 1, "navigation skips unavailable actions")
	await _key(KEY_ENTER)
	_check(h.inv_ui == null, "keyboard selects enabled action")
	AutoTest.finish(1 if failed else 0)
