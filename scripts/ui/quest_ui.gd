class_name QuestUI
extends Control
## Quest screen. With a giver: what they have to offer (list on the left, details on the right, take / hand in). Without: the
## journal (J) with everything the player has taken on, readable in raids too.

signal closed

const TXT := Kit.TXT
const DIM := Kit.DIM
const ACC := Kit.ACC
const GREEN := Kit.GREEN
const GOLD := Kit.GOLD
const LOCK := Kit.OFF
const R := Rect2(36, 16, 568, 328)
const LIST_W := 206.0
const ROW := 16.0
const ROWS := 15

var giver := ""          # "" = journal
var in_camp := false
var rows: Array = []     # {id, state, main}
var sel := 0
var scroll := 0
var mouse := Vector2.ZERO
var talk := ""           # what the giver says after a story step
var cancelling := ""
var buttons: Array = []  # [Rect2, label, Callable, colour]
var note := ""
var note_t := 0.0


func _ready() -> void:
	size = Game.VIEW
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Game.theme
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.ui("ui_open")
	collect()


func close() -> void:
	closed.emit()
	queue_free()


func collect(keep := "") -> void:
	rows.clear()
	var order := {"ready": 0, "active": 1, "open": 2, "locked": 3}
	var i := 0
	for q in Quests.MAIN + Quests.LIST + Game.contracts:
		i += 1
		if giver != "" and q.giver != giver:
			continue
		var st := Game.quest_state(q.id)
		if not order.has(st) or (giver == "" and not Quests.is_main(q.id) and not st in ["active", "ready"]):
			continue
		var main := Quests.is_main(q.id)
		rows.append({"id": q.id, "state": st, "main": main, "key": (0 if main else 1000) + int(order[st]) * 100 + i})
	rows.sort_custom(func(a, b): return a.key < b.key)
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	for k in rows.size():
		if rows[k].id == keep:
			sel = k
	_scroll_to()
	queue_redraw()


func _scroll_to() -> void:
	scroll = clampi(scroll, maxi(0, sel - ROWS + 1), sel)
	scroll = clampi(scroll, 0, maxi(0, rows.size() - ROWS))


func current() -> Dictionary:
	return Quests.get_def(rows[sel].id) if sel < rows.size() else {}


# ------------------------------------------------------------------ actions
func accept() -> void:
	var q := current()
	if q.is_empty() or rows[sel].state != "open" or giver == "":
		return
	Game.accept_quest(q.id)
	Sfx.ui("click")
	Game.save_game()
	collect(q.id)


func deliver() -> void:
	var q := current()
	if q.is_empty() or rows[sel].state != "ready" or giver == "":
		return
	if not Game.complete_quest(q.id):
		note = "仓库放不下报酬，先腾点地方。"
		note_t = 3.0
		queue_redraw()
		Sfx.ui("ui_error")
		return
	Sfx.ui("ui_buy")
	Game.save_game()
	talk = str(q.get("done", ""))
	if talk == "":
		talk = Game.Neighbors.reply(q.giver, "done", Game.npc_affinity(q.giver))
	for item in Game.npc_bonus_item(q.giver):
		talk += "\n%s\n另收到 %s ×%d" % [Game.Neighbors.EXTRA[q.giver], Items.name_of(item[0]), item[1]]
	collect()


func abandon() -> void:
	var q := current()
	if in_camp and not q.is_empty() and not rows[sel].main and rows[sel].state in ["active", "ready"]:
		cancelling = q.id
		talk = ("要把「%s」退回来？那我得另找人了。" % q.name if giver != "" else "取消「%s」？%s正在等你回信。" % [q.name, Quests.GIVERS[q.giver]])
		talk += "\n重新接取时，这份委托要从头开始。"
		queue_redraw()


func _confirm_cancel() -> void:
	if cancelling != "" and Game.abandon_quest(cancelling):
		talk = "行，我把名字划掉。下回量力而行。" if giver != "" else "已退回委托。"
		Sfx.ui("ui_drop")
		collect(cancelling)
	cancelling = ""
	queue_redraw()


func primary() -> void:
	if talk != "":
		cancelling = ""
		talk = ""
		queue_redraw()
		Sfx.ui("click")
		queue_redraw()
	elif sel < rows.size():
		match rows[sel].state:
			"ready": deliver()
			"open": accept()


# ------------------------------------------------------------------ input
func _row_rect(i: int) -> Rect2:
	return Rect2(R.position.x + 8, R.position.y + 78 + (i - scroll) * ROW, LIST_W, ROW)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		queue_redraw()
	if event is InputEventMouseMotion:
		mouse = event.position
	elif event is InputEventMouseButton and event.pressed:
		mouse = event.position
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll = clampi(scroll + 1, 0, maxi(0, rows.size() - ROWS))
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = maxi(0, scroll - 1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			for b in buttons:
				if b[0].has_point(mouse):
					(b[2] as Callable).call()
					return
			if talk == "":
				for i in range(scroll, mini(rows.size(), scroll + ROWS)):
					if _row_rect(i).has_point(mouse) and sel != i:
						sel = i
						Sfx.ui("ui_pick", -6.0)
	if not (event is InputEventKey):
		accept_event()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	var used := true
	if event.is_action("pause") or event.is_action("inventory") or event.is_action("journal"):
		if talk != "":
			cancelling = ""
			talk = ""
		else:
			close()
	elif event.is_action("interact") or event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		primary()
	elif talk != "":
		if cancelling != "" and event.physical_keycode == KEY_Y:
			_confirm_cancel()
	elif event.physical_keycode == KEY_X:
		abandon()
	elif event.is_action("move_up") or event.physical_keycode == KEY_UP:
		sel = maxi(0, sel - 1)
		_scroll_to()
	elif event.is_action("move_down") or event.physical_keycode == KEY_DOWN:
		sel = mini(maxi(0, rows.size() - 1), sel + 1)
		_scroll_to()
	else:
		used = false
	if used:
		queue_redraw()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if note_t > 0.0:
		note_t = maxf(0.0, note_t - delta)
		if note_t == 0.0:
			queue_redraw()


# ------------------------------------------------------------------ draw
func _dot(c: Vector2, col: Color, r := 3.5) -> void:
	Kit.diamond(self, c, r, col)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.01, 0.012, 0.014, 0.55))
	Kit.panel(self, R)
	buttons.clear()
	var x0 := R.position.x + 10
	var y0 := R.position.y
	var money := Color8(240, 214, 146)
	# --- head
	if giver != "":
		Kit.head(self, R, Quests.GIVERS[giver] + (" · 悬赏板" if giver == "guard" else " · 委托"), "资金 %d" % Game.money, TXT, money)
		Icons.portrait(self, {"hunter": "guard", "mechanic": "trader", "medic": "scientist"}.get(giver, giver), Rect2(x0, y0 + 24, 38, 48))
		Kit.text(self, Vector2(x0 + 46, y0 + 35), "守林人声望" if Quests.rep_key(giver) == "wardens" else "研究所声望", DIM, Kit.S)
		Kit.text(self, Vector2(x0 + 46, y0 + 51), str(Game.rep_of(giver)), TXT, Kit.XL, 0.0, true)
		Kit.text(self, Vector2(x0 + 46, y0 + 66), "%d 个委托在做" % Game.quests.filter(func(q: Dictionary) -> bool: return Quests.get_def(q.id).giver == giver).size(), DIM, Kit.S)
	else:
		var i := Story.index()
		Kit.head(self, R, "任务日志")
		Kit.text(self, Vector2(x0, y0 + 35), "主线", DIM, Kit.S)
		Kit.text(self, Vector2(x0, y0 + 51), "%d / %d" % [mini(i + 1, Quests.MAIN.size()), Quests.MAIN.size()] if i < Quests.MAIN.size() else "已完成", GOLD, Kit.XL, 0.0, true)
		Kit.text(self, Vector2(x0, y0 + 66), "已完成委托 %d · 悬赏 %d" % [Game.quests_done.filter(func(q): return not Quests.is_main(q)).size(), int(Game.stats.get("contracts", 0))], DIM, Kit.S)
	var dx := x0 + LIST_W + 16
	draw_rect(Rect2(Kit.snap(Vector2(dx - 9, y0 + 24)), Vector2(Kit.hair(), R.size.y - 32)), Kit.LINE)
	# --- list
	for i in range(scroll, mini(rows.size(), scroll + ROWS)):
		var rw: Dictionary = rows[i]
		var q := Quests.get_def(rw.id)
		var r := _row_rect(i)
		Kit.row(self, r, i == sel, r.has_point(mouse) and talk == "")
		var col: Color = {"ready": GREEN, "active": TXT, "open": ACC, "locked": LOCK}[rw.state]
		_dot(r.position + Vector2(9, 8), GOLD if rw.main else col, 3.2 if rw.main else 2.0)
		var tag: String = {"ready": "可交付", "active": Game.quest_progress(q.id), "open": "新", "locked": "声望 %d" % int(q.req_rep)}[rw.state]
		if rw.state == "active" and tag == "":
			tag = "进行中"
		Kit.text(self, r.position + Vector2(16, 11.2), "主线" if rw.main else "支线", GOLD if rw.main else ACC, Kit.S)
		Kit.text(self, r.position + Vector2(39, 11.2), q.name, GOLD if rw.main and rw.state != "locked" else col)
		Kit.text(self, Vector2(r.end.x - 5, r.position.y + 11.2), tag, col if rw.state != "active" else DIM, Kit.S, 1.0)
	if rows.is_empty():
		Kit.text(self, Vector2(x0 + 2, y0 + 92), "暂时没有委托。" if giver != "" else "还没有接任务。", DIM)
	Kit.scroll(self, x0 + LIST_W + 1, y0 + 78, ROWS * ROW, scroll, ROWS, rows.size())
	# --- details
	var dw := R.end.x - dx - 12
	if talk != "":
		_draw_talk(Vector2(dx, y0 + 36), dw)
		return
	var y := y0 + 36.0
	if giver == "" and Story.active().is_empty() and not Story.step().is_empty():
		for l in Kit.wrap("主线：" + Story.line(), dw):
			Kit.text(self, Vector2(dx, y), l, GOLD)
			y += Kit.LH
		y += 8.0
	var q := current()
	if q.is_empty():
		_button("返回", "Esc", close, 0, DIM)
		return
	var st: String = rows[sel].state
	Kit.text(self, Vector2(dx, y), ("主线 · " if rows[sel].main else "支线 · ") + str(q.name), GOLD if rows[sel].main else ACC, Kit.L, 0.0, true)
	var reg := str(q.get("region", "town" if q.get("needs", "") == "town" else "forest"))
	Kit.text(self, Vector2(R.end.x - 12, y), str(Quests.GIVERS[q.giver]) + ((" · " + str(Regions.info(reg).name)) if reg != "" else ""), DIM, Kit.S, 1.0)
	y += 19.0
	for l in Kit.wrap(str(q.desc), dw):
		Kit.text(self, Vector2(dx, y), l, TXT)
		y += Kit.LH + 0.5
	y += 4.0
	Kit.hline(self, dx, R.end.x - 12, y - 8)
	y += 8.0
	var prog := Game.quest_progress(q.id)
	if Quests.parts(q) > 1 and st in ["active", "ready"]:      # the parts so far, and the one at hand
		var at := Game.quest_part(q.id) if st == "active" else Quests.parts(q)
		Kit.text(self, Vector2(dx, y), "目标", DIM)
		for i in Quests.parts(q):
			if i > at:
				break
			var pt := Quests.part(q, i)
			var tx := Quests.goal_text(q) if pt.is_empty() else str(pt.goal)
			if i == at and prog != "":
				tx += "  " + prog
			for l in Kit.wrap(("√ " if i < at else "· ") + tx, dw - 28.0):
				Kit.text(self, Vector2(dx + 28, y), l, GREEN if i < at else TXT)
				y += Kit.LH
		y += 3.0
	elif Quests.parts(q) > 1:
		Kit.text(self, Vector2(dx, y), "目标", DIM)
		for l in Kit.wrap("%s（共 %d 步）" % [Game.quest_goal(q.id), Quests.parts(q)], dw - 28.0):
			Kit.text(self, Vector2(dx + 28, y), l, TXT)
			y += Kit.LH
		y += 3.0
	for part: Array in [["目标", "" if Quests.parts(q) > 1 else Quests.goal_text(q) + (("  %s" % prog) if prog != "" and st != "locked" else ""), GREEN if st == "ready" else TXT], ["报酬", Quests.reward_text(q), money]]:
		if part[1] == "":
			continue
		Kit.text(self, Vector2(dx, y), part[0], DIM)
		for l in Kit.wrap(part[1], dw - 28.0):
			Kit.text(self, Vector2(dx + 28, y), l, part[2])
			y += Kit.LH
		y += 3.0
	if st == "locked":
		Kit.text(self, Vector2(dx, y + 5), "%s声望到 %d 才会交给你。" % ["守林人" if Quests.rep_key(q.giver) == "wardens" else "研究所", int(q.req_rep)], Color8(222, 98, 76))
		if rows[sel].main:
			var job := Story.rep_job(q)
			if not job.is_empty():
				var action: String = {"open": "接取", "ready": "交付", "active": "继续"}[Game.quest_state(job.id)]
				var advice := "还差 %d 点 · 找%s%s「%s」可得 %d 点" % [int(q.req_rep) - Game.rep_of(q.giver), Quests.GIVERS[job.giver], action, job.name, int(job.rep)]
				for line in Kit.wrap(advice, dw, Kit.S):
					y += Kit.LH
					Kit.text(self, Vector2(dx, y + 5), line, GOLD, Kit.S)
	elif giver == "" and st == "open":
		Kit.text(self, Vector2(dx, y + 5), "未接取 · 在营地找%s对话，选择「任务」。" % Quests.GIVERS[q.giver], GOLD)
	elif giver == "" and st == "ready":
		Kit.text(self, Vector2(dx, y + 5), "可以回营地找%s交付了。" % Quests.GIVERS[q.giver], GREEN)
	if note_t > 0.0:
		Kit.text(self, Vector2(dx, R.end.y - 36), note, Color8(232, 116, 90))
	var n := 0
	if giver != "" and st == "ready":
		n = _button("交付", "E", deliver, n, GREEN)
	elif giver != "" and st == "open":
		n = _button("接受", "E", accept, n, ACC)
	if in_camp and not rows[sel].main and st in ["active", "ready"]:
		n = _button("取消委托", "X", abandon, n, Color8(206, 116, 94))
	_button("返回", "Esc", close, n, DIM)


func _draw_talk(p: Vector2, w: float) -> void:
	Kit.text(self, p, Quests.GIVERS.get(giver, "任务日志"), ACC, Kit.L, 0.0, true)
	var y := p.y + 20.0
	for l in Kit.wrap(talk, w):
		Kit.text(self, Vector2(p.x, y), l, TXT)
		y += 14.5
	if cancelling != "":
		_button("保留委托", "E", primary, 0, GREEN)
		_button("确认取消", "Y", _confirm_cancel, 1, Kit.RED)
	else:
		_button("继续", "E", primary, 0, GREEN)


func _button(label: String, key: String, cb: Callable, i: int, col: Color) -> int:
	var r := Rect2(R.position.x + 10 + LIST_W + 16 + i * 92, R.end.y - 27, 86, 18)
	buttons.append([r, label, cb, col])
	Kit.button(self, r, label, key, col, r.has_point(mouse))
	return i + 1
