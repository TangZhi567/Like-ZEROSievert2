extends RefCounted
## Runtime overlay for the authored Fourth Logging Camp valley. All coordinates are metres.
const ISLAND := Vector2i(35, 146)
const PIER := Vector2i(52, 53)
const AREA := Rect2i(3, 49, 64, 136)


static func flooded(c: Vector2i) -> bool:
	if not AREA.has_point(c) or c.distance_to(Vector2i(57, 160)) < 8.5:
		return false
	var x := float(c.x)
	var y := float(c.y)
	var edge := 0.032 * sin(0.5 * x + y * 0.21) + 0.036 * sin(0.34 * y - x * 0.15)
	var lake := Vector2((x - 35) / 28.5, (y - 146) / 32.0).length() < 1.0 + edge
	var channel := Vector2((x - 52 - 1.35 * sin(y * 0.13)) / 9.8, (y - 98) / 46.0).length() < 1.0 + edge
	return (lake or channel) and c.distance_to(ISLAND) > 5.4 + 0.5 * sin(x)


static func prepare(m: MapData) -> void:
	if m.region != "forest" or not m.level or m.cw != 270 or m.ch != 190:
		return
	for poi in m.pois:
		for y in range(poi.rect.position.y, poi.rect.end.y):
			for x in range(poi.rect.position.x, poi.rect.end.x):
				if flooded(Vector2i(x, y)):
					return
	var pier := PIER
	while not flooded(pier):
		pier.y += 1
	while flooded(pier + Vector2i.UP):
		pier.y -= 1
	m.places["boathouse"] = m.cell_center(pier)
	m.places["island"] = m.cell_center(ISLAND)
	var clear_bank := Rect2i(pier - Vector2i(3, 4), Vector2i(7, 6))
	for y in range(AREA.position.y, AREA.end.y):
		for x in range(AREA.position.x, AREA.end.x):
			var c := Vector2i(x, y)
			if flooded(c):
				m.paint_rect_cells(Rect2i(c, Vector2i.ONE), MapData.T.WATER)
				m.set_solid(c)
			elif clear_bank.has_point(c) or c.distance_to(ISLAND) < 7:
				m.paint_rect_cells(Rect2i(c, Vector2i.ONE), MapData.T.DIRT if clear_bank.has_point(c) else MapData.T.GRASS)
				m.set_solid(c, false)
	m.props = m.props.filter(func(pr):
		var c := m.cell_of(pr.pos)
		return not flooded(c) and not clear_bank.has_point(c) and c.distance_to(ISLAND) > 7)
	m.lamps = m.lamps.filter(func(l): return not flooded(m.cell_of(l.pos)))
	m.lights = m.lights.filter(func(l): return not flooded(m.cell_of(l.pos)))
	for e in m.enemies:
		var c := m.cell_of(e.pos)
		if flooded(c) or c.distance_to(ISLAND) < 7:
			for d in range(1, 65):
				var target := c + Vector2i.RIGHT * d
				if not m.is_solid(target) and target.distance_to(ISLAND) > 8:
					e.pos = m.cell_center(target)
					break
	m.containers.append({"kind": "tech", "sprite": "ammo_box", "pos": m.cell_center(ISLAND),
		"loot": [{"id": "radio_parts", "n": 1}, {"id": "scrap", "n": 2}, {"id": "medkit", "n": 1}]})
	m.set_solid(ISLAND)


# Old ground cover is stored in shared MultiMeshes. Never modify the source resource.
static func trim_cover(n: MultiMeshInstance3D) -> void:
	var mm := n.multimesh
	var keep: Array[Transform3D] = []
	for i in mm.instance_count:
		var xf := mm.get_instance_transform(i)
		var o := n.transform * xf.origin
		if not flooded(Vector2i(floori(o.x), floori(o.z))):
			keep.append(xf)
	if keep.size() == mm.instance_count:
		return
	var copy := MultiMesh.new()
	copy.transform_format = MultiMesh.TRANSFORM_3D
	copy.mesh = mm.mesh
	copy.instance_count = keep.size()
	for i in keep.size():
		copy.set_instance_transform(i, keep[i])
	n.multimesh = copy
