class_name SkillUI
extends Control
## Skill tree screen (K). Three branches, click a node to spend a point.

signal closed

const TXT := Kit.TXT
const DIM := Kit.DIM
const ACC := Kit.ACC
const GREEN := Kit.GREEN
const NODE := 30
const COL_W := 196
const ORIGIN := Vector2(28, 78)
const TIER_H := 58

var mouse := Vector2.ZERO
var flash := {}   # id -> t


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


func node_rect(id: String) -> Rect2:
	var n: Dictionary = Skills.TREE[id]
	var bi := 0
	for i in Skills.BRANCHES.size():
		if Skills.BRANCHES[i].id == n.branch:
			bi = i
	var x := ORIGIN.x + bi * (COL_W + 6) + int(n.lane) * 98
	var y := ORIGIN.y + int(n.tier) * TIER_H
	return Rect2(x, y, NODE, NODE)


func _node_at(p: Vector2) -> String:
	for id in Skills.TREE:
		if node_rect(id).grow(2).has_point(p):
			return id
	return ""


func _process(delta: float) -> void:
	for k in flash.keys():
		flash[k] -= delta
		if flash[k] <= 0.0:
			flash.erase(k)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		mouse = event.position
		var id := _node_at(mouse)
		if id != "":
			try_learn(id)
	if not (event is InputEventKey):
		accept_event()   # keys stay free for _input and global keys (F11)


func try_learn(id: String) -> bool:
	if Skills.learn(id):
		flash[id] = 0.5
		Sfx.ui("ui_buy")
		Game.save_game()
		return true
	Sfx.ui("ui_close", -6.0)
	return false


## Keys are read in _input, before the GUI: this screen holds focus, and a focused control's _gui_input
## (plus Godot's own Tab = "focus next") used to eat Tab / Esc / I / E before _unhandled_key_input saw them.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if event.is_pressed() and not event.is_echo():
		if event.is_action("skills") or event.is_action("pause") or event.is_action("inventory"):
			close()
			get_viewport().set_input_as_handled()


# ================================================================== draw
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.01, 0.012, 0.014, 0.62))
	var win := Rect2(8, 8, 624, 344)
	Kit.panel(self, win)
	Kit.head(self, win, "技能", "可用技能点 %d" % Game.skill_points, TXT, ACC if Game.skill_points > 0 else DIM)
	var need := Skills.xp_need(Game.level)
	Kit.text(self, Vector2(64, 20.4), "等级 %d" % Game.level, Color8(240, 214, 146), Kit.M, 0.0, true)
	Kit.bar(self, Rect2(112, 14.6, 170, 4), float(Game.xp) / need, Color8(226, 194, 116))
	Kit.text(self, Vector2(290, 20.2), "%d / %d 经验" % [Game.xp, need], DIM, Kit.S)
	for i in Skills.BRANCHES.size():
		var b: Dictionary = Skills.BRANCHES[i]
		var x := ORIGIN.x + i * (COL_W + 6)
		var r := Rect2(x - 12, 34, COL_W, 296)
		Kit.grad(self, r, Color(b.col, 0.13), Color(b.col, 0.02))
		Kit.frame(self, r, Color(b.col, 0.3))
		var spent := 0
		for id in Skills.TREE:
			if Skills.TREE[id].branch == b.id:
				spent += Skills.rank(id)
		Kit.text(self, Vector2(x - 3, 50), b.name, b.col, Kit.L, 0.0, true)
		Kit.text(self, Vector2(r.end.x - 8, 49.6), "已投入 %d" % spent, DIM, Kit.S, 1.0)
		Kit.hline(self, r.position.x, r.end.x, 57, Color(b.col, 0.2))
	# what opens what
	for id in Skills.TREE:
		var req: Array = Skills.TREE[id].req
		if req.is_empty():
			continue
		var a := node_rect(req[0])
		var bb := node_rect(id)
		var c := Color(_branch_col(id), 0.75) if Skills.req_met(id) else Color(1, 1, 1, 0.14)
		var p0 := Vector2(a.get_center().x, a.end.y + 8.0)
		var p1 := Vector2(bb.get_center().x, bb.position.y - 1.0)
		var my := (p0.y + p1.y) * 0.5
		var w := Kit.hair(2.0)
		draw_rect(Rect2(p0.x - w * 0.5, p0.y, w, my - p0.y), c)
		draw_rect(Rect2(minf(p0.x, p1.x) - w * 0.5, my, absf(p1.x - p0.x) + w, w), c)
		draw_rect(Rect2(p1.x - w * 0.5, my, w, p1.y - my), c)
	for id in Skills.TREE:
		_draw_node(id)
	Kit.keys(self, Vector2(18, 345), [["左键", "投入技能点"], ["K", "关闭"]])
	var regions := []
	for region in Regions.LIST:
		if Regions.unlocked(region):
			regions.append("%s %d/9" % [Regions.info(region).name, Raid.Fieldwork.points(region)])
	Kit.text(self, Vector2(622, 345), "撤离积累熟练度 · " + "   ".join(regions), DIM, Kit.S, 1.0)
	var h := _node_at(mouse)
	if h != "":
		_tooltip(h)


func _branch_col(id: String) -> Color:
	for b in Skills.BRANCHES:
		if b.id == Skills.TREE[id].branch:
			return b.col
	return TXT


func _draw_node(id: String) -> void:
	var n: Dictionary = Skills.TREE[id]
	var r := node_rect(id)
	var rk := Skills.rank(id)
	var mx := int(n.max)
	var bc := _branch_col(id)
	var avail := Skills.can_learn(id)
	var unlocked := Skills.req_met(id)
	var edge := Color(1, 1, 1, 0.16)
	var txt := Kit.OFF
	var k := 0.0                # how much of the branch's colour
	if rk >= mx:
		k = 0.62
		edge = bc
		txt = TXT
	elif rk > 0:
		k = 0.36
		edge = Color(bc, 0.75)
		txt = TXT
	elif unlocked:
		txt = DIM
		edge = Color(1, 1, 1, 0.34)
	if r.grow(2).has_point(mouse):
		k += 0.14
	if flash.has(id):
		k += flash[id]
	var base := Color(0.07, 0.075, 0.075)
	Kit.grad(self, r, base.lerp(bc, minf(k, 1.0)), base.lerp(bc.darkened(0.45), minf(k, 1.0) * 0.8))
	Kit.frame(self, r, edge, 1.4)
	if avail:
		Kit.frame(self, r.grow(2), Color(ACC, 0.55 + 0.35 * sin(Game.ms() * 0.008)), 1.4)
	Kit.text(self, Vector2(r.get_center().x, r.position.y + 18.4), n.short, txt, Kit.M, 0.5, rk > 0)
	# ranks
	var pw := 5.0
	var px := r.get_center().x - (mx * pw + (mx - 1) * 2.0) * 0.5
	for i in mx:
		draw_rect(Rect2(px + i * (pw + 2.0), r.end.y + 3.0, pw, 2.0), bc if i < rk else Color(1, 1, 1, 0.16))
	Kit.text(self, Vector2(r.end.x + 6, r.position.y + 12.5), n.name, TXT if rk > 0 else (DIM if unlocked else Kit.OFF))
	Kit.text(self, Vector2(r.end.x + 6, r.position.y + 24), "%d / %d" % [rk, mx], bc if rk > 0 else Kit.OFF, Kit.S)


func _tooltip(id: String) -> void:
	var n: Dictionary = Skills.TREE[id]
	var rk := Skills.rank(id)
	var lines: Array = []
	if rk > 0:
		lines.append(["现在：" + Skills.effect_text(id, rk), GREEN])
	if rk < int(n.max):
		lines.append(["下一级：" + Skills.effect_text(id, rk + 1), TXT])
	var req: Array = n.req
	if not req.is_empty():
		lines.append(["需要 %s %d 级" % [Skills.TREE[req[0]].name, int(req[1])], GREEN if Skills.req_met(id) else Kit.RED])
	if Skills.can_learn(id):
		lines.append(["点击学习，消耗 1 个技能点", ACC])
	elif rk < int(n.max) and Game.skill_points <= 0 and Skills.req_met(id):
		lines.append(["没有可用的技能点", DIM])
	var head := "%s  %d / %d" % [n.name, rk, int(n.max)]
	var w := Kit.width(head, Kit.L, true)
	for l in lines:
		w = maxf(w, Kit.width(l[0]))
	var h := lines.size() * 12.5 + 25.0
	var p := mouse + Vector2(10, 9)
	if p.x + w + 18 > Game.VIEW.x:
		p.x = mouse.x - w - 24
	if p.y + h > Game.VIEW.y - 2:
		p.y = Game.VIEW.y - h - 2
	Kit.panel(self, Rect2(p, Vector2(w + 16, h)), 0.985)
	Kit.text(self, p + Vector2(8, 14), head, _branch_col(id), Kit.L, 0.0, true)
	for i in lines.size():
		Kit.text(self, p + Vector2(8, 28.5 + i * 12.5), lines[i][0], lines[i][1])
