extends Node
## Headless check of the snow maps: rolls raids in the level scenes and makes new maps of town and institute, walks each to see
## whether all containers, devices, extractions and enemies can be reached.

const COL := {0: Color(0.28, 0.36, 0.24), 1: Color(0.42, 0.35, 0.26), 2: Color(0.5, 0.5, 0.49), 3: Color(0.3, 0.31, 0.33),
	4: Color(0.3, 0.45, 0.6), 5: Color(0.45, 0.33, 0.22), 6: Color(0.8, 0.83, 0.87), 7: Color(0.58, 0.66, 0.66)}
const WALL := {0: Color(0.2, 0.2, 0.2), 1: Color(0.5, 0.25, 0.2), 2: Color(0.4, 0.28, 0.14), 3: Color(0.3, 0.34, 0.4),
	4: Color(0.62, 0.52, 0.3), 5: Color(0.4, 0.4, 0.44), 6: Color(0.1, 0.35, 0.4), 7: Color(0.2, 0.4, 0.26)}


func run() -> void:
	var n := 40
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
	var bad := 0
	var stat := {"box": [], "mob": [], "guard": [], "ms": []}
	for i in n * 2:
		var t0 := Time.get_ticks_msec()
		var rg: String = ["town", "institute"][i % 2]
		ModelLib.off = i % 4 > 1               # the generator, not the level scene
		var m := Regions.generate(rg, 1000 + i * 37)
		stat.ms.append(Time.get_ticks_msec() - t0)
		stat.box.append(m.containers.size())
		var mob := 0
		var gd := 0
		for e in m.enemies:
			if str(e.kind).begins_with("tower"):
				gd += 1
			else:
				mob += 1
		stat.mob.append(mob)
		stat.guard.append(gd)
		if i < 4:
			_draw_map(m, AutoTest.shot_dir + "/town_%d.png" % i)
		bad += _check(m, 1000 + i * 37)
		ModelLib.off = false
	for k in stat:
		var a: Array = stat[k]
		a.sort()
		AutoTest.log_msg("%s: min %s median %s max %s" % [k, a[0], a[a.size() / 2], a[-1]])
	AutoTest.log_msg("%s (%d maps, %d problems)" % ["PASS" if bad == 0 else "FAIL", n, bad])
	AutoTest.finish(0 if bad == 0 else 1)


func _draw_map(m: MapData, path: String) -> void:
	var s := 6
	var img := Image.create(m.cw * s, m.ch * s, false, Image.FORMAT_RGB8)
	for y in m.ch * 2:
		for x in m.cw * 2:
			img.fill_rect(Rect2i(x * s / 2, y * s / 2, s / 2, s / 2), COL[m.get_t(x, y)])
	for mk in m.marks:
		var r: Rect2 = mk[0]
		img.fill_rect(Rect2i(r.position * s / 16.0, (r.size * s / 16.0).max(Vector2.ONE)), mk[1])
	for pr in m.props:
		var c := m.cell_of(pr.pos)
		match pr.kind:
			"model":
				var sz: Vector2i = pr.size
				var o := Vector2i(((pr.pos as Vector2) / 16.0 - Vector2(sz) * 0.5).round())
				var cov: int = Models3D.INFO[pr.m][2]
				img.fill_rect(Rect2i(o * s + Vector2i.ONE, sz * s - Vector2i(2, 2)), [Color(0.75, 0.6, 0.5), Color(0.75, 0.55, 0.25), Color(0.6, 0.35, 0.2), Color(0.35, 0.2, 0.3), Color(0.7, 0.7, 0.4)][cov])
			"tree", "baretree":
				img.fill_rect(Rect2i(c * s + Vector2i(1, 1), Vector2i(4, 4)), Color(0.15, 0.35, 0.2))
			"campfire":
				img.fill_rect(Rect2i(c * s, Vector2i(6, 6)), Color(1.0, 0.5, 0.1))
	for y in m.ch:
		for x in m.cw:
			var w := m.wall_at(Vector2i(x, y))
			if w >= 0:
				img.fill_rect(Rect2i(x * s, y * s, s, s), WALL[w] if not m.windows.has(Vector2i(x, y)) else Color(0.4, 0.7, 0.9))
	for f in m.fences:
		for c in f.cells:
			img.fill_rect(Rect2i(c * s + Vector2i(2, 2), Vector2i(2, 2)), Color(0.1, 0.1, 0.1))
	for d in m.doors:
		for c in d.cells:
			img.fill_rect(Rect2i(c * s, Vector2i(s, s)), Color(1.0, 0.2, 0.9))
	for b in m.containers:
		img.fill_rect(Rect2i(Vector2i((b.pos * s / 16.0)) - Vector2i(1, 1), Vector2i(3, 3)), Color(1, 1, 0))
	for e in m.enemies:
		var col := Color(1, 0, 0)
		if str(e.kind).begins_with("tower"):
			col = Color(0.1, 0.2, 1.0)
		elif str(e.kind).begins_with("raider"):
			col = Color(1.0, 0.5, 0.0)
		img.fill_rect(Rect2i(Vector2i((e.pos * s / 16.0)) - Vector2i(1, 1), Vector2i(3, 3)), col)
	for e in m.extracts:
		img.fill_rect(Rect2i(Vector2i((e.pos * s / 16.0)) - Vector2i(6, 6), Vector2i(12, 12)), Color(0, 1, 0.3))
	img.fill_rect(Rect2i(Vector2i((m.player_spawn * s / 16.0)) - Vector2i(6, 6), Vector2i(12, 12)), Color(0, 0.6, 1))
	for it in m.interacts:
		img.fill_rect(Rect2i(Vector2i((it.pos * s / 16.0)) - Vector2i(2, 2), Vector2i(4, 4)), Color(1, 0, 1))
	img.save_png(path)


func _flood(m: MapData, open: bool) -> Dictionary:
	var doors := {}
	if open:
		for d in m.doors:
			for c in d.cells:
				doors[c] = true
	var seen := {}
	var q: Array = [m.cell_of(m.player_spawn)]
	seen[q[0]] = true
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var k: Vector2i = c + d
			if seen.has(k) or not m.in_bounds(k) or (m.is_solid(k) and not doors.has(k)):
				continue
			seen[k] = true
			q.append(k)
	return seen


func _near(seen: Dictionary, p: Vector2, size := Vector2i.ONE) -> bool:
	var o := Vector2i((p / 16.0 - Vector2(size) * 0.5).round())
	for y in range(-1, size.y + 1):
		for x in range(-1, size.x + 1):
			if seen.has(o + Vector2i(x, y)):
				return true
	return false


func _check(m: MapData, seed_: int) -> int:
	var bad := 0
	var seen := _flood(m, true)
	var shut := _flood(m, false)
	for b in m.containers:
		var sz := Vector2i.ONE
		for pr in m.props:
			if pr.kind == "model" and pr.pos == b.pos:
				sz = pr.size
		if not _near(seen, b.pos, sz):
			bad += 1
			AutoTest.log_msg("seed %d: box %s at %s cannot be reached" % [seed_, b.kind, b.pos / 16.0])
	for e in m.extracts:
		if not shut.has(m.cell_of(e.pos)):
			bad += 1
			AutoTest.log_msg("seed %d: extraction %s cannot be reached" % [seed_, e.name])
	for it in m.interacts:
		if not _near(seen, it.pos):
			bad += 1
			AutoTest.log_msg("seed %d: device %s cannot be reached" % [seed_, it.id])
	var lost := 0
	for e in m.enemies:
		if not seen.has(m.cell_of(e.pos)):
			lost += 1
	if lost > 0:
		bad += 1
		AutoTest.log_msg("seed %d: %d enemies in closed spots" % [seed_, lost])
	var ids := []
	for it in m.interacts:
		ids.append(it.id)
	var town := m.region == "town"
	for need in ["breaker_0", "breaker_1", "breaker_2"] if town else ["server", "transmitter", "gate", "server_door", "vault_door"]:
		if not need in ids:
			bad += 1
			AutoTest.log_msg("seed %d: %s missing" % [seed_, need])
	if m.extracts.size() != (4 if m.level else m.extracts.size()) or m.extracts.any(func(e): return e.pos.distance_to(m.player_spawn) < 35.0 * 16.0):
		bad += 1
		AutoTest.log_msg("seed %d: ways out %s" % [seed_, m.extracts.map(func(e): return [e.name, int(e.pos.distance_to(m.player_spawn) / 16.0)])])
	if town:
		var rec := 0
		for b in m.containers:
			for l in b.loot:
				if l.id == "med_records":
					rec += 1
		if rec < 3:
			bad += 1
			AutoTest.log_msg("seed %d: only %d patient files" % [seed_, rec])
		return bad
	# without the pass card: the lab yard through the breach, the locked rooms stay shut
	if not shut.has(m.cell_of(m.places.breach)) or not _near(shut, m.places.transmitter):
		bad += 1
		AutoTest.log_msg("seed %d: no way in through the breach" % seed_)
	for p in ["server", "vault"]:
		if _near(shut, m.places[p]):
			bad += 1
			AutoTest.log_msg("seed %d: %s open without a key" % [seed_, p])
	return bad
