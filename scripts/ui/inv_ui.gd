class_name InvUI
extends Control
## Grid inventory screen: equipment + pockets + bag on the left, an "other" inventory on the right
## (loot container / stash). Drag & drop, R rotate, Ctrl+click quick move, right-click use/equip.

signal closed

const CELL := 18
const TXT := Kit.TXT
const DIM := Kit.DIM
const ACC := Kit.ACC
const GREEN := Kit.GREEN
const RED := Kit.RED
const TYPE_COL := {"weapon": Color8(58, 52, 46), "ammo": Color8(60, 56, 40), "med": Color8(40, 60, 48),
	"food": Color8(60, 52, 38), "drink": Color8(38, 50, 62), "valuable": Color8(64, 58, 36), "armor": Color8(48, 54, 58),
	"backpack": Color8(56, 48, 40), "key": Color8(70, 60, 30), "misc": Color8(46, 46, 46)}
const SLOT_NAMES := {"w0": "主武器", "w1": "副武器", "armor": "护甲", "bag": "背包"}

var raid: Node = null
var other: Inventory = null
var other_box: Node = null
var other_title := ""
var compact := false       # beside a trader: no figure, everything in one column
var slot_rects := {}
var panels: Array = []     # Rect2 of the windows; outside of them things are dropped on the ground
var doll: Doll = null
static var _preview: Doll
static var _preview_owner := 0
const DOLL_R := Rect2(14, 116, 106, 178)
var grids: Array = []  # [{inv, pos}]
var held := {}
var held_from: Variant = null   # Inventory or slot name String
var held_orig := Vector2i.ZERO
var held_orig_rot := false
var grab := Vector2.ZERO
var mouse := Vector2.ZERO
var flash_msg := ""
var flash_t := 0.0
var rare_flash := {}      # item uid -> seconds left of the gold "rare find" border
var extra_draw: Callable  # optional (hub/trader overlay)


## Compile the inventory studio's materials with the first scene. Only the
## inventory uses continuous rendering. The studio survives scene changes.
static func warm_preview() -> void:
	if is_instance_valid(_preview):
		return
	_preview = Doll.new()
	_preview.size = Vector2i(DOLL_R.size * 4.0)
	_preview.process_mode = Node.PROCESS_MODE_PAUSABLE
	Game.add_child(_preview)
	_preview.dress()
	_preview.pose(0.0)
	_preview.set_process(false)
	_preview.render_target_update_mode = SubViewport.UPDATE_ONCE


func _exit_tree() -> void:
	# A new inventory may already have opened while this one was queued for deletion.
	if _preview_owner == get_instance_id() and is_instance_valid(doll):
		_preview_owner = 0
		doll.set_process(false)
		doll.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _ready() -> void:
	size = Game.VIEW
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	theme = Game.theme
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if other_box and not other_box.searched and not other_box.search_started:
		other_box.search_started = true
		other_box.unseen = other.items.duplicate()
	Sfx.ui("ui_open")
	_layout()
	if not compact and DisplayServer.get_name() != "headless":
		warm_preview()
		_preview_owner = get_instance_id()
		doll = _preview
		doll.dress()
		doll.set_process(true)
		doll.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _layout() -> void:
	grids.clear()
	panels.clear()
	var at: Vector2
	if compact:
		slot_rects = {"w0": Rect2(14, 30, 108, 34), "w1": Rect2(14, 67, 108, 34), "armor": Rect2(14, 104, 52.5, 40), "bag": Rect2(69.5, 104, 52.5, 40)}
		at = Vector2(14, 160)
		panels.append(Rect2(8, 8, 120, 160 + Game.pockets.h * CELL + (16 + Game.bag.h * CELL if Game.bag else 0)))
	else:
		slot_rects = {"w0": Rect2(14, 30, 168, 41), "w1": Rect2(14, 74, 168, 41), "armor": Rect2(124, 120, 58, 54), "bag": Rect2(124, 178, 58, 54)}
		at = Vector2(202, 42)
		panels.append(Rect2(8, 8, 180, 314))
		panels.append(Rect2(194, 8, 124, 42 + Game.pockets.h * CELL + (16 + Game.bag.h * CELL if Game.bag else 0)))
	grids.append({"inv": Game.pockets, "pos": at, "title": "口袋"})
	if Game.bag:
		grids.append({"inv": Game.bag, "pos": at + Vector2(0, Game.pockets.h * CELL + 16), "title": Game.bag.title})
	if other:
		var op := Vector2(142 if compact else 332, 30)
		grids.append({"inv": other, "pos": op, "title": other_title})
		panels.append(Rect2(op - Vector2(7, 22), Vector2(other.w, other.h) * CELL + Vector2(14, 28)))


func _over_panel(p: Vector2) -> bool:
	return panels.any(func(r: Rect2) -> bool: return r.has_point(p))


func _process(delta: float) -> void:
	flash_t -= delta
	for k in rare_flash.keys():
		rare_flash[k] -= delta
		if rare_flash[k] <= 0.0:
			rare_flash.erase(k)
	if other_box and not other_box.searched and not other_box.unseen.is_empty():
		other_box.search_elapsed += delta
		var duration := 0.45 * Skills.search_mul() * (0.8 if raid and raid.fieldwork.active("search") else 1.0)
		if other_box.search_elapsed >= duration:
			other_box.search_elapsed -= duration
			Sfx.ui("search", -6.0)
			var found: Dictionary = other_box.unseen.pop_front()
			if Items.is_rare(found.id):
				rare_flash[found.uid] = 1.4
				Sfx.ui("find_rare", -7.0)
			if other_box.unseen.is_empty():
				_mark_searched()
	elif other_box and not other_box.searched:
		_mark_searched()
	queue_redraw()


func _mark_searched() -> void:
	if other_box.searched:
		return
	other_box.searched = true
	if raid and not raid.is_hub() and other_box.kind != "corpse":
		raid.field_action("search")
		Game.add_xp({"safe": 40, "airdrop": 60, "radstash": 35}.get(other_box.kind, 8), "搜索")


func close() -> void:
	if not held.is_empty():
		_return_held()
	closed.emit()
	queue_free()


func toast(s: String) -> void:
	flash_msg = s
	flash_t = 1.8


# ================================================================== input
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = event.position
	elif event is InputEventMouseButton and event.pressed:
		mouse = event.position
		if event.button_index == MOUSE_BUTTON_LEFT:
			if held.is_empty():
				_pick(event.ctrl_pressed or event.shift_pressed, event.double_click)
			else:
				_drop()
		elif event.button_index == MOUSE_BUTTON_RIGHT and held.is_empty():
			_use_under_mouse()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not held.is_empty() and (mouse - _press_pos).length() > 4.0:
			_drop()
	if not (event is InputEventKey):
		accept_event()   # keys stay free for _input and global keys (F11)


var _press_pos := Vector2.ZERO


## Keys are read in _input, before the GUI: this screen holds focus, and a focused control's _gui_input
## (plus Godot's own Tab = "focus next") used to eat Tab / Esc / I / E before _unhandled_key_input saw them.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if event.is_pressed() and not event.is_echo():
		if event.is_action("inventory") or event.is_action("pause") or event.is_action("interact"):
			close()
			get_viewport().set_input_as_handled()
		elif held.is_empty() and not mod_ui and ((event.physical_keycode == KEY_X and other_box) or (event.physical_keycode == KEY_C and (other_box or _camp_stock()))):
			_take_needed(event.physical_keycode == KEY_C)
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.physical_keycode == KEY_F and held.is_empty():
			var u := _item_under(mouse)
			if not u.is_empty() and Items.get_def(u[0].id).get("type", "") == "weapon":
				if Items.get_def(u[0].id).get("melee", false):
					toast("近战物体不能安装枪械配件")
				else:
					open_mods(u[0])
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.physical_keycode == KEY_R and not held.is_empty():
			var d := Items.get_def(held.id)
			if d.w != d.h:
				held.rot = not held.rot
				grab = Vector2(grab.y, grab.x)
			get_viewport().set_input_as_handled()


var mod_ui: ModUI = null


func open_mods(w_it: Dictionary) -> void:
	if mod_ui:
		return
	mod_ui = ModUI.new()
	mod_ui.weapon_it = w_it
	mod_ui.raid = raid
	mod_ui.closed.connect(func():
		mod_ui = null
		grab_focus()
		_after_change())
	add_child(mod_ui)


func _grid_at(p: Vector2) -> Dictionary:
	for g in grids:
		var inv: Inventory = g.inv
		var r := Rect2(g.pos, Vector2(inv.w, inv.h) * CELL)
		if r.has_point(p):
			return g
	return {}


func _slot_at(p: Vector2) -> String:
	for k in slot_rects:
		if slot_rects[k].has_point(p):
			return k
	return ""


func _item_under(p: Vector2) -> Array:
	var g := _grid_at(p)
	if not g.is_empty():
		var inv: Inventory = g.inv
		var c := Vector2i(((p - g.pos) / CELL).floor())
		var it := inv.item_at(c.x, c.y)
		if not it.is_empty():
			if inv == other and other_box and other_box.unseen.has(it):
				return []
			return [it, inv]
		return []
	var s := _slot_at(p)
	if s != "" and not Game.gear[s].is_empty():
		return [Game.gear[s], s]
	return []


func _pick(quick: bool, dbl: bool) -> void:
	var u := _item_under(mouse)
	if u.is_empty():
		return
	var it: Dictionary = u[0]
	var src: Variant = u[1]
	if quick or dbl:
		_quick_move(it, src)
		return
	held = it
	held_from = src
	held_orig = Vector2i(it.x, it.y)
	held_orig_rot = it.rot
	_press_pos = mouse
	if src is Inventory:
		grab = mouse - (_grid_pos(src) + Vector2(it.x, it.y) * CELL)
		src.remove(it)
	else:
		grab = Vector2(8, 8)
		_unequip(src)
	Sfx.ui("ui_pick")


func _grid_pos(inv: Inventory) -> Vector2:
	for g in grids:
		if g.inv == inv:
			return g.pos
	return Vector2.ZERO


func _drop() -> void:
	var p := mouse
	# drop an attachment onto a weapon -> install (swap with the old one, which becomes held)
	if Items.get_def(held.id).get("type", "") == "mod":
		var u := _item_under(p)
		if not u.is_empty() and Items.get_def(u[0].id).get("type", "") == "weapon":
			var w_it: Dictionary = u[0]
			if Gunsmith.fits(w_it.id, held.id):
				var old := ModUI.install_item(w_it, held.id)
				var r := ModUI.clamp_ammo(w_it)
				if r[1] > 0:
					Game.pockets.add(r[0], r[1])
				toast("已安装 %s" % Items.name_of(held.id))
				Sfx.ui("ui_drop")
				held = {}
				if old != "":
					held = Inventory.new_item(old)
					held_from = Game.pockets
					held_orig = Vector2i(-99, -99)
					grab = Vector2(6, 6)
				_after_change()
			else:
				toast("%s 装不到 %s 上" % [Items.name_of(held.id), Items.name_of(w_it.id)])
				Sfx.ui("ui_error")
			return
	var g := _grid_at(p)
	if not g.is_empty():
		var inv: Inventory = g.inv
		var tl := Vector2i(((p - grab - g.pos) / CELL + Vector2(0.5, 0.5)).floor())
		# merge stacks
		var under := inv.item_at(int((p.x - g.pos.x) / CELL), int((p.y - g.pos.y) / CELL))
		var d := Items.get_def(held.id)
		if inv == other and other_box and other_box.unseen.has(under):
			toast("这格物品还没搜完")
			return
		if not under.is_empty() and under.id == held.id and d.stack > 1 and under.n < d.stack:
			var t: int = min(held.n, d.stack - under.n)
			under.n += t
			held.n -= t
			inv.changed.emit()
			Sfx.ui("ui_drop")
			if held.n <= 0:
				held = {}
				_after_change()
			return
		if inv == Game.bag and held.get("data", {}).has("inv"):
			toast("背包不能放进背包")
			Sfx.ui("ui_error")
			return
		if _can_accept(inv, held) and inv.place(held, tl.x, tl.y):
			Sfx.ui("ui_drop")
			held = {}
			_after_change()
			return
		Sfx.ui("ui_error")
		return
	var s := _slot_at(p)
	if s != "":
		if _equip(s, held):
			held = {}
			_after_change()
		else:
			Sfx.ui("ui_error")
		return
	# outside: drop on ground (raid) else return
	if raid and not raid.is_hub() and not _over_panel(p):
		raid.drop_to_ground(held)
		held = {}
		Sfx.ui("ui_drop")
		_after_change()
		return
	_return_held()


func _can_accept(inv: Inventory, it: Dictionary) -> bool:
	if has_method("_accept_hook"):
		return call("_accept_hook", inv, it)
	return true


func _return_held() -> void:
	if held.is_empty():
		return
	if held_from is Inventory:
		held.rot = held_orig_rot
		var inv: Inventory = held_from
		if not inv.place(held, held_orig.x, held_orig.y):
			if not inv.auto_place(held):
				Game.pockets.add_item(held)
	elif held_from is String:
		_equip(held_from, held)
	held = {}
	_after_change()


func _after_change() -> void:
	_layout()
	if raid:
		raid.sync_player_from_gear()
	if doll:
		doll.dress()


# ================================================================== equipment
func _slot_ok(s: String, it: Dictionary) -> bool:
	var t: String = Items.get_def(it.id).get("type", "")
	match s:
		"w0", "w1": return t == "weapon"
		"armor": return t == "armor"
		"bag": return t == "backpack"
	return false


func _equip(s: String, it: Dictionary) -> bool:
	if not _slot_ok(s, it):
		toast("这里只能放%s" % SLOT_NAMES[s])
		return false
	var old: Dictionary = Game.gear[s]
	if not old.is_empty():
		# swap: old item goes where the new one came from
		if s == "bag":
			old = Game.unequip_bag()
		var dest: Inventory = held_from if held_from is Inventory else Game.pockets
		if not dest.auto_place(old) and not Game.pockets.auto_place(old):
			if s == "bag":
				Game.equip_bag(old)
			toast("没有空间放下替换的装备")
			return false
	if s == "bag":
		Game.equip_bag(it)
	else:
		Game.gear[s] = it
	if raid:
		Sfx.play("equip", raid.player.global_position, -6.0)
	else:
		Sfx.ui("equip")
	return true


func _unequip(s: String) -> void:
	if s == "bag":
		Game.unequip_bag()
	else:
		if raid:
			raid.sync_gear_from_player()
		Game.gear[s] = {}
	_layout()


func _quick_move(it: Dictionary, src: Variant) -> void:
	if other_box and not other_box.searched:
		if src == other and other_box.unseen.has(it):
			return
	var targets: Array = []
	if src is String:
		# At the camp stash, put unequipped gear away before filling pockets.
		targets = [other, Game.pockets, Game.bag] if other != null and other == Game.stash else [Game.pockets, Game.bag, other]
	elif src == other:
		targets = [Game.pockets, Game.bag]
	else:
		targets = [other] if other else []
	for t in targets:
		if t == null:
			continue
		if not _can_accept(t, it):
			continue
		if src is String:
			_unequip(src)
		else:
			src.remove(it)
		# Do not merge an incoming stack into an undiscovered one.
		var placed: bool = t.auto_place(it) if t == other and other_box and not other_box.searched else t.add_item(it)
		if placed:
			Sfx.ui("ui_drop")
			_after_change()
			return
		# failed -> put back
		if src is String:
			_equip(src, it)
		else:
			src.auto_place(it)
	toast("空间不足")
	Sfx.ui("ui_error")


## Collect just the deficit. Shared items are counted once per objective, with
## main quest goods placed before side jobs, then the pinned construction plan.
static func needed_items() -> Dictionary:
	var needs := {}
	for main in [true, false]:
		for q in Game.quests:
			if Quests.is_main(q.id) != main:
				continue
			var d := Quests.get_def(q.id)
			if d.get("type") == "fetch":
				needs[d.item] = int(needs.get(d.item, 0)) + int(d.count)
			for cost in d.get("use", []):
				var left := maxi(0, int(d.count) - int(q.get("progress", 0)))
				needs[cost[0]] = int(needs.get(cost[0], 0)) + int(cost[1]) * left
	var plan := Base.plan()
	if plan != "":
		for mat in Base.next_def(plan).mats:
			needs[mat[0]] = int(needs.get(mat[0], 0)) + int(mat[1])
	for mat in Base.recipe_plan().get("mats", []):
		needs[mat[0]] = int(needs.get(mat[0], 0)) + int(mat[1])
	for id in needs.keys():
		needs[id] -= Game.count_owned(id)
		if needs[id] <= 0:
			needs.erase(id)
	return needs


# Carried reserve only. Stock at camp cannot be used to reload in the field.
static func reserve_target(gun_def: Dictionary) -> int:
	var mag := int(gun_def.mag)
	return maxi(mag * 2, mini(120,mag * 4)) if "m_badger" in Game.quests_done else mag * 2


static func supply_needs() -> Dictionary:
	var needs := {}
	for gun in [Game.gear.w0, Game.gear.w1]:
		if gun.is_empty() or not Items.is_firearm(gun.id):
			continue
		var d := Items.get_def(gun.id)
		var id := "a_" + str(d.caliber)
		needs[id] = maxi(needs.get(id, 0), reserve_target(d))
	needs["bandage"] = 2
	needs["medkit"] = 1
	for id in needs.keys():
		for inv in Game.carried_invs():
			needs[id] -= inv.count(id)
		if needs[id] <= 0:
			needs.erase(id)
	return needs


func _camp_stock() -> bool:
	return other != null and other == Game.stash and not other_box and (not raid or raid.is_hub())


func _take_needed(supplies := false) -> int:
	if not held.is_empty() or not other:
		return 0
	if other == Game.stash:
		if not supplies or not _camp_stock():
			return 0
	elif not other_box or other != other_box.inv:
		return 0
	elif not other_box.searched:
		toast("搜完后按 C 补给" if supplies else "搜完后按 X 收取缺料")
		return 0
	var count := 0
	var full := false
	var needs := supply_needs() if supplies else needed_items()
	for id in needs:
		for it in other.items.duplicate():
			if it.id != id or needs[id] <= 0:
				continue
			var requested := mini(it.n, needs[id])
			var left := requested
			for inv in Game.carried_invs():
				if left > 0 and _can_accept(inv, it):
					left = inv.add(id, left, it.data)
			full = full or left > 0
			var moved := requested - left
			if moved > 0:
				it.n -= moved
				needs[id] -= moved
				count += moved
				if it.n == 0:
					other.remove(it)
				else:
					other.changed.emit()
	if count > 0:
		_after_change()
		Sfx.ui("ui_drop")
		toast("已收取 %d 件%s" % [count, " · 空间不足，余下留在原处" if full else ""])
	else:
		toast("空间不足" if full else ("没有需要的弹药或药品" if supplies else "这里没有需要的物资"))
	return count


func _use_under_mouse() -> void:
	var u := _item_under(mouse)
	if u.is_empty():
		return
	var it: Dictionary = u[0]
	var src: Variant = u[1]
	if src is String:
		_quick_move(it, src)
		return
	var inv: Inventory = src
	var d := Items.get_def(it.id)
	match d.get("type", ""):
		"weapon":
			var s := "w0" if Game.gear.w0.is_empty() else ("w1" if Game.gear.w1.is_empty() else "w0")
			if raid and s == "w0" and not Game.gear.w0.is_empty() and raid.player.slot_i == 1:
				s = "w1"
			held_from = inv
			inv.remove(it)
			if not _equip(s, it):
				inv.auto_place(it)
			_after_change()
		"armor", "backpack":
			var s2 := "armor" if d.type == "armor" else "bag"
			held_from = inv
			inv.remove(it)
			if not _equip(s2, it):
				inv.auto_place(it)
			_after_change()
		"flare":
			if raid and not raid.is_hub() and raid.events:
				var fp: Player = raid.player
				if fp.use_timer > 0.0:
					return
				if not raid.events.flare.is_empty():
					raid.hud.toast("已经呼叫过撤离了")
					return
				var finv: Inventory = inv
				var fit: Dictionary = it
				fp.start_use(it.id, d.get("use_time", 1.5), func(): raid.events.use_flare(fit, finv))
				close()
			else:
				Sfx.ui("ui_error")
		"med", "food", "drink":
			if raid:
				var p: Player = raid.player
				if p.use_timer > 0.0:
					return
				p.start_use(it.id, d.get("use_time", 2.0), func(): Game.apply_consumable(it, inv, p))
				close()
			else:
				Game.apply_consumable(it, inv, null)
				Sfx.ui("use_food" if d.type != "med" else "use_med")
		_:
			if has_method("_sell_hook"):
				call("_sell_hook", it, inv)


# ================================================================== drawing
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.01, 0.012, 0.014, 0.6))
	for r: Rect2 in panels:
		Kit.panel(self, r)
	var w: float = 0.0
	for inv in Game.carried_invs():
		w += inv.weight()
	w += Game.gear_weight()
	var lim := Skills.carry_limit()
	var pr: Rect2 = panels[0]
	var wt := "%.1f / %d kg" % [w, int(lim)]
	Kit.head(self, pr, "装备", "" if not compact else wt, TXT, DIM if w <= lim else ACC)
	if not compact:
		Kit.head(self, panels[1], "随身物品")
		_draw_body(w, lim)
	for k in slot_rects:
		_draw_slot(k)
	for g in grids:
		var inv: Inventory = g.inv
		if inv == other:
			var gw := inv.weight()
			Kit.head(self, panels[-1], g.title + (" · C 补给" if _camp_stock() else ""), "%.1f kg" % gw if gw > 0.0 and (not other_box or other_box.searched) else "")
		else:
			Kit.text(self, g.pos + Vector2(0, -4), g.title, DIM, Kit.S)
		_draw_grid(inv, g.pos)
	if mod_ui == null:
		_draw_hints()
	if extra_draw.is_valid():
		extra_draw.call(self)
	if held.is_empty():
		var u := _item_under(mouse)
		if not u.is_empty():
			_tooltip(u[0])
	else:
		_draw_held()
	if flash_t > 0.0:
		var a := clampf(flash_t / 0.3, 0.0, 1.0)
		var tw := Kit.width(flash_msg)
		Kit.plate(self, Rect2(320 - tw / 2 - 9, 322, tw + 18, 17), a * 1.25, ACC)
		Kit.text(self, Vector2(320, 333.8), flash_msg, Color(ACC, a), Kit.M, 0.5)


func _draw_hints() -> void:
	if compact:
		return
	var l: Array = [["左键", "拖动"], ["R", "旋转"], ["Ctrl+左键", "快速转移"], ["右键", "使用 / 装备"]]
	if raid and not raid.is_hub():
		l.append(["拖到外面", "丢弃"])
	Kit.keys(self, Vector2(10, 338), l)
	var more := [["F", "改装武器"], ["Tab", "关闭"]]
	if other_box:
		more.push_front(["C", "蓝框补弹和药品"])
		more.push_front(["X", "收取绿框缺料" if other_box.searched else "搜完可收取绿框缺料"])
	Kit.keys(self, Vector2(10, 352), more)


## The figure and how he is doing.
func _draw_body(w: float, lim: float) -> void:
	Kit.grad(self, DOLL_R, Color(0.16, 0.18, 0.17, 0.75), Color(0.05, 0.056, 0.056, 0.75))
	if doll:
		draw_texture_rect(doll.get_texture(), DOLL_R, false)
	Kit.frame(self, DOLL_R)
	var x := 124.0
	var y := 245.0
	var hp: float = raid.player.hp if raid else Game.hp
	for q: Array in [["生命", hp, Skills.max_hp(), RED], ["饱食", Game.food, 100.0, Color8(214, 168, 84)], ["水分", Game.water, 100.0, Kit.BLUE], ["辐射", Game.rad, 100.0, Color8(176, 184, 70)]]:
		Kit.text(self, Vector2(x, y), q[0], DIM, Kit.S)
		Kit.text(self, Vector2(x + 58, y), str(int(ceilf(q[1]))), TXT, Kit.S, 1.0)
		Kit.bar(self, Rect2(x, y + 2.6, 58, 2.2), float(q[1]) / float(q[2]), q[3])
		y += 13.6
	Kit.text(self, Vector2(14, 307.5), "负重", DIM, Kit.S)
	Kit.text(self, Vector2(182, 307.5), "%.1f / %d kg" % [w, int(lim)], TXT if w <= lim else ACC, Kit.S, 1.0)
	Kit.bar(self, Rect2(14, 311, 168, 3), w / lim, Color8(168, 164, 140) if w <= lim else ACC)


func _draw_grid(inv: Inventory, pos: Vector2) -> void:
	var needs := needed_items() if inv == other and other_box else {}
	var supplies := supply_needs() if inv == other and (other_box or _camp_stock()) else {}
	var area := Rect2(pos, Vector2(inv.w, inv.h) * CELL)
	Kit.grad(self, area, Color(0.018, 0.02, 0.021, 0.8), Color(0.04, 0.043, 0.044, 0.8))
	var h := Kit.hair()
	var lc := Color(0.8, 0.82, 0.74, 0.1)
	for x in range(1, inv.w):
		draw_rect(Rect2(pos.x + x * CELL, pos.y, h, area.size.y), lc)
	for y in range(1, inv.h):
		draw_rect(Rect2(pos.x, pos.y + y * CELL, area.size.x, h), lc)
	Kit.frame(self, area, Color(0.8, 0.82, 0.74, 0.26))
	for i in inv.items.size():
		var it: Dictionary = inv.items[i]
		var r := Rect2(pos + Vector2(it.x, it.y) * CELL, Vector2(Inventory.size_of(it)) * CELL)
		if inv == other and other_box and other_box.unseen.has(it):
			Kit.grad(self, r.grow(-0.7), Color(0.16, 0.17, 0.165), Color(0.1, 0.107, 0.105))
			if it == other_box.unseen.front():
				draw_arc(r.get_center(), 4.0, other_box.search_elapsed * 14.0, other_box.search_elapsed * 14.0 + 4.2, 14, DIM, 0.9, true)
			else:
				Kit.text(self, r.get_center() + Vector2(0, 3.4), "?", Kit.OFF, Kit.M, 0.5)
			continue
		_draw_item(it, r)
		if needs.has(it.id):
			Kit.frame(self, r.grow(-0.9), Color(GREEN, 0.95), 1.5)
		elif supplies.has(it.id):
			Kit.frame(self, r.grow(-0.9), Kit.BLUE, 1.5)
	# drop preview
	if not held.is_empty() and area.has_point(mouse):
		var tl := Vector2i(((mouse - grab - pos) / CELL + Vector2(0.5, 0.5)).floor())
		var sz := Inventory.size_of(held)
		var ok := inv.fits(tl.x, tl.y, sz)
		var r := Rect2(pos + Vector2(tl) * CELL, Vector2(sz) * CELL)
		draw_rect(r, Color(GREEN, 0.2) if ok else Color(RED, 0.22))
		Kit.frame(self, r, Color(GREEN if ok else RED, 0.7))


func _draw_item(it: Dictionary, r: Rect2, alpha := 1.0) -> void:
	var d := Items.get_def(it.id)
	var bg: Color = TYPE_COL.get(d.get("type", "misc"), TYPE_COL.misc)
	var q := r.grow(-0.7)
	var hov := held.is_empty() and alpha == 1.0 and r.has_point(mouse)
	Kit.grad(self, q, Color(bg.lightened(0.16 if hov else 0.06), alpha), Color(bg.darkened(0.34), alpha))
	Kit.frame(self, q, Color(1, 1, 1, (0.42 if hov else 0.12) * alpha))
	Icons.draw(self, Icons.of(it), r.grow(-1.4), it.get("rot", false), Color(1, 1, 1, alpha))
	var label := ""
	if it.n > 1:
		label = str(it.n)
	elif it.data.has("uses"):
		label = "%d/%d" % [it.data.uses, d.get("uses", 1)]
	elif d.get("type", "") == "weapon":
		label = "%d%%" % int(Items.cond_of(it)) if d.get("melee", false) else str(it.data.get("ammo", 0))
		for i in Gunsmith.mods_of(it).size():
			if not d.get("melee", false):
				draw_rect(Rect2(r.position + Vector2(2.4 + i * 3.0, 2.4), Vector2(2, 2)), Color(ACC, alpha))
	elif d.get("type", "") == "armor":
		label = str(int(it.data.get("durability", 0)))
	if Items.is_rare(it.id):
		# gold corner; a fresh find also gets a pulsing gold border
		var tr := Vector2(q.end.x, q.position.y)
		draw_colored_polygon(PackedVector2Array([tr, tr + Vector2(-5, 0), tr + Vector2(0, 5)]), Color(0.95, 0.78, 0.3, 0.95 * alpha))
		var rf: float = rare_flash.get(it.get("uid", -1), 0.0)
		if rf > 0.0:
			var pa := clampf(rf / 0.4, 0.0, 1.0) * (0.6 + 0.4 * sin(Game.ms() * 0.02))
			Kit.frame(self, q, Color(1.0, 0.82, 0.32, pa), 4.0)
	if label != "":
		Kit.rim(self, r.end - Vector2(1.8, 2.4), label, Color(0.97, 0.95, 0.88, alpha), Kit.S, 1.0)


func _draw_slot(k: String) -> void:
	var r: Rect2 = slot_rects[k]
	var it: Dictionary = Game.gear[k]
	var active: bool = raid and (k == "w0" or k == "w1") and raid.player.slot_i == int(k[1])
	Kit.well(self, r)
	if r.has_point(mouse) and held.is_empty() and not it.is_empty():
		draw_rect(r, Color(1, 1, 1, 0.05))
	if it.is_empty():
		Kit.text(self, r.get_center() + Vector2(0, 3), SLOT_NAMES[k], Kit.OFF, Kit.S, 0.5)
	else:
		var d := Items.get_def(it.id)
		Icons.draw(self, Icons.of(it), r.grow(-3))
		if d.type == "weapon":
			if d.get("melee", false):
				var c := Items.cond_of(it)
				var melee_text := "近战 · 破损" if c <= 0.0 else ("近战 · %d%%" % int(c))
				Kit.rim(self, r.position + Vector2(4, r.size.y - 4), melee_text, RED if c <= 0.0 else ACC, Kit.M)
			else:
				var reserve := 0
				for inv in Game.carried_invs():
					reserve += inv.count("a_" + str(d.caliber))
				var loaded := int(it.data.get("ammo", 0))
				var ammo_text := "%d + %d" % [loaded, reserve] if compact else "%d · 备弹 %d" % [loaded, reserve]
				Kit.rim(self, r.position + Vector2(4, r.size.y - 4), ammo_text, RED if loaded + reserve == 0 else (ACC if reserve == 0 else Color8(244, 224, 170)), Kit.M)
			var c := Items.cond_of(it)
			Kit.rim(self, r.end - Vector2(4, 4), "%d%%" % int(c), _cond_col(c), Kit.S, 1.0)
			if not compact:
				Kit.rim(self, r.position + Vector2(4, 9.6), d.name, DIM, Kit.S)
		elif d.type == "armor":
			Kit.rim(self, r.end - Vector2(3, 3), str(int(it.data.get("durability", 0))), TXT, Kit.S, 1.0)
	if active:
		draw_rect(Rect2(r.position + Vector2(0, 0), Vector2(1.6, r.size.y)), ACC)
		Kit.frame(self, r, Color(ACC, 0.75))
	if not held.is_empty() and _slot_ok(k, held):
		Kit.frame(self, r.grow(1), Color(GREEN, 0.6 + 0.3 * sin(Game.ms() * 0.01)), 2.0)


static func _cond_col(c: float) -> Color:
	return GREEN if c >= 75.0 else (Color8(226, 186, 84) if c >= 40.0 else RED)


func _draw_held() -> void:
	var sz := Vector2(Inventory.size_of(held)) * CELL
	_draw_item(held, Rect2(mouse - grab, sz), 0.9)


static func task_notes(id: String) -> Array:
	var notes := []
	var mat := Base.material_note(id)
	if mat != "":
		notes.append("备料 · " + mat)
	for q in Game.quests:
		var d := Quests.get_def(q.id)
		if d.get("item", "") == id or d.get("use", []).any(func(pair): return pair[0] == id):
			notes.append("留用 · " + d.name)
	return notes


func _trade_note(it: Dictionary, _shelf: bool) -> String:
	var price := TraderUI.sell_price(it)
	if price <= 0:
		return "无回收价值"
	var sz := Inventory.size_of(it)
	return "回收 %d · 每格约 %d" % [price, roundi(float(price) / (sz.x * sz.y))]


func _tooltip(it: Dictionary, shelf := false) -> void:
	var d := Items.get_def(it.id)
	var info := "%.2f kg · 价值 %d" % [d.get("weight", 0) * it.n + Gunsmith.mods_weight(it),
		int((d.get("price", 0) * it.n + Gunsmith.mods_value(it)) * _price_mul(it))]
	var lines: Array = []
	var note := _trade_note(it, shelf)
	if not note.is_empty():
		lines.append([note, GREEN])
	for task in task_notes(it.id):
		lines.append([task, ACC])
	match d.get("type", ""):
		"weapon":
			var cnd := Items.cond_of(it)
			if d.get("melee", false):
				lines.append(["伤害 %d · 攻速 %.2f 秒 · 距离 %d" % [int(d.get("melee_damage", d.get("damage", 0))), float(d.get("melee_cd", d.get("interval", 1.0))), int(d.get("melee_reach", 0))], TXT])
				lines.append(["体力 %d · 噪声 %d · 破甲 %d" % [int(d.get("melee_stamina", 0)), int(d.get("melee_noise", 0)), int(d.get("melee_pen", 0))], TXT])
				lines.append(["击退 %d · 耐久 %d%%" % [int(d.get("melee_knock", 0)), int(cnd)], _cond_col(cnd)])
				lines.append(["左键或 V 挥动 · 弹尽后切换到此槽位", GREEN])
			else:
				var wd := Gunsmith.build_def(it.id, Gunsmith.mods_of(it), true)
				lines.append(["伤害 %d%s · 射速 %d/分" % [int(round(wd.damage)), ("×%d" % wd.pellets) if wd.pellets > 1 else "", int(60.0 / wd.interval)], TXT])
				lines.append(["弹匣 %d · 口径 %s" % [wd.mag, _cal_name(wd.caliber)], TXT])
				lines.append(["状态 %d%%%s" % [int(cnd), " · 可能卡壳" if cnd < 75.0 else ""], _cond_col(cnd)])
				var ms := Gunsmith.mods_of(it)
				if not ms.is_empty():
					var names := []
					for s in Gunsmith.SLOTS:
						if ms.has(s):
							names.append(Items.name_of(ms[s]))
					lines.append(["配件：" + "、".join(names), Color8(230, 170, 110)])
				if not Gunsmith.slots_of(it.id).is_empty():
					lines.append(["F 改装 · 可把配件拖到武器上安装", DIM])
		"mod":
			var fit_names := []
			for f in d.fits:
				fit_names.append(Items.name_of(f).split(" ")[0])
			lines.append(["%s配件 · 适用 %s" % [Gunsmith.SLOT_NAMES[d.slot], "、".join(fit_names)], TXT])
			for l in Gunsmith.fx_text(it.id):
				lines.append([l[0], GREEN if l[1] else RED])
		"med", "food", "drink":
			var fx := []
			if d.get("heal", 0) > 0: fx.append("生命+%d" % d.heal)
			if d.get("food", 0) != 0: fx.append("饱食%+d" % d.food)
			if d.get("water", 0) != 0: fx.append("水分%+d" % d.water)
			if d.get("rad", 0) != 0: fx.append("辐射%+d" % d.rad)
			for c in d.get("cures", []):
				fx.append({"bleed": "止血", "fracture": "治疗骨折"}.get(c, c))
			lines.append(["  ".join(fx), GREEN])
			lines.append(["右键使用（%.1f 秒）" % d.get("use_time", 1.0), DIM])
		"throwable":
			lines.append(["G 键朝准星投掷 · 约 2.6 秒后爆炸 · 杀伤半径约 5 米", GREEN])
		"flare":
			lines.append(["右键点燃 · 每局一次 · 约 50 秒后卡车到达", GREEN])
		"armor":
			var durability := float(it.data.get("durability", 0))
			if durability <= 0:
				lines.append(["护甲破损 · 已无减伤，穿上后到工作台修补", RED])
			else:
				lines.append(["防护等级 %d · 减伤 %d%% · 耐久 %d/%d" % [d.armor, int(d.reduce * 100), ceili(durability), d.durability], TXT])
			if it.data.get("relief", false):
				lines.append(["救济护甲 · 可修补，不可出售", ACC])
			elif it.data.has("appraisal"):
				lines.append(["经过修补 · 回收按修补前或当前较低耐久估价", DIM])
		"backpack":
			lines.append(["容量 %d×%d" % [d.grid[0], d.grid[1]], TXT])
	if it.data.get("relief", false) and it.id == "medkit":
		lines.append(["救济急救包 · 仅剩 1 次，不可出售", ACC])
	elif d.get("desc", "") != "":
		for l in Kit.wrap(d.desc, 190.0):
			lines.append([l, DIM])
	var nm: String = d.get("name", it.id)
	var w := maxf(Kit.width(nm, Kit.L, true), Kit.width(info, Kit.S))
	for l in lines:
		w = maxf(w, Kit.width(l[0]))
	var h := lines.size() * 12.0 + (34.0 if not lines.is_empty() else 29.0)
	var p := mouse + Vector2(10, 9)
	if p.x + w + 18 > Game.VIEW.x:
		p.x = mouse.x - w - 24
	if p.y + h > Game.VIEW.y - 2:
		p.y = Game.VIEW.y - h - 2
	var r := Rect2(p, Vector2(w + 16, h))
	Kit.panel(self, r, 0.985)
	Kit.text(self, p + Vector2(8, 13.5), nm, Kit.GOLD if Items.is_rare(it.id) else TXT, Kit.L, 0.0, true)
	Kit.text(self, p + Vector2(8, 24), info, DIM, Kit.S)
	if not lines.is_empty():
		Kit.hline(self, p.x + 8, r.end.x - 8, p.y + 28)
	for i in lines.size():
		Kit.text(self, p + Vector2(8, 38.5 + i * 12.0), lines[i][0], lines[i][1])


func _price_mul(_it: Dictionary) -> float:
	return 1.0


func _cal_name(c: String) -> String:
	return {"9x18": "9×18", "9x19": "9×19", "762x39": "7.62×39", "12ga": "12号", "762x54": "7.62×54R"}.get(c, c)
