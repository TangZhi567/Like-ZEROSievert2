extends Node
## Headless: lists what stands where on a map (--region=forest|town --seed=N), and checks on --n=N maps of both regions that the
## lamps LampPlan puts up shut nobody in: every cell that could be reached before can be reached after, apart from their own.


func run() -> void:
	var region := ""
	var seed_ := 1037
	var n := 24
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--region="):
			region = a.get_slice("=", 1)
		elif a.begins_with("--seed="):
			seed_ = int(a.get_slice("=", 1))
		elif a.begins_with("--n="):
			n = int(a.get_slice("=", 1))
	if region != "":
		_list(region, seed_)
		AutoTest.finish(0)
		return
	var bad := 0
	for rg in ["forest", "town", "institute"]:
		var most := 0
		var least := 9999
		for i in n:
			var sd := 1000 + i * 37
			var m := _make(rg, sd)
			var was := _reach(m)
			var solid := m.solid.duplicate()
			LampPlan.plan(m, sd, false)
			var now := _reach(m)
			var lost := 0
			for k in was.size():
				if was[k] and not now[k] and solid[k] == m.solid[k]:
					lost += 1
			most = maxi(most, m.lamps.size())
			least = mini(least, m.lamps.size())
			if lost > 0 or m.lamps.size() < 8:
				bad += 1
				AutoTest.log_msg("%s seed %d: %d cells cut off, %d lamps" % [rg, sd, lost, m.lamps.size()])
		AutoTest.log_msg("%s: %d to %d lamps on a map" % [rg, least, most])
	AutoTest.log_msg("%s (%d maps of each region, %d problems)" % ["PASS" if bad == 0 else "FAIL", n, bad])
	AutoTest.finish(0 if bad == 0 else 1)


func _make(region: String, sd: int) -> MapData:
	ModelLib.off = true
	return Regions.generate(region, sd)


func _reach(m: MapData) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(m.cw * m.ch)
	var todo: Array[Vector2i] = [m.cell_of(m.player_spawn)]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if c.x < 0 or c.y < 0 or c.x >= m.cw or c.y >= m.ch or out[c.y * m.cw + c.x] or m.is_solid(c):
			continue
		out[c.y * m.cw + c.x] = 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			todo.append(c + d)
	return out


func _list(region: String, sd: int) -> void:
	var m := _make(region, sd)
	LampPlan.plan(m, sd, false)
	AutoTest.log_msg("%s seed %d: %d x %d cells, spawn %s" % [region, sd, m.cw, m.ch, str(m.cell_of(m.player_spawn))])
	for i in m.pois.size():
		AutoTest.log_msg("poi%d %s %s" % [i, m.pois[i].name, str(m.pois[i].rect)])
	for s in m.signs:
		AutoTest.log_msg("sign %s at %s rot %s" % [s.text, str(m.cell_of(s.pos)), str(s.get("rot", 0))])
