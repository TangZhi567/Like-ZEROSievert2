@tool
class_name LevelHouse
extends Node3D
## A whole house of a level: walls, front, roof, floor, doors, windows and everything that stands in it (the children).
## In the editor it can be moved (it snaps to whole metres), copied and deleted. It cannot be turned: the fronts are built
## for the two sides the camera sees. LevelBake fills it, LevelLoad stamps it onto the ground of the level.

signal moved

@export var 说明 := "整栋房子：可以移动（按 1 米对齐）、复制、删除；不能旋转。屋里的东西跟着走。"
## rect (cells, where it stood when it was baked), origin (the node's place then), and cell by cell: mask, terrain, walls,
## inside, solid; windows, doors, signs, rooms, marks; cover (roof on posts), lamps
@export var 数据 := {}


func _ready() -> void:
	if Engine.is_editor_hint():
		set_notify_transform(true)


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSFORM_CHANGED or 数据.is_empty():
		return
	var s := shift()
	var t := Transform3D(Basis.IDENTITY, (数据.origin as Vector3) + Vector3(s.x, 0, s.y))
	if transform.is_equal_approx(t):
		moved.emit()
	else:
		transform = t


## How far it has been moved since it was baked (cells).
func shift() -> Vector2i:
	var d: Vector3 = position - 数据.origin
	return Vector2i(roundi(d.x), roundi(d.z))


func rect() -> Rect2i:
	return Rect2i(数据.rect.position + shift(), 数据.rect.size)


func cover() -> Rect2:
	var c: Rect2 = 数据.cover
	return Rect2(c.position + Vector2(shift()), c.size) if c.size != Vector2.ZERO else c


## [place, colour, range, energy, kind, phase] (Houses3D.lamps)
func lamps() -> Array:
	var s := shift()
	return 数据.lamps.map(func(l): return [l[0] + Vector3(s.x, 0, s.y)] + l.slice(1))


## Puts it on the map.
func stamp(m: MapData) -> void:
	var s := shift()
	var r := rect()
	for y in r.size.y:
		for x in r.size.x:
			var i := y * r.size.x + x
			var c := r.position + Vector2i(x, y)
			if 数据.mask[i] == 0 or not m.in_bounds(c):
				continue
			var k := c.y * m.cw + c.x
			m.walls[k] = 数据.walls[i]
			m.inside[k] = 数据.inside[i]
			m.solid[k] = 数据.solid[i]
			for q in 4:
				m.terrain[(c.y * 2 + q / 2) * m.cw * 2 + c.x * 2 + q % 2] = 数据.terrain[i * 4 + q]
	for c: Vector2i in 数据.windows:
		m.windows[c + s] = 数据.windows[c]
	for q: Rect2i in 数据.rooms:
		m.rooms.append(Rect2i(q.position + s, q.size))
	for q: Array in 数据.marks:
		m.marks.append([Rect2(q[0].position + Vector2(s) * 16.0, q[0].size)] + q.slice(1))
	for d: Dictionary in 数据.doors:
		var n := d.duplicate(true)
		n.pos += Vector2(s) * 16.0
		n.cells = d.cells.map(func(c): return c + s)
		m.doors.append(n)
	for d: Dictionary in 数据.signs:
		var n := d.duplicate(true)
		n.pos += Vector2(s) * 16.0
		m.signs.append(n)
