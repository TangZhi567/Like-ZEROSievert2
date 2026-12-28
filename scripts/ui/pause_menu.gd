extends Dialog
## One modal owns the paused state, including navigation and confirmation.

var raid: Raid
var page := "home"
var pending := ""
var selected := 0
var over_back := false
var guide_shortcut := false
var chapter := 0
const Guide := preload("res://scripts/ui/beginner.gd")
const WARN := Color8(231, 131, 107)
const ROW_H := 28.0
const LABELS := ["音量", "画质", "镜头抖动", "全屏", "显示帧率", "帧率上限", "高画质偏好"]
const ADJUSTABLE := [0, 1, 2, 5, 6]


func _ready() -> void:
	super._ready()
	_home()


func _page(name_: String, entries: Array, width: float) -> void:
	page = name_
	options = entries
	var h := 78.0 + ROW_H * entries.size()
	if page == "confirm":
		h += 32.0
	rect = Rect2((Game.VIEW - Vector2(width, h)) * 0.5, Vector2(width, h))
	hover = -1
	over_back = false
	selected = 0
	queue_redraw()


func _home() -> void:
	title = "游戏暂停"
	var entries := [["继续游戏", close, true], ["设置", _settings, true]]
	if raid.is_hub():
		entries.append(["保存进度", _save.bind(false), true])
		entries.append(["保存并退出", _save.bind(true), true])
	else:
		entries.append(["放弃行动", _confirm.bind("abandon"), true, WARN])
		entries.append(["退出游戏", _confirm.bind("quit"), true, WARN])
	_page("home", entries, 246.0)


func _settings() -> void:
	title = "游戏设置"
	_refresh_settings()
	_page("settings", options, 288.0)


func open_guide(shortcut := false) -> void:
	guide_shortcut = shortcut
	chapter = 0 if raid.is_hub() else 1
	title = "新手指南"
	_page("guide", [], 434.0)
	rect = Rect2(103, 42, 434, 276)


func _guide_tab(i: int) -> Rect2:
	return Rect2(rect.position.x + 15 + i * 102, rect.position.y + 39, 98, 24)


func _guide_button() -> Rect2:
	if page == "guide":
		return Rect2(rect.end.x - 129, rect.end.y - 34, 114, 24)
	return Rect2(rect.end.x - 105, rect.position.y + 5, 94, 24)


func _toggle_guide() -> void:
	var enabled := not Guide.enabled()
	Game.hints["beginner"] = enabled
	if enabled:
		raid.hud.guide.reset()
	raid.hud.guide.update(raid, 0.0)
	if raid.is_hub():
		Game.save_game()
	Sfx.ui("click")
	queue_redraw()


func _draw_guide() -> void:
	var x := rect.position.x + 16
	var y := rect.position.y
	var label := "步骤提示已开启" if Guide.enabled() else "步骤提示已关闭"
	Kit.text(self, Vector2(x, y + 24), title, Kit.TXT, 13, 0.0, true)
	Kit.text(self, Vector2(rect.end.x - 16, y + 23), label, GREEN if Guide.enabled() else DIM, Kit.M, 1)
	for i in Guide.PAGES.size():
		var r := _guide_tab(i)
		var active := i == chapter
		var col := Kit.GOLD if active else TXT
		draw_rect(r, Color(col, 0.17 if active or r.has_point(mouse) else 0.04))
		if active:
			draw_rect(Rect2(r.position.x, r.end.y - 1.5, r.size.x, 1.5), col)
		Kit.text(self, r.get_center() + Vector2(0, 3.5), "%02d    %s" % [i + 1, Guide.PAGES[i][0]], col, 10, 0.5, active)
	var content: Array = Guide.PAGES[chapter]
	Kit.text(self, Vector2(x, y + 85), content[1], Kit.GOLD, Kit.L, 0, true)
	Kit.text(self, Vector2(rect.end.x - 16, y + 85), "←  →  切换章节", DIM, Kit.S, 1)
	for i in content[2].size():
		var row: Array = content[2][i]
		var at: float = y + 110 + 34 * i
		Kit.hline(self, x, rect.end.x - 16, at - 15)
		Kit.cap(self, Vector2(x + 2, at + 5), row[0], Kit.ACC)
		Kit.text(self, Vector2(x + 49, at + 5), row[1], TXT, Kit.M, 0, true)
		for line in Kit.wrap(row[2], 278):
			Kit.text(self, Vector2(x + 126, at + 5), line, TXT)
			at += Kit.LH
	Kit.hline(self, x, rect.end.x - 16, rect.end.y - 42)
	Kit.keys(self, Vector2(x, rect.end.y - 18), [["Esc", "继续游戏" if guide_shortcut else "返回"]], 0, Kit.ACC if over_back else TXT)
	Kit.button(self, _guide_button(), "跳过引导" if Guide.enabled() else "开启引导", "H", ACC, _guide_button().has_point(mouse))


func _refresh_settings() -> void:
	options = []
	for i in LABELS.size():
		options.append([LABELS[i] + "：" + _value(i), _change.bind(i, -1 if i == 1 else 1), true])
	queue_redraw()


func _value(i: int) -> String:
	match i:
		0: return Sfx.volume_name()
		1: return Game.quality_name()
		2: return Game.shake_name()
		3: return "开" if Game.is_fullscreen() else "关"
		4: return "开" if Game.frame_stats_enabled() else "关"
		5: return Game.frame_limit_name()
		6: return "精细" if Game.fine_shadows else "流畅"
	return ""


func _change(i: int, direction: int) -> void:
	match i:
		0: Sfx.cycle_volume(direction)
		1: Game.set_quality(posmod(Game.quality + direction, Game.QUALITY.size()))
		2: Game.cycle_shake(direction)
		3: Game.toggle_fullscreen()
		4: Game.set_frame_stats(not Game.frame_stats_enabled())
		5: Game.cycle_frame_limit(direction)
		6: Game.toggle_high_detail()
	_refresh_settings()


func _save(quit: bool) -> void:
	raid.sync_gear_from_player()
	Game.save_game()
	if quit:
		Game.quit_game()
	else:
		raid.hud.toast("已保存")
		close()


func _confirm(action: String) -> void:
	pending = action
	title = "放弃行动？" if action == "abandon" else "退出游戏？"
	_page("confirm", [["返回", _home, true],
		["确认放弃" if action == "abandon" else "确认退出", _leave_raid, true, WARN]], 256.0)


func _leave_raid() -> void:
	var quit := pending == "quit"
	close()
	raid.player.hp = 0.0
	raid.player.die(null)
	if quit:
		Game.quit_game()


func _back() -> void:
	if page == "home" or (page == "guide" and guide_shortcut):
		close()
	else:
		var was_settings := page == "settings"
		_home()
		if was_settings:
			selected = 1


func _option_rect(i: int) -> Rect2:
	var y := rect.end.y - 31.0 - (options.size() - i) * ROW_H
	return Rect2(rect.position.x + 12, y, rect.size.x - 24, ROW_H - 2)


func _back_rect() -> Rect2:
	if page == "guide":
		return Rect2(rect.position.x + 9, rect.end.y - 35, 88, 25)
	return Rect2(rect.position.x + 9, rect.end.y - 25, 72, 21)


func _row_at(p: Vector2) -> int:
	for i in options.size():
		if _option_rect(i).has_point(p):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = event.position
		hover = _row_at(event.position)
		if hover >= 0:
			selected = hover
		over_back = _back_rect().has_point(event.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _row_at(event.position)
		if _back_rect().has_point(event.position):
			_back()
		elif page == "home" and _guide_button().has_point(event.position):
			open_guide()
		elif page == "guide":
			if _guide_button().has_point(event.position):
				_toggle_guide()
			for j in Guide.PAGES.size():
				if _guide_tab(j).has_point(event.position):
					chapter = j
					Sfx.ui("ui_pick")
					queue_redraw()
		elif i >= 0:
			selected = i
			var x: float = _option_rect(i).end.x - event.position.x
			if page == "settings" and i in ADJUSTABLE and ((x >= 65 and x <= 90) or x <= 23):
				Sfx.ui("click")
				_change(i, -1 if x >= 65 else 1)
			else:
				choose(i)
	if not event is InputEventKey:
		accept_event()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or is_queued_for_deletion():
		return
	var code: Key = event.physical_keycode
	if event.is_action("pause") or event.is_action("interact") or event.is_action("inventory"):
		_back()
	elif code == KEY_F1 and page in ["home", "guide"]:
		if page == "guide":
			_back()
		else:
			open_guide()
	elif page == "guide" and not (event.is_action("debug") or event.is_action("fullscreen")):
		if code == KEY_LEFT or code == KEY_RIGHT:
			chapter = posmod(chapter + (1 if code == KEY_RIGHT else -1), Guide.PAGES.size())
		elif code >= KEY_1 and code <= KEY_4:
			chapter = code - KEY_1
		elif code == KEY_H:
			_toggle_guide()
		queue_redraw()
	elif event.is_action("debug") or event.is_action("fullscreen"):
		if event.is_action("debug"):
			Game.set_frame_stats(not Game.frame_stats_enabled())
		else:
			Game.toggle_fullscreen()
		if page == "settings":
			_refresh_settings()
	elif code >= KEY_1 and code <= KEY_9:
		if code - KEY_1 < options.size():
			selected = code - KEY_1
			hover = -1
			over_back = false
		choose(code - KEY_1)
	elif code == KEY_UP or code == KEY_DOWN:
		selected = posmod(selected + (1 if code == KEY_DOWN else -1), options.size())
		hover = -1
		over_back = false
		queue_redraw()
	elif code == KEY_ENTER or code == KEY_SPACE:
		choose(selected)
	elif page == "settings" and (code == KEY_LEFT or code == KEY_RIGHT):
		_change(selected, -1 if code == KEY_LEFT else 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.012, 0.017, 0.021, 0.63))
	Kit.panel(self, rect, 0.985)
	if page == "guide":
		_draw_guide()
		return
	var x := rect.position.x + 16
	var y := rect.position.y
	var end := rect.end.x - 16
	Kit.grad(self, Rect2(rect.position, Vector2(rect.size.x, 37)), Color(ACC, 0.11), Color(ACC, 0), false)
	for dx in [0, 5]:
		draw_rect(Rect2(x + dx, y + 13, 2.6, 11), ACC)
	Kit.text(self, Vector2(x + 17, y + 23), title, TXT, 13, 0.0, true)
	if page == "home":
		var status := "第 %d 天   ·   资金 %d" % [Game.day, Game.money]
		if not raid.is_hub():
			status = "剩余时间  " + raid.hud.raid_clock()
		Kit.text(self, Vector2(x + 16, y + 32), status, Kit.DIM, Kit.S)
		Kit.button(self, _guide_button(), "新手指南", "F1", Kit.GOLD, _guide_button().has_point(mouse))
	elif page == "settings":
		Kit.text(self, Vector2(end, y + 22), "自动保存", DIM, Kit.M, 1.0)
	else:
		Kit.text(self, Vector2(x, y + 58), "本次行动将判为阵亡，随身物品会丢失。", WARN, Kit.M)
	Kit.hline(self, x - 4, end + 4, y + 37)
	for i in options.size():
		var r := _option_rect(i)
		var on := hover == i or (hover < 0 and selected == i and not over_back)
		var center := r.get_center().y
		var col: Color = options[i][3] if options[i].size() > 3 else TXT
		Kit.row(self, r, on, false)
		Kit.cap(self, Vector2(r.position.x + 7, center + 3), str(i + 1), ACC if on else DIM)
		Kit.text(self, Vector2(r.position.x + 25, center + 3.6), LABELS[i] if page == "settings" else options[i][0], col, 10)
		if page == "settings":
			_draw_value(i, r, on)
		elif page == "home" and i == 1:
			_arrow(Vector2(end - 7, center), 1, ACC if on else DIM)
		if i < options.size() - 1:
			Kit.hline(self, x, end, r.end.y + 1, Color(Kit.LINE, 0.07))
	Kit.hline(self, x - 4, end + 4, rect.end.y - 28)
	var foot := rect.end.y - 11
	Kit.keys(self, Vector2(x, foot), [["Esc", "继续" if page == "home" else "返回"]], 0, ACC if over_back else TXT)
	var hint := "方向键选择   Enter 确认"
	if page == "settings":
		hint = "仅高画质生效 · 调整阴影与抗锯齿" if selected == 6 else "点击选项或用左右键调整"
	elif page == "home" and not raid.is_hub():
		hint = "放弃或退出会丢失随身物品"
	Kit.text(self, Vector2(end, foot), hint, DIM, Kit.S, 1.0)


func _arrow(p: Vector2, direction: int, color: Color) -> void:
	var tip := p + Vector2(1.5 * direction, 0)
	for dy in [-3, 3]:
		draw_line(p + Vector2(-1.5 * direction, dy), tip, color, 1.0, true)


func _draw_value(i: int, r: Rect2, on: bool) -> void:
	var end := r.end.x
	var y := r.get_center().y
	if i in ADJUSTABLE:
		_arrow(Vector2(end - 77, y), -1, ACC if on else DIM)
		_arrow(Vector2(end - 11, y), 1, ACC if on else DIM)
		Kit.text(self, Vector2(end - 44, y + 3.5), _value(i), Kit.GOLD, 10, 0.5)
		return
	var enabled := Game.is_fullscreen() if i == 3 else Game.frame_stats_enabled()
	var col := GREEN if enabled else DIM
	Kit.cap(self, Vector2(end - 86, y + 3.2), "F11" if i == 3 else "F3", DIM)
	Kit.text(self, Vector2(end - 39, y + 3.4), _value(i), col, Kit.M, 1.0)
	var track := Rect2(end - 31, y - 5.5, 23, 11)
	draw_rect(track, Color(col, 0.16))
	Kit.frame(self, track, Color(col, 0.65))
	draw_rect(Rect2(track.position + Vector2(13 if enabled else 2, 2), Vector2(8, 7)), col)
