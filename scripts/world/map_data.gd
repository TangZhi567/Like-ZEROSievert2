@tool
class_name MapData
extends RefCounted
## Raw raid map description produced by MapGen and consumed by Raid.

const CELL := 16
const TCELL := 8  # terrain resolution
enum T { GRASS, DIRT, CONCRETE, ASPHALT, WATER, WOOD, SNOW, TILE }

var cw := 0
var ch := 0
var terrain := PackedByteArray()  # (cw*2) x (ch*2)
var walls := PackedInt32Array()   # cw x ch, -1 = none, else material
var solid := PackedByteArray()    # pathing blockers (walls, water, props)
var props: Array = []             # {kind, pos:Vector2, ...}
var enemies: Array = []           # {kind, pos, group, weapon}
var containers: Array = []        # {kind, pos, sprite, loot:Array}
var extracts: Array = []          # {pos, name}
var lights: Array = []            # {pos, color, energy, radius}
var lamps: Array = []             # see LampPlan: more light, only for the picture
var pois: Array = []              # {name, rect:Rect2i}
var interacts: Array = []         # {kind, pos, label}  (hub)
var npcs: Array = []              # {kind, pos, face, name} (hub)
var rad_zones: Array = []         # {pos, r, power (rad/s at the centre), seen}
var roads: Array = []             # polylines (Array of Vector2 px) - patrol routes follow them
var supply_entry := false
var player_spawn := Vector2.ZERO
# Baked name also seeds scenery and enemy rolls. Keep existing seeds stable.
var zone_name := "灰松林"
var display_name: String:
	get:
		return Regions.LIST.forest.name if region == "forest" and zone_name == "灰松林" else zone_name
var region := "forest"            # see Regions
# --- town (TownGen) ---
var inside := PackedByteArray()   # cw x ch: 1 = under a roof, 2 = in the institute's laboratory
var windows := {}                 # wall cells with a window: sight and bullets pass, people do not
var doors: Array = []             # locked doors {id, cells, pos, rot, label, key, power}
var fences: Array = []            # {kind, cells}: people are stopped, sight and bullets are not
var marks: Array = []             # paint on the ground [Rect2 px, Color]
var signs: Array = []             # {text, pos, rot, col}: boards over doors and gates
var palisade := {}                # wall cells that are a row of pointed trunks
var rooms: Array = []             # Rect2i: floors with walls around them, in maps without `inside` (the view lowers the front walls)
var places := {}                  # name -> Vector2: spots the story needs (gate, tower, server ...)
# --- maps that come from a level scene (LevelLoad)
var level: Level = null           # what is baked for the 3D view; whoever needs a part of it takes it out
var starts: Array = []            # Vector2: where a raid can begin
var exits: Array = []             # like extracts: all ways out there are, the raid opens some of them


## North of the tunnel: the town and the institute above it.
func snowy() -> bool:
	return region in ["town", "institute"]


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(level):
		level.free()


func setup(w: int, h: int) -> void:
	cw = w
	ch = h
	terrain.resize(w * 2 * h * 2)
	terrain.fill(T.GRASS)
	walls.resize(w * h)
	walls.fill(-1)
	solid.resize(w * h)
	solid.fill(0)
	inside.resize(w * h)
	inside.fill(0)


func px_size() -> Vector2:
	return Vector2(cw * CELL, ch * CELL)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cw and c.y < ch


func wall_at(c: Vector2i) -> int:
	if not in_bounds(c):
		return -1
	return walls[c.y * cw + c.x]


func set_wall(c: Vector2i, m: int) -> void:
	if in_bounds(c):
		walls[c.y * cw + c.x] = m
		solid[c.y * cw + c.x] = 1 if m >= 0 else 0


func is_solid(c: Vector2i) -> bool:
	if not in_bounds(c):
		return true
	return solid[c.y * cw + c.x] != 0


func set_solid(c: Vector2i, v := true) -> void:
	if in_bounds(c):
		solid[c.y * cw + c.x] = 1 if v else 0


func set_t(tx: int, ty: int, t: int) -> void:
	if tx >= 0 and ty >= 0 and tx < cw * 2 and ty < ch * 2:
		terrain[ty * cw * 2 + tx] = t


func get_t(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= cw * 2 or ty >= ch * 2:
		return T.GRASS
	return terrain[ty * cw * 2 + tx]


## For the ground shaders: what lies where (id * 32, + 8 under a roof), two by two per cell. walls: what lies beside a
## wall reaches under it.
func ground_ids(walls_too := false) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(terrain.size())
	for i in terrain.size():
		b[i] = terrain[i] * 32
	if snowy():        # + 8: under a roof (no snow there, painted walls)
		var w := cw * 2
		for cy in ch:
			for cx in cw:
				if inside[cy * cw + cx] > 0:
					for k in 4:
						b[(cy * 2 + k / 2) * w + cx * 2 + k % 2] += 8
	return _under_walls(b) if walls_too else b


func _under_walls(b: PackedByteArray) -> PackedByteArray:
	var w := cw * 2
	for rm: Rect2i in rooms:
		for y in range(maxi(rm.position.y, 0), mini(rm.end.y, ch)):
			for x in range(maxi(rm.position.x, 0), mini(rm.end.x, cw)):
				for k in 4:
					var i := (y * 2 + k / 2) * w + x * 2 + k % 2
					if b[i] % 32 < 8:
						b[i] += 8
	var src := b.duplicate()
	for cy in ch:
		for cx in cw:
			if walls[cy * cw + cx] < 0 or palisade.has(Vector2i(cx, cy)):
				continue
			for k in 4:
				var s := Vector2i(k % 2 * 2 - 1, k / 2 * 2 - 1)
				var best := -1
				for d: Vector2i in [Vector2i(s.x, 0), Vector2i(0, s.y), s]:
					var c := Vector2i(cx, cy) + d
					if best >= 0 and d == s:
						break
					if not in_bounds(c) or wall_at(c) >= 0:
						continue
					var q := src[(c.y * 2 + (k / 2 if d.y == 0 else 1 - k / 2)) * w + c.x * 2 + (k % 2 if d.x == 0 else 1 - k % 2)]
					if best < 0 or q % 32 >= 8:          # beside a doorway: its step
						best = q
				if best >= 0:
					b[(cy * 2 + k / 2) * w + cx * 2 + k % 2] = best
	return b


func t_at_px(p: Vector2) -> int:
	return get_t(int(p.x / TCELL), int(p.y / TCELL))


## fill terrain disc (px coords)
func paint_disc(center: Vector2, r: float, t: int) -> void:
	var r2 := r * r
	for ty in range(int((center.y - r) / TCELL), int((center.y + r) / TCELL) + 1):
		for tx in range(int((center.x - r) / TCELL), int((center.x + r) / TCELL) + 1):
			var p := Vector2(tx * TCELL + 4, ty * TCELL + 4)
			if p.distance_squared_to(center) <= r2:
				set_t(tx, ty, t)


func paint_rect_cells(r: Rect2i, t: int) -> void:
	for cy in range(r.position.y, r.end.y):
		for cx in range(r.position.x, r.end.x):
			for k in 4:
				set_t(cx * 2 + (k % 2), cy * 2 + (k / 2), t)


func inside_at(c: Vector2i) -> int:
	return inside[c.y * cw + c.x] if in_bounds(c) else 0


func in_room(c: Vector2i) -> bool:
	if inside_at(c) > 0:
		return true
	for r: Rect2i in rooms:
		if r.has_point(c):
			return true
	return false


func paint_inside(r: Rect2i, v := 1) -> void:
	for cy in range(r.position.y, r.end.y):
		for cx in range(r.position.x, r.end.x):
			if in_bounds(Vector2i(cx, cy)):
				inside[cy * cw + cx] = v


func poi_at(p: Vector2, margin := 0) -> Dictionary:
	var c := cell_of(p)
	for poi in pois:
		if (poi.rect as Rect2i).grow(margin).has_point(c):
			return poi
	return {}


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


func cell_center(c: Vector2i) -> Vector2:
	return Vector2(c.x * CELL + CELL * 0.5, c.y * CELL + CELL * 0.5)
