class_name Inventory
extends RefCounted
## Grid inventory. Items occupy w x h cells (swapped when rotated).
## item: {uid, id, n, x, y, rot(bool), data:{}}

signal changed

var w := 6
var h := 4
var items: Array = []
var title := ""
static var _uid := 1


func _init(w_ := 6, h_ := 4, title_ := "") -> void:
	w = w_
	h = h_
	title = title_


## Grow the grid (items keep their places).
func resize(nw: int, nh: int) -> void:
	w = max(w, nw)
	h = max(h, nh)
	changed.emit()


static func new_item(id: String, n := 1, data := {}) -> Dictionary:
	_uid += 1
	var d := Items.get_def(id)
	var dd := data.duplicate()
	if d.get("type", "") == "med" and d.has("uses") and not dd.has("uses"):
		dd["uses"] = d["uses"]
	if d.get("type", "") == "weapon" and not dd.has("ammo"):
		dd["ammo"] = 0
	if d.get("type", "") == "armor" and not dd.has("durability"):
		dd["durability"] = d.get("durability", 50)
	return {"uid": _uid, "id": id, "n": n, "x": 0, "y": 0, "rot": false, "data": dd}


static func size_of(it: Dictionary) -> Vector2i:
	var d := Items.get_def(it.id)
	var s := Vector2i(d.get("w", 1), d.get("h", 1))
	if it.get("rot", false):
		s = Vector2i(s.y, s.x)
	return s


func fits(x: int, y: int, sz: Vector2i, ignore_uid := -1) -> bool:
	if x < 0 or y < 0 or x + sz.x > w or y + sz.y > h:
		return false
	var r := Rect2i(x, y, sz.x, sz.y)
	for it in items:
		if it.uid == ignore_uid:
			continue
		if Rect2i(it.x, it.y, size_of(it).x, size_of(it).y).intersects(r):
			return false
	return true


func item_at(cx: int, cy: int) -> Dictionary:
	for it in items:
		var s := size_of(it)
		if Rect2i(it.x, it.y, s.x, s.y).has_point(Vector2i(cx, cy)):
			return it
	return {}


func place(it: Dictionary, x: int, y: int) -> bool:
	if not fits(x, y, size_of(it), it.uid):
		return false
	it.x = x
	it.y = y
	if not items.has(it):
		items.append(it)
	changed.emit()
	return true


## Find a free spot (tries rotation). Returns true on success.
func auto_place(it: Dictionary) -> bool:
	for pass_ in 2:
		var sz := size_of(it)
		for y in h:
			for x in w:
				if fits(x, y, sz, it.uid):
					return place(it, x, y)
		var d := Items.get_def(it.id)
		if d.get("w", 1) == d.get("h", 1):
			break
		it.rot = not it.rot
	it.rot = false
	return false


## Adds by id; merges into stacks first. Returns leftover count.
func add(id: String, n := 1, data := {}) -> int:
	var d := Items.get_def(id)
	var stack: int = d.get("stack", 1)
	if stack > 1:
		for it in items:
			if it.id == id and it.n < stack:
				var take: int = min(n, stack - it.n)
				it.n += take
				n -= take
				if n <= 0:
					changed.emit()
					return 0
	while n > 0:
		var cnt: int = min(n, stack)
		var it := new_item(id, cnt, data)
		if not auto_place(it):
			changed.emit()
			return n
		n -= cnt
	changed.emit()
	return 0


func add_item(it: Dictionary) -> bool:
	# merge stacks
	var d := Items.get_def(it.id)
	var stack: int = d.get("stack", 1)
	if stack > 1:
		for o in items:
			if o.id == it.id and o.n < stack and o.uid != it.uid:
				var take: int = min(it.n, stack - o.n)
				o.n += take
				it.n -= take
				if it.n <= 0:
					changed.emit()
					return true
	return auto_place(it)


func remove(it: Dictionary) -> void:
	items.erase(it)
	changed.emit()


func count(id: String) -> int:
	var c := 0
	for it in items:
		if it.id == id:
			c += it.n
	return c


func take(id: String, n: int) -> int:
	var got := 0
	for it in items.duplicate():
		if it.id != id:
			continue
		var t: int = min(n - got, it.n)
		it.n -= t
		got += t
		if it.n <= 0:
			items.erase(it)
		if got >= n:
			break
	changed.emit()
	return got


func weight() -> float:
	var wsum := 0.0
	for it in items:
		wsum += Items.get_def(it.id).get("weight", 0.1) * it.n + Gunsmith.mods_weight(it)
	return wsum


func value() -> int:
	var v := 0
	for it in items:
		v += int(Items.get_def(it.id).get("price", 0) * it.n) + Gunsmith.mods_value(it)
	return v


func to_dict() -> Dictionary:
	return {"w": w, "h": h, "items": items.duplicate(true), "title": title}


static func from_dict(d: Dictionary) -> Inventory:
	var inv := Inventory.new(int(d.get("w", 6)), int(d.get("h", 4)), d.get("title", ""))
	for it in d.get("items", []):
		var x: Dictionary = it.duplicate(true)
		x.x = int(x.x)
		x.y = int(x.y)
		x.n = int(x.n)
		x.uid = int(x.uid)
		_uid = max(_uid, x.uid + 1)
		inv.items.append(x)
	return inv
