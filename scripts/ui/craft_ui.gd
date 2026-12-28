class_name CraftUI
extends Control
## Workbench: list of recipes; select one to see materials, craft into the stash.

signal closed

const TXT := Kit.TXT
const DIM := Kit.DIM
const ACC := Kit.ACC
const GREEN := Kit.GREEN
const RED := Kit.RED
const ROW := 16

var mouse := Vector2.ZERO
var sel := 0
var scroll := 0
var list_rect := Rect2(16, 32, 270, 302)
var craft_btn := Rect2(304, 306, 130, 20)
var track_btn := Rect2(446, 306, 164, 20)
var msg_ok := true
var msg := ""
var msg_t := 0.0


func _ready() -> void:
	size = Game.VIEW
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	theme = Game.theme
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.ui("ui_open")


func close() -> void:
	closed.emit()
	queue_free()


func _rows_visible() -> int:
	return int((list_rect.size.y - 6) / ROW)


func _row_rect(i: int) -> Rect2:
	return Rect2(list_rect.position.x + 4, list_rect.position.y + 3 + (i - scroll) * ROW, list_rect.size.x - 12, ROW)


## Select the recipe that makes `id` (tests; -1 when there is none).
func select_out(id: String) -> int:
	for i in Base.RECIPES.size():
		if Base.RECIPES[i].out[0] == id:
			sel = i
			scroll = clampi(i - _rows_visible() / 2, 0, maxi(0, Base.RECIPES.size() - _rows_visible()))
			return i
	return -1


func craft_selected() -> bool:
	var r: Dictionary = Base.RECIPES[sel]
	var before := Game.stash.count(r.out[0])
	msg_ok = Base.craft(r)
	if msg_ok:
		Sfx.ui("build", -6.0)
		var stored := Game.stash.count(r.out[0]) - before
		var dest := "仓库" if stored == int(r.out[1]) else ("随身物品" if stored == 0 else "仓库及随身物品")
		msg = "制成 %s×%d · %s" % [Items.name_of(r.out[0]), int(r.out[1]), dest]
		msg_t = 2.5
		Game.save_game()
		return true
	msg = "空间不足，未扣材料" if Base.recipe_ok(r) else "请检查工作台等级和材料数量"
	msg_t = 2.5
	Sfx.ui("ui_error")
	return false


func toggle_plan() -> void:
	var id: String = Base.RECIPES[sel].out[0]
	if Game.flags.get("recipe_plan", "") == id:
		Game.flags.erase("recipe_plan")
		msg = "已取消追踪"
	else:
		Game.flags["recipe_plan"] = id
		msg = "已追踪%s · 搜完按 X 收取缺料" % Items.name_of(id)
	msg_ok = true
	msg_t = 2.5
	Game.save_game()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = event.position
	elif event is InputEventMouseButton and event.pressed:
		mouse = event.position
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll = clampi(scroll + 1, 0, max(0, Base.RECIPES.size() - _rows_visible()))
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = max(0, scroll - 1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			for i in range(scroll, min(Base.RECIPES.size(), scroll + _rows_visible())):
				if _row_rect(i).has_point(mouse):
					if sel == i and event.double_click:
						craft_selected()
					sel = i
					Sfx.ui("ui_pick", -6.0)
			if track_btn.has_point(mouse):
				toggle_plan()
			if craft_btn.has_point(mouse):
				craft_selected()
	if not (event is InputEventKey):
		accept_event()   # keys stay free for _input and global keys (F11)


## Keys are read in _input, before the GUI: this screen holds focus, and a focused control's _gui_input
## (plus Godot's own Tab = "focus next") used to eat Tab / Esc / I / E before _unhandled_key_input saw them.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if event.is_pressed() and not event.is_echo():
		if event.is_action("pause") or event.is_action("inventory") or event.is_action("interact"):
			close()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	msg_t -= delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.01, 0.012, 0.014, 0.62))
	var win := Rect2(8, 8, 624, 344)
	Kit.panel(self, win)
	var bl := Base.level("workbench")
	Kit.head(self, win, "工作台 · 制作", "工作台等级 %d" % bl)
	Kit.well(self, list_rect)
	var vis := _rows_visible()
	Kit.scroll(self, list_rect.end.x - 4.0, list_rect.position.y + 3, vis * ROW, scroll, vis, Base.RECIPES.size())
	for i in range(scroll, mini(Base.RECIPES.size(), scroll + vis)):
		var r: Dictionary = Base.RECIPES[i]
		var rr := _row_rect(i)
		var locked := bl < int(r.lv)
		Kit.row(self, rr, i == sel, rr.has_point(mouse))
		Icons.draw(self, Icons.tex(r.out[0]), Rect2(rr.position + Vector2(4, 1), Vector2(32, ROW - 2)), false, Color(1, 1, 1, 0.4 if locked else 1.0))
		var y := rr.position.y + 11.2
		var nm := Items.name_of(r.out[0])
		Kit.text(self, Vector2(rr.position.x + 41, y), nm, Kit.OFF if locked else (GREEN if Base.recipe_ok(r) else TXT))
		if int(r.out[1]) > 1:
			Kit.text(self, Vector2(rr.position.x + 44 + Kit.width(nm), y), "×%d" % int(r.out[1]), DIM if not locked else Kit.OFF, Kit.S)
		if locked:
			Kit.text(self, Vector2(rr.end.x - 5, y), "需要等级 %d" % int(r.lv), Color8(134, 116, 92), Kit.S, 1.0)
	# the chosen recipe
	var r2: Dictionary = Base.RECIPES[sel]
	var dx := 304.0
	var ib := Rect2(dx, 32, 150, 84)
	Kit.grad(self, ib, Color(0.17, 0.185, 0.175, 0.7), Color(0.06, 0.066, 0.066, 0.7))
	Kit.frame(self, ib)
	Icons.draw(self, Icons.tex(r2.out[0]), ib.grow(-7))
	var n2 := int(r2.out[1])
	Kit.text(self, Vector2(dx + 162, 44), Items.name_of(r2.out[0]), TXT, Kit.L, 0.0, true)
	var ty := 59.0
	if n2 > 1:
		Kit.text(self, Vector2(dx + 162, ty), "每次 %d 发" % n2 if str(r2.out[0]).begins_with("a_") else "每次 %d 个" % n2, DIM, Kit.S)
		ty += 13.0
	for l in Kit.wrap(str(Items.get_def(r2.out[0]).get("desc", "")), 152.0):
		Kit.text(self, Vector2(dx + 162, ty), l, DIM)
		ty += Kit.LH
	Kit.text(self, Vector2(dx, 136), "需要的材料", TXT, Kit.M, 0.0, true)
	Kit.text(self, Vector2(624 - 8, 136), "从仓库和随身物品里扣除", Kit.OFF, Kit.S, 1.0)
	Kit.hline(self, dx, 616, 141)
	var y := 146.0
	for m in r2.mats:
		var have := Base.have(m[0])
		var ok := have >= int(m[1])
		var cell := Rect2(dx, y, 42, 24)
		Kit.well(self, cell)
		Icons.draw(self, Icons.tex(m[0]), cell.grow(-2))
		Kit.text(self, Vector2(dx + 50, y + 15), "%s ×%d" % [Items.name_of(m[0]), int(m[1])], TXT)
		Kit.text(self, Vector2(616, y + 15), "现有 %d" % have, GREEN if ok else RED, Kit.M, 1.0)
		y += 28.0
	if bl < int(r2.lv):
		Kit.text(self, Vector2(dx, y + 12), "需要 %d 级工作台。" % int(r2.lv), RED)
	if msg_t > 0.0:
		Kit.text(self, Vector2(dx, 298), msg, Color(GREEN if msg_ok else RED, clampf(msg_t / 0.3, 0.0, 1.0)))
	var pinned: bool = Game.flags.get("recipe_plan", "") == r2.out[0]
	Kit.button(self, track_btn, "取消追踪" if pinned else "追踪这份配方", "", GREEN, track_btn.has_point(mouse), true)
	Kit.button(self, craft_btn, "制作", "", ACC, craft_btn.has_point(mouse), Base.recipe_ok(r2))
	Kit.keys(self, Vector2(18, 346), [["左键", "选择配方"], ["双击", "制作"], ["滚轮", "翻页"], ["Esc", "关闭"]])
