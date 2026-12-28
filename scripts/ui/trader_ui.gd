class_name TraderUI
extends InvUI
## Trader screen: player gear + stash grid + trader stock list. Click stock to buy (goes to stash),
## drop an item on the stock panel to sell.

var giver := "trader"
var trader_name := "老葛"
var stock: Array = []
var panel := Rect2(412, 8, 220, 344)
var scroll := 0
const ROW := 17
const SELL_MUL := 0.5
const ROWS := 16
const TYPE_ORDER := ["weapon", "ammo", "mod", "armor", "backpack", "throwable", "flare", "med", "food", "drink", "key", "valuable"]
var locked_n := 0          # goods that need more reputation
var locked_rep := 0        # ... and the next reputation step that unlocks some


func _ready() -> void:
	other = Game.stash
	other_title = "仓库"
	compact = true
	extra_draw = _draw_trader
	super._ready()
	var rep := Game.rep_of(giver)
	for s in Quests.STOCK[giver]:
		if rep >= s[1]:
			stock.append(s[0])
		else:
			locked_n += 1
			locked_rep = s[1] if locked_rep == 0 else mini(locked_rep, s[1])
	stock.sort_custom(_stock_before)


## Shelf order: by kind, then by price.
static func _stock_before(a: String, b: String) -> bool:
	var da := Items.get_def(a)
	var db_ := Items.get_def(b)
	var ka := TYPE_ORDER.find(da.get("type", ""))
	var kb := TYPE_ORDER.find(db_.get("type", ""))
	if ka != kb:
		return ka < kb
	return int(da.get("price", 0)) < int(db_.get("price", 0))


static func buy_qty(id: String) -> int:
	var d := Items.get_def(id)
	if d.get("type", "") == "ammo":
		return 20 if d.stack >= 40 else 10
	return 1


static func buy_price(id: String) -> int:
	return int(Items.get_def(id).get("price", 0) * buy_qty(id) * 1.15 * Skills.buy_mul())


static func sell_price(it: Dictionary) -> int:
	var d := Items.get_def(it.id)
	if it.data.get("relief", false):
		return int(Gunsmith.mods_value(it) * SELL_MUL) if d.get("type") == "weapon" else 0
	var mul := SELL_MUL
	if d.get("type", "") == "valuable":
		mul = 0.65
	elif d.get("type", "") == "weapon":
		mul = 0.35
	var p: float = d.get("price", 0) * it.n * mul
	if d.get("type", "") == "armor":
		var wear := minf(float(it.data.get("durability", 1)), float(it.data.get("appraisal", INF)))
		p *= clampf(wear / float(d.durability), 0.2, 1.0)
	if it.data.has("uses"):
		p *= float(it.data.uses) / d.get("uses", 1)
	if d.get("type", "") == "weapon":
		p *= 0.3 + 0.7 * Items.cond_of(it) / 100.0
	p += Gunsmith.mods_value(it) * SELL_MUL
	return int(p * Skills.sell_mul())


func _trade_note(it: Dictionary, shelf: bool) -> String:
	if shelf:
		if Items.is_firearm(it.id):
			var ammo := "a_" + str(Items.get_def(it.id).caliber)
			if Game.count_owned(ammo) == 0:
				return "空枪 %d · 加一盒弹 %d" % [buy_price(it.id),buy_price(it.id)+buy_price(ammo)]
		return "购入价 %d" % buy_price(it.id)
	var p := sell_price(it)
	return "整组回收 %d" % p if p > 0 else "无回收价值"


func _price_mul(_it: Dictionary) -> float:
	return 1.0


func _row_rect(i: int) -> Rect2:
	return Rect2(panel.position.x + 5, panel.position.y + 34 + (i - scroll) * ROW, panel.size.x - 14, ROW)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and panel.has_point(event.position):
		mouse = event.position
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll = clamp(scroll + 1, 0, max(0, stock.size() - ROWS))
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = max(0, scroll - 1)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT and held.is_empty():
			for i in range(scroll, stock.size()):
				if _row_rect(i).has_point(mouse):
					_buy(stock[i])
			accept_event()
			return
	super._gui_input(event)


func _buy(id: String) -> void:
	var price := buy_price(id)
	if Game.money < price:
		toast("钱不够")
		Sfx.ui("ui_error")
		return
	var left := Game.stash.add(id, buy_qty(id))
	if left > 0:
		Game.stash.take(id, buy_qty(id) - left)
		toast("仓库满了")
		Sfx.ui("ui_error")
		return
	Game.money -= price
	Sfx.ui("ui_buy")
	toast("购买 %s  -%d" % [Items.name_of(id), price])


func _drop() -> void:
	if panel.has_point(mouse) and not held.is_empty():
		var p := sell_price(held)
		if p <= 0:
			_return_held()
			toast("无回收价值，已放回")
			return
		Game.money += p
		toast("出售 %s  +%d" % [Items.name_of(held.id), p])
		Sfx.ui("ui_buy")
		held = {}
		Game.reconcile_story_item()
		_after_change()
		return
	super._drop()


func _sell_hook(it: Dictionary, inv: Inventory) -> void:
	var p := sell_price(it)
	if p <= 0:
		toast("无回收价值")
		return
	inv.remove(it)
	Game.reconcile_story_item()
	Game.money += p
	toast("出售 %s  +%d" % [Items.name_of(it.id), p])
	Sfx.ui("ui_buy")


func _draw_trader(_c: Control) -> void:
	var money := Color8(240, 214, 146)
	Kit.panel(self, panel)
	Kit.head(self, panel, trader_name + "的货", "资金 %d" % Game.money, TXT, money)
	Kit.text(self, panel.position + Vector2(8, 28.5), "物品", Kit.OFF, Kit.S)
	Kit.text(self, Vector2(panel.end.x - 12, panel.position.y + 28.5), "价格", Kit.OFF, Kit.S, 1.0)
	for i in range(scroll, mini(stock.size(), scroll + ROWS)):
		var id: String = stock[i]
		var r := _row_rect(i)
		Kit.row(self, r, false, r.has_point(mouse) and held.is_empty())
		var q := buy_qty(id)
		var pr := buy_price(id)
		var can := Game.money >= pr
		Icons.draw(self, Icons.tex(id), Rect2(r.position + Vector2(3, 1), Vector2(38, 15)), false, Color(1, 1, 1, 1.0 if can else 0.5))
		var y := r.position.y + 11.6
		Kit.text(self, Vector2(r.position.x + 46, y), Items.name_of(id), TXT if can else Kit.OFF)
		if q > 1:
			Kit.text(self, Vector2(r.position.x + 49 + Kit.width(Items.name_of(id)), y), "×%d" % q, DIM, Kit.S)
		Kit.text(self, Vector2(r.end.x - 3, y), str(pr), money if can else Color8(160, 84, 68), Kit.M, 1.0)
		if i > scroll:
			Kit.hline(self, r.position.x + 2, r.end.x - 2, r.position.y, Color(1, 1, 1, 0.035))
	Kit.scroll(self, panel.end.x - 6.0, panel.position.y + 34, ROWS * ROW, scroll, ROWS, stock.size())
	var fy := panel.end.y - 26.0
	Kit.hline(self, panel.position.x + 6, panel.end.x - 6, fy)
	if not held.is_empty():
		var a := 0.5 + 0.3 * sin(Game.ms() * 0.01)
		Kit.frame(self, panel.grow(-1.5), Color(Kit.GOLD, a), 3.0)
		Kit.text(self, Vector2(panel.get_center().x, fy + 16), ("放到这里出售  +%d" % sell_price(held)) if sell_price(held) > 0 else "无回收价值 · 松开放回", ACC, Kit.L, 0.5, true)
	else:
		Kit.keys(self, Vector2(panel.position.x + 8, fy + 11.5), [["左键", "购买"], ["拖到这里", "出售"], ["Tab", "关闭"]])
		if locked_n > 0:
			Kit.text(self, Vector2(panel.position.x + 8, fy + 22), "声望到 %d 会有新货（还有 %d 种没拿出来）" % [locked_rep, locked_n], Color8(176, 146, 88), Kit.S)
		for i in range(scroll, mini(stock.size(), scroll + ROWS)):
			if _row_rect(i).has_point(mouse):
				_tooltip(Inventory.new_item(stock[i], buy_qty(stock[i])), true)
