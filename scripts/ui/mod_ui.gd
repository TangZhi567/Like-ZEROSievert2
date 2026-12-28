class_name ModUI
extends Control
## Weapon customisation screen. Opened from the inventory (F on a weapon). Edits it.data.mods in place.
## Attachments come from carried inventories (and the stash in camp); removed ones go back there.

signal closed

const TXT := Kit.TXT
const DIM := Kit.DIM
const ACC := Kit.ACC
const GREEN := Kit.GREEN
const RED := Kit.RED
const ROW := 18

var weapon_it: Dictionary
var raid: Node = null
var sel_slot := ""
var mouse := Vector2.ZERO
var hover_mod := ""          # id under mouse in the list ("-" = remove row)
var msg := ""
var msg_t := 0.0
var gun_rect := Rect2(16, 32, 396, 118)
var list_rect := Rect2(420, 32, 204, 172)


func _ready() -> void:
	size = Game.VIEW
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	theme = Game.theme
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var sl := slots()
	sel_slot = sl[0] if not sl.is_empty() else ""
	Sfx.ui("ui_open")


func close() -> void:
	closed.emit()
	queue_free()


func slots() -> Array:
	return Gunsmith.slots_of(weapon_it.id)


func mods() -> Dictionary:
	if not weapon_it.data.has("mods"):
		weapon_it.data["mods"] = {}
	return weapon_it.data.mods


func sources() -> Array:
	var out: Array = Game.carried_invs()
	if raid == null or raid.is_hub():
		out.append(Game.stash)
	return out


## [[mod_id, count, inventory]] available for the selected slot
func available() -> Array:
	var seen := {}
	var out: Array = []
	for inv in sources():
		for it in inv.items:
			if seen.has(it.id):
				continue
			var d := Items.get_def(it.id)
			if d.get("type", "") == "mod" and d.slot == sel_slot and Gunsmith.fits(weapon_it.id, it.id):
				seen[it.id] = true
				var n := 0
				for inv2 in sources():
					n += inv2.count(it.id)
				out.append([it.id, n, inv])
	return out


func toast(s: String) -> void:
	msg = s
	msg_t = 2.0


# ================================================================== actions
func install(mod_id: String) -> bool:
	if not Gunsmith.fits(weapon_it.id, mod_id):
		return false
	var slot: String = Items.get_def(mod_id).slot
	var got := 0
	for inv in sources():
		if got == 0:
			got = inv.take(mod_id, 1)
	if got == 0:
		return false
	var m := mods()
	var old: String = m.get(slot, "")
	m[slot] = mod_id
	if old != "":
		_give(old, 1)
	_clamp_ammo()
	Sfx.ui("ui_drop")
	return true


## Install a mod item that is currently held (dragged) in the inventory. Returns the replaced mod id.
static func install_item(w_it: Dictionary, mod_id: String) -> String:
	if not w_it.data.has("mods"):
		w_it.data["mods"] = {}
	var slot: String = Items.get_def(mod_id).slot
	var old: String = w_it.data.mods.get(slot, "")
	w_it.data.mods[slot] = mod_id
	return old


func uninstall(slot: String) -> bool:
	var m := mods()
	if not m.has(slot):
		return false
	var old: String = m[slot]
	if not _give(old, 1, true):
		toast("没有空间放下配件")
		Sfx.ui("ui_error")
		return false
	m.erase(slot)
	_clamp_ammo()
	Sfx.ui("ui_pick")
	return true


func _give(id: String, n: int, strict := false) -> bool:
	var left := n
	for inv in sources():
		if left > 0:
			left = inv.add(id, left)
	if left > 0:
		if strict and (raid == null or raid.is_hub()):
			return false
		if raid and not raid.is_hub():
			raid.drop_to_ground(Inventory.new_item(id, left))
			toast("背包满了，%s 掉在了地上" % Items.name_of(id))
		else:
			Game.stash.add(id, left)
	return true


func _clamp_ammo() -> void:
	var r := clamp_ammo(weapon_it)
	if r[1] > 0:
		_give(r[0], r[1])


## Unload rounds that no longer fit the (smaller) magazine. Returns [ammo_id, count].
static func clamp_ammo(w_it: Dictionary) -> Array:
	var d := Gunsmith.build_def(w_it.id, Gunsmith.mods_of(w_it))
	var am: int = int(w_it.data.get("ammo", 0))
	if am <= int(d.mag):
		return ["", 0]
	w_it.data.ammo = int(d.mag)
	for id in Items.db:
		var ad: Dictionary = Items.db[id]
		if ad.type == "ammo" and ad.caliber == d.caliber:
			return [id, am - int(d.mag)]
	return ["", 0]


# ================================================================== input
func _slot_rect(i: int) -> Rect2:
	return Rect2(16 + i * 80, 156, 76, 48)


func _row_rect(i: int) -> Rect2:
	return Rect2(list_rect.position.x + 4, list_rect.position.y + 20 + i * ROW, list_rect.size.x - 8, ROW)


func _rows() -> Array:
	var rows: Array = []
	if mods().has(sel_slot):
		rows.append(["-", 0])
	for a in available():
		rows.append([a[0], a[1]])
	return rows


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = event.position
	elif event is InputEventMouseButton and event.pressed:
		mouse = event.position
		if event.button_index == MOUSE_BUTTON_LEFT:
			var sl := slots()
			for i in sl.size():
				if _slot_rect(i).has_point(mouse):
					sel_slot = sl[i]
					Sfx.ui("ui_pick", -6.0)
			var rows := _rows()
			for i in rows.size():
				if _row_rect(i).has_point(mouse):
					if rows[i][0] == "-":
						uninstall(sel_slot)
					else:
						install(rows[i][0])
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var sl := slots()
			for i in sl.size():
				if _slot_rect(i).has_point(mouse):
					uninstall(sl[i])
	if not (event is InputEventKey):
		accept_event()   # keys stay free for _input and global keys (F11)


## Keys are read in _input, before the GUI: this screen holds focus, and a focused control's _gui_input
## (plus Godot's own Tab = "focus next") used to eat Tab / Esc / I / E before _unhandled_key_input saw them.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if event.is_pressed() and not event.is_echo():
		if event.is_action("pause") or event.is_action("inventory") or (event is InputEventKey and event.physical_keycode == KEY_F):
			close()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	msg_t -= delta
	hover_mod = ""
	var rows := _rows()
	for i in rows.size():
		if _row_rect(i).has_point(mouse):
			hover_mod = rows[i][0]
	queue_redraw()


# ================================================================== draw
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.01, 0.012, 0.014, 0.92))
	var win := Rect2(8, 8, 624, 344)
	Kit.panel(self, win, 0.97)
	var wd := Items.get_def(weapon_it.id)
	Kit.head(self, win, "改装  " + str(wd.name), "状态 %d%%" % int(Items.cond_of(weapon_it)))
	var m := mods()
	# --- gun
	Kit.grad(self, gun_rect, Color(0.18, 0.2, 0.19, 0.8), Color(0.065, 0.072, 0.072, 0.8))
	Kit.frame(self, gun_rect)
	Icons.draw(self, Icons.gun(weapon_it.id, m, Vector2i(gun_rect.size) * 4), gun_rect.grow(-4))
	# --- slots
	var sl := slots()
	for i in sl.size():
		var s: String = sl[i]
		var r := _slot_rect(i)
		var on := s == sel_slot
		Kit.well(self, r, ACC if on else Kit.EDGE)
		if on:
			draw_rect(r, Color(ACC, 0.1))
		elif r.has_point(mouse):
			draw_rect(r, Color(1, 1, 1, 0.05))
		if m.has(s):
			Icons.draw(self, Icons.tex(m[s]), Rect2(r.position + Vector2(5, 13), r.size - Vector2(10, 17)))
		else:
			Kit.text(self, Vector2(r.get_center().x, r.position.y + 31), "空", Kit.OFF, Kit.S, 0.5)
		Kit.text(self, r.position + Vector2(5, 10.6), Gunsmith.SLOT_NAMES[s], ACC if on else DIM, Kit.S)
	if sl.is_empty():
		Kit.text(self, Vector2(20, 176), "这把武器没有可改装的部位。", DIM)
	# --- attachments at hand
	Kit.well(self, list_rect)
	Kit.text(self, list_rect.position + Vector2(8, 13), "可用配件 · %s" % Gunsmith.SLOT_NAMES.get(sel_slot, ""), TXT, Kit.M, 0.0, true)
	var rows := _rows()
	for i in rows.size():
		var r := _row_rect(i)
		if r.end.y > list_rect.end.y - 2:
			break
		var y := r.position.y + 12.2
		Kit.row(self, r, false, r.has_point(mouse))
		if rows[i][0] == "-":
			Kit.text(self, Vector2(r.position.x + 5, y), "卸下 " + Items.name_of(m[sel_slot]), Color8(226, 150, 118))
		else:
			Icons.draw(self, Icons.tex(rows[i][0]), Rect2(r.position + Vector2(4, 1.5), Vector2(32, ROW - 3)))
			Kit.text(self, Vector2(r.position.x + 41, y), Items.name_of(rows[i][0]), TXT)
			Kit.text(self, Vector2(r.end.x - 5, y), "×%d" % rows[i][1], DIM, Kit.S, 1.0)
	if rows.is_empty():
		Kit.text(self, list_rect.position + Vector2(8, 32), "没有可用的配件。", DIM)
		Kit.text(self, list_rect.position + Vector2(8, 45), "商人那里有卖，箱子里也能找到。", Kit.OFF, Kit.S)
	# --- the one under the mouse, or the one that is on
	var info_id: String = hover_mod if hover_mod != "" and hover_mod != "-" else str(m.get(sel_slot, ""))
	var ir := Rect2(420, 210, 204, 124)
	Kit.well(self, ir)
	if info_id != "":
		var md := Items.get_def(info_id)
		Kit.text(self, ir.position + Vector2(8, 14), md.name, ACC, Kit.M, 0.0, true)
		var y := ir.position.y + 28.0
		for l in Gunsmith.fx_text(info_id):
			Kit.text(self, Vector2(ir.position.x + 8, y), l[0], GREEN if l[1] else RED)
			y += 12.5
		for l in Kit.wrap(str(md.get("desc", "")), ir.size.x - 16):
			Kit.text(self, Vector2(ir.position.x + 8, y), l, DIM, Kit.S)
			y += 11.5
	# --- numbers, now and with the change
	var cur_d := Gunsmith.build_def(weapon_it.id, m, true)
	var prev_d := {}
	if hover_mod == "-":
		var pm := m.duplicate()
		pm.erase(sel_slot)
		prev_d = Gunsmith.build_def(weapon_it.id, pm, true)
	elif hover_mod != "":
		var pm2 := m.duplicate()
		pm2[sel_slot] = hover_mod
		prev_d = Gunsmith.build_def(weapon_it.id, pm2, true)
	var sr := Rect2(16, 210, 396, 124)
	Kit.well(self, sr)
	Kit.text(self, sr.position + Vector2(8, 14), "属性", TXT, Kit.M, 0.0, true)
	var a := Gunsmith.stat_rows(cur_d)
	var b: Array = Gunsmith.stat_rows(prev_d) if not prev_d.is_empty() else []
	for i in a.size():
		var p := sr.position + Vector2(8 + (i % 2) * 196, 32 + (i / 2) * 19)
		if i % 2 == 0:
			Kit.hline(self, sr.position.x + 8, sr.end.x - 8, p.y - 12.5, Color(1, 1, 1, 0.05))
		Kit.text(self, p, a[i][0], DIM)
		Kit.text(self, p + Vector2(60, 0), a[i][2], TXT)
		if not b.is_empty() and absf(b[i][1] - a[i][1]) > 0.0001:
			var better: bool = (b[i][1] > a[i][1]) == bool(a[i][3])
			Kit.text(self, p + Vector2(108, 0), "→ " + b[i][2], GREEN if better else RED)
	Kit.keys(self, Vector2(18, 346), [["左键", "选择部位 / 安装"], ["右键", "卸下"], ["F", "返回"]])
	if msg_t > 0.0:
		var tw := Kit.width(msg)
		Kit.plate(self, Rect2(214 - tw * 0.5 - 8, 130, tw + 16, 16), 1.3, ACC)
		Kit.text(self, Vector2(214, 141.5), msg, ACC, Kit.M, 0.5)
