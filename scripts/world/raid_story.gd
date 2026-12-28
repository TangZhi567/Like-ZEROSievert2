class_name RaidStory
extends Node
## The story inside a raid: what the running step (Story.active) needs on this map - things to find, captains, devices and
## their markers -, the places where one has to hold out while a device works (tap, copy, broadcast) with the waves that
## come for it, and the end of the main line.

const GOLD := Color8(240, 200, 96)
const SIDE := Color8(140, 196, 226)      # side work on the map
const R_VISIT := 130.0

var raid: Raid
var map: MapData
var step := {}
var task := {}          # running hold: {kind, label, t, need, pos, r, near}
var waves: Array = []   # [[seconds into the hold, {kind: n}], ...] still to come
var runs: Array = []       # parts of quests that can be worked on here: {id, p: the part, main, spots: [{name, pos, it | men}]}
var visited := {}       # places seen in this raid (counts once the player is out)
var fetch_before := {}
var copied := false
var falling: Array = []   # [seconds left, beast]: the end spreads out from the tower
var escort: Array = []    # wardens who come in for the player at the end
var escort_t := 0.0
var met := false
var crow_deployed := false
var tick := 0.0
var call_t := 0.0
var glint_t := 0.0
var rng := RandomNumberGenerator.new()


## Before the map is built: things that have to lie somewhere, people who have to be out of the way.
static func prepare(m: MapData, r: RandomNumberGenerator) -> void:
	var s := Story.active()
	if s.is_empty() or s.region != m.region or Game.quest_ready(s.id):
		return
	if s.id == "m_listen":
		_relay_watch(m)
	Game.reconcile_story_item()
	if s.id == "m_route":
		_rail_watch(m)
	if s.id == "m_card" and Game.quest_part(s.id) > 0:
		# On the next visit, use the roster to arrive during the shift change.
		_limit_gate_detail(m, 1 if Game.quest_part(s.id) >= Quests.core(s) else 2)
	if m.region == "institute" and "m_card" in Game.quests_done:
		# The patrol roster identifies the change of shift. A false order later
		# pulls the remaining escort north, but the officer keeps his post.
		_limit_gate_detail(m, 0 if Game.flags.get("false_order",false) else 1)
		_shift_watch(m, s.id)
	if Game.quest_part(s.id) > Quests.core(s):
		return
	match str(s.id):
		"m_route":
			var c := _pick_box(m, "货运站", ["cabinet"], r)
			if not c.is_empty():
				c.loot.push_front({"id": "route_map", "n": 1})
				m.places["route_map"] = c.pos
		"m_badger":
			if Game.quest_part(s.id) == 0:
				for post in _badger_posts(m, s.pre.front()):
					var zone: Rect2i = post.rect.grow(3)
					m.enemies = m.enemies.filter(func(e):
						return e.get("roams", false) or not str(e.kind).begins_with("raider_") or not zone.has_point(m.cell_of(e.pos)))
			var rc := _poi(m, "检查站")
			if rc.size.x > 0:      # his men hold the place now, the raiders have gone
				m.enemies = m.enemies.filter(func(e): return not rc.grow(3).has_point(m.cell_of(e.pos)))
				m.places["badger"] = m.cell_center(rc.get_center())
		"m_records":
			var n := 0
			var rr := _poi(m, "诊所")
			for c in m.containers:
				if rr.has_point(m.cell_of(c.pos)) and c.get("key", "") == "":
					# Pack records before optional loot so a full grid cannot discard the objective.
					var records: Array = c.loot.filter(func(l): return l.id == "med_records")
					for l in records:
						n += int(l.n)
					if not records.is_empty():
						c.loot = records + c.loot.filter(func(l): return l.id != "med_records")
			while n < 4:
				var c := _pick_box(m, "诊所", ["clinic", "office"], r)
				if c.is_empty():
					break
				c.loot.push_front({"id": "med_records", "n": 1})
				n += 1


## Do not stack full room garrisons on top of the scripted defence and boss squads.
static func _shift_watch(m: MapData, id: String) -> void:
	if id not in ["m_server", "m_crow", "m_final"]:
		return
	var watch := {}
	var barracks := _poi(m, "营房")
	for e in m.enemies.duplicate():
		if e.get("card",false) or e.kind not in ["tower_guard","tower_officer","tower_sniper"]:
			continue
		var near_tower: bool = m.places.has("tower") and e.pos.distance_to(m.places.tower) < 320
		var near_lab: bool = m.places.has("lab") and e.pos.distance_to(m.places.lab) < 350
		if Game.flags.get("false_order", false) and barracks.has_point(m.cell_of(e.pos)) and e.kind == "tower_guard":
			m.enemies.erase(e)
			continue
		if near_tower and id in ["m_crow","m_final"]:
			m.enemies.erase(e)
			continue
		if not near_tower and not near_lab:
			continue
		var post := "tower" if near_tower else "lab"
		var limit := 2 if id == "m_server" and post == "lab" else 1
		if int(watch.get(post,0)) >= limit or (e.kind == "tower_sniper" and (id == "m_server" or Game.flags.get("false_order",false))):
			m.enemies.erase(e)
		else:
			watch[post] = int(watch.get(post,0)) + 1


# The radio already draws two waves. Keep one local sentry until the first recording is complete.
static func _relay_watch(m: MapData) -> void:
	var yard := _poi(m, "中继站")
	if not yard.has_area():
		return
	var patrol := m.enemies.filter(func(e): return str(e.kind).begins_with("raider_") and yard.grow(5).has_point(m.cell_of(e.pos)))
	if patrol.is_empty():
		return
	var guard: Dictionary = patrol.front()
	for e in patrol:
		if e.kind in ["raider_a","raider_b","raider_c"]:
			guard = e
			break
	m.enemies = m.enemies.filter(func(e): return e not in patrol)
	m.enemies.append({"kind": "raider_a", "group": guard.group, "pos": guard.pos, "weapon": "pm9", "sentry": true})


# During the key-and-map job the station is on a skeleton shift. Leave two
# existing sentry positions, and keep the original roster for subsequent raids.
static func _rail_watch(m: MapData) -> void:
	var yard := _poi(m, "货运站")
	if not yard.has_area():
		return
	var guards := m.enemies.filter(func(e): return str(e.kind).begins_with("raider_") and yard.grow(3).has_point(m.cell_of(e.pos)) and not e.get("roams", false))
	var center := m.cell_center(yard.get_center())
	guards.sort_custom(func(a, b): return a.pos.distance_squared_to(center) < b.pos.distance_squared_to(center))
	m.enemies = m.enemies.filter(func(e): return e not in guards)
	for i in mini(2, guards.size()):
		var guard: Dictionary = guards[i]
		m.enemies.append({"kind": ["raider_a", "raider_b"][i], "group": guard.group, "pos": guard.pos, "weapon": ["pm9", "toz12"][i], "sentry": true})
	for ex in m.extracts:
		if ex.name != "铁路隧道":
			continue
		for z in m.rad_zones:
			var near := Geometry2D.get_closest_point_to_segment(z.pos, center, ex.pos)
			if near.distance_to(z.pos) < z.r + 6 * MapData.CELL:
				z["rail_hazard"] = true
				z.seen = true


static func _poi(m: MapData, name_: String) -> Rect2i:
	for p in m.pois:
		if p.name == name_:
			return p.rect
	return Rect2i()


## A container of one of these kinds inside a place (any container there if there is none).
static func _pick_box(m: MapData, poi: String, kinds: Array, r: RandomNumberGenerator) -> Dictionary:
	var rc := _poi(m, poi)
	var good: Array = []
	var any: Array = []
	for c in m.containers:
		if rc.has_point(m.cell_of(c.pos)) and c.get("key", "") == "":
			any.append(c)
			if c.kind in kinds:
				good.append(c)
	if good.is_empty():
		good = any
	return {} if good.is_empty() else good[r.randi() % good.size()]


static func _limit_gate_detail(m: MapData, keep: int) -> void:
	for officer in m.enemies.filter(func(e): return e.get("card",false)):
		var guards := m.enemies.filter(func(e): return e.group == officer.group and e.kind == "tower_guard" and not e.get("card",false))
		for guard in guards.slice(keep):
			m.enemies.erase(guard)


func setup(r: Raid) -> void:
	raid = r
	map = r.map
	rng.seed = hash(Game.raid_seed) + 99
	for q in Game.quests:
		var d := Quests.get_def(q.id)
		if d.get("type") == "fetch" and not Game.quest_ready(q.id):
			fetch_before[q.id] = Game.count_owned(d.item)


## After everything else stands: captains, devices, markers.
func start() -> void:
	_side_spots()
	step = Story.active()
	if step.is_empty() or step.region != map.region or Game.quest_ready(step.id):
		step = {}
	elif Game.quest_part(step.id) <= Quests.core(step):
		match str(step.id):
			"m_badger":
				if map.places.has("badger"):
					var guards := [["deserter", "toz12"], ["deserter", "kr7"], ["deserter", "vsk"]]
					if at_core():
						guards.resize(1)
					_captain("boss_badger", map.places["badger"], "rl75", guards)
			"m_crow":
				map.places["crow"] = raid.free_pos_near(map.places["transmitter"] + Vector2(0, 46))
	for q in Game.quests.duplicate():
		_open(str(q.id))


## The story step's own goal is what has to be done now.
func at_core() -> bool:
	return not step.is_empty() and Game.quest_part(step.id) == Quests.core(step)


func _open_core() -> void:
	# The tower loudspeaker challenges the player only after the yard is clear.
	# Don't let gate gunfire pull the commander into the approach to the radio.
	if step.id == "m_crow" and not crow_deployed:
		crow_deployed = true
		var detail := [["tower_officer", "vk9"], ["tower_guard", "kr5"]]
		if Game.flags.get("false_order",false):
			detail.clear()
		_captain("boss_crow", map.places["crow"], "vk9", detail)
	if step.id == "m_listen" and map.places.has("relay_tap"):
		raid.interacts.append({"kind": "device", "id": "relay_tap", "pos": map.places["relay_tap"] + Vector2(0, 12), "label": "接上监听器"})
	if step.place == "breaker":
		for i in 3:
			if map.places.has("breaker_%d" % i):
				_mark(map.places["breaker_%d" % i])
	elif map.places.has(step.place):
		_mark(map.places[step.place])


# ------------------------------------------------------------------ work in parts (Quests: pre, post)
## Put the running part of a quest on the map: what can be worked, who holds the place, the marks.
func _open(id: String) -> void:
	var d := Quests.get_def(id)
	var reg := Quests.region_of(d) if not d.is_empty() else "-"
	if d.is_empty() or (reg != "" and reg != map.region):
		return
	var main := Quests.is_main(id)
	if main and step.get("id", "") != id:
		return
	var i := Game.quest_part(id)
	if main and i == Quests.core(d):
		_open_core()
		return
	var p := Quests.part(d, i)
	if p.is_empty():
		return
	var run := {"id": id, "p": p, "main": main, "spots": []}
	runs.append(run)
	var q := Game.quest_entry(id)
	for c in _choose(p, int(p.get("n", 1)) - int(q.get("n", 0)), q.get("seen", [])):
		var at: Vector2 = c.pos
		match str(p["do"]):
			"use":
				c["it"] = {"kind": "device", "id": "part", "run": run, "spot": c, "pos": at, "label": p.label}
				raid.interacts.append(c.it)
			"clear":
				c["men"] = _squad(at, p.squad, 980 + runs.size())
				if id == "m_badger" and Raid.Fieldwork.points("forest") >= 5:
					_post_radio(c)
		run.spots.append(c)
		raid.add_marker(at, str(p.mark), GOLD if main else SIDE, "story" if main else "spot")


# Scouts can cut a post's radio link in place of killing the entire squad.
# Keep the fighting position and the cable box distinct on the map.
func _post_radio(post: Dictionary) -> void:
	var origin: Vector2 = post.pos
	var approach := origin.direction_to(map.player_spawn)
	var best := INF
	var chosen := Vector2.INF
	for angle in [0.0, 0.55, -0.55, 1.1, -1.1, 1.7, -1.7, PI]:
		var at := raid.free_pos_near(origin + approach.rotated(angle) * 220)
		var cell := map.cell_of(at)
		if not map.in_bounds(cell) or map.inside_at(cell) > 0 or map.t_at_px(at) == MapData.T.WATER:
			continue
		if at.distance_to(origin) < 165 or at.distance_to(origin) > 280 or raid.interacts.any(func(it): return it.pos.distance_to(at) < 45):
			continue
		var path := raid.find_path(map.player_spawn, at)
		if path.is_empty() or path[-1].distance_to(at) > 16:
			continue
		# Prefer the sheltered side of a building. Use the terrain alone, so
		# patrolling guards can still catch the player during the twelve seconds.
		var cover := 0
		for j in range(2, 12):
			var tile := map.cell_of(at.lerp(origin, j / 14.0))
			if map.wall_at(tile) >= 0 or map.is_solid(tile):
				cover += 1
		var score := absf(angle) * 65.0 + path.size() * 2.0 - mini(cover, 3) * 55.0
		if score < best:
			best = score
			chosen = at
	if not chosen.is_finite():
		return
	var it := {"kind":"device", "id":"post_radio", "name":post.name, "label":"切断%s电台线路（12 秒）" % post.name, "pos":chosen}
	post["radio"] = it
	raid.interacts.append(it)
	raid.add_marker(chosen, "断线 · " + post.name, GOLD, "story")


# Use the same posts before spawning the garrison and when placing mission markers.
static func _badger_posts(m: MapData, p: Dictionary) -> Array:
	var q := Game.quest_entry("m_badger")
	var posts := []
	for poi in m.pois:
		if poi.name in q.get("seen", []) or poi.name in ["检查站", "白塔研究所", "发射塔"]:
			continue
		var center := m.cell_center((poi.rect as Rect2i).get_center())
		posts.append({"name": poi.name, "rect": poi.rect, "dist": center.distance_squared_to(m.player_spawn)})
	posts.sort_custom(func(a, b):
		if (a.name in p.at) != (b.name in p.at):
			return a.name in p.at
		return a.dist < b.dist if a.dist != b.dist else a.name < b.name)
	var chosen := []
	for post in posts:
		if chosen.size() >= int(p.n) - int(q.get("n", 0)):
			break
		if not chosen.any(func(c): return c.name == post.name):
			chosen.append(post)
	return chosen


## n of the places where a part can be done: {name, pos}. Far from the player if there is a choice.
func _choose(p: Dictionary, n: int, seen: Array) -> Array:
	if step.get("id") == "m_badger" and p == step.pre.front():
		var posts := _badger_posts(map, p)
		for post in posts:
			post["pos"] = raid.free_pos_near(map.cell_center((post.rect as Rect2i).get_center()))
		return posts
	var list: Array = []
	for a: String in p.at:
		if a.begins_with("#"):
			if map.places.has(a.substr(1)):
				list.append({"name": a, "pos": raid.free_pos_near(map.places[a.substr(1)] + Vector2(0, 12))})
		elif a.begins_with("@"):
			var ex: Array = raid.extracts.filter(func(e): return e.name == a.substr(1))
			if ex.is_empty():       # no such exit here: the farthest of the others
				ex = raid.extracts.duplicate()
				ex.sort_custom(func(x, y): return x.pos.distance_to(map.player_spawn) > y.pos.distance_to(map.player_spawn))
			var edge: Vector2 = ex[0].pos
			var inward := edge.direction_to(Vector2(map.px_size()) * 0.5)
			list.append({"name": a, "pos": raid.free_pos_near(edge + inward * 68), "exit": ex[0]})
		else:
			for q in map.pois:
				if q.name == a and not q.name in seen:
					list.append({"name": a, "rect": q.rect})
	if list.size() < n:
		for q in map.pois:
			if not q.name in seen and not q.name in p.at and not q.name in ["白塔研究所", "发射塔"]:
				list.append({"name": q.name, "rect": q.rect})
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp: Dictionary = list[i]
		list[i] = list[j]
		list[j] = tmp
	var from: Vector2 = raid.player.global_position if raid.player else map.player_spawn
	var mid := func(c: Dictionary) -> Vector2: return c.pos if c.has("pos") else map.cell_center((c.rect as Rect2i).get_center())
	var rank := func(c: Dictionary) -> int: return (0 if c.name in p.at else 2) + (0 if mid.call(c).distance_to(from) > 800.0 else 1)
	var far: Array = []
	for r in 4:
		far.append_array(list.filter(func(c): return rank.call(c) == r))
	if (step.get("id") == "m_listen" and p.get("mark") == "值班簿"):
		# The entry is chosen for the current objective. Keep the nearest matching
		# location in the selected set instead of sending the player across the map.
		far.sort_custom(func(a, b):
			if (a.name in p.at) != (b.name in p.at):
				return a.name in p.at
			return mid.call(a).distance_to(from) < mid.call(b).distance_to(from))
	var out: Array = []
	for c: Dictionary in far:
		if out.size() >= n:
			break
		if out.any(func(o): return o.name == c.name):
			continue
		if not c.has("pos"):
			var at := _spot_in(c.rect, p.get("inside", false)) if p["do"] != "clear" else raid.free_pos_near(mid.call(c))
			if at == Vector2.INF and p.get("inside", false):
				at = _spot_in(c.rect, false)
			if at == Vector2.INF:
				continue
			c["pos"] = at
		out.append(c)
	return out


## People who hold a place. They are there when the raid begins, or come up where the player does not see it.
func _squad(at: Vector2, men: Array, group: int) -> Array:
	var out: Array = []
	var near: bool = raid.player != null and raid.player.global_position.distance_to(at) < 620.0
	for i in men.size():
		var p := raid.free_pos_near(at + Vector2.from_angle(i * TAU / men.size() + 0.6) * 46.0)
		if near:
			p = raid.ops.hidden_spot(at, 20.0, 170.0)
		var guard := raid.spawn_ai(men[i][0], p, group, men[i][1])
		# A hired raider serving in a deserter unit must not shoot his own squad.
		guard.team = int(Foes.of(men[0][0]).team)
		out.append(guard)
	return out


## One place of a part is done; if it was the last one, the next part begins at once.
func _part_done(run: Dictionary, c: Dictionary) -> void:
	var p: Dictionary = run.p
	if c not in run.spots:
		return
	if c.has("radio"):
		raid.interacts.erase(c.radio)
		raid.markers = raid.markers.filter(func(m): return m.kind != "story" or m.pos != c.radio.pos or m.label != "断线 · " + c.name)
		if task.get("kind") == "post_radio" and task.it == c.radio:
			task = {}
			waves.clear()
	run.spots.erase(c)
	var kind := "story" if run.main else "spot"
	raid.markers = raid.markers.filter(func(m): return m.pos != c.pos or m.kind != kind or m.label != p.mark)
	if c.has("it"):
		raid.interacts.erase(c.it)
	var say: Variant = "电台已断线，守卫仍在附近。可以撤离整备。" if c.get("cut", false) else p.get("say", "")
	if say is Array:
		say = say[mini(int(Game.quest_entry(run.id).get("n", 0)), say.size() - 1)]
	if str(say) != "":
		raid.hud.toast(str(say), 7.0)
	Sfx.ui("stinger", -13.0)
	if p.has("flag"):
		Game.flags[p.flag] = true
	if Game.part_step(run.id, str(c.name)):
		_next(run)
	if run.id == "m_badger" and p.get("do") == "clear":
		raid.hud.notify("岗哨已确认 · 回营找老周领取补给，阵亡也保留资格", GOLD)
	elif run.id == "m_badger" and c.has("exit"):
		# The story key opens this exit for this raid. Keep it for the hand-in.
		c.exit.erase("need")
		c.exit.erase("key")
		raid.hud.notify("外闸已打开 · 本次可从%s直接撤离" % c.exit.name, GOLD)


func _next(run: Dictionary) -> void:
	runs.erase(run)
	_open(run.id)
	if not Game.quest_ready(run.id):
		raid.hud.notify("下一步：%s" % Game.quest_goal(run.id), GOLD if run.main else SIDE)


## The running story step's own goal is reached.
func core_done(id: String) -> void:
	if step.get("id", "") != id or not at_core():
		return
	unmark()
	if id == "m_badger" and map.places.has("badger") and not Game.quest_entry(id).get("again",false):
		# A player can bank the key, then return for the timed gate defence.
		var center: Vector2 = map.places.badger
		var path := raid.find_path(center, map.player_spawn)
		if path.size() > 6:
			var rendezvous: Vector2 = path[mini(14, path.size()-1)]
			raid.extracts.append({"pos": rendezvous, "name": "守林人接应点", "r": 36.0})
			raid.add_marker(rendezvous, "接应点 · 可先带钥匙撤离", Color8(120,214,140), "extract")
			raid.hud.toast("老周：检查站外有人接应。你可以先把钥匙送回来，下次再开闸。", 7.0)
	if step.has("post"):
		Game.next_part(id)
		_open(id)
		if not Game.quest_ready(id):
			raid.hud.notify("下一步：%s" % Game.quest_goal(id), GOLD)
	else:
		Game.quest_changed.emit(id, true)


func _watch_parts() -> void:
	var p := raid.player.global_position
	for run in runs.duplicate():
		for c in (run.spots as Array).duplicate():
			match str(run.p["do"]):
				"clear":
					if c.men.all(func(m): return not is_instance_valid(m) or m.dead):
						if run.id == "m_badger" and p.distance_to(c.pos) > R_VISIT:
							if not c.get("reported", false):
								c["reported"] = true
								raid.hud.notify("%s的枪声停了，靠近岗哨确认。" % c.name, GOLD)
							continue
						_part_done(run, c)
				"reach":
					if p.distance_to(c.pos) < float(run.p.get("r", 90.0)):
						_part_done(run, c)
	if at_core() and step.has("post") and Game.core_met(step.id):
		core_done(step.id)


func _captain(kind: String, at: Vector2, gun: String, men: Array) -> void:
	var b := raid.spawn_ai(kind, raid.free_pos_near(at), 900, gun)
	b.weapon.ammo = int(b.weapon.def.mag)
	for i in men.size():
		raid.spawn_ai(men[i][0], raid.free_pos_near(at + Vector2.from_angle(i * TAU / men.size() + 0.6) * 44.0), 900, men[i][1])


func _mark(p: Vector2) -> void:
	raid.add_marker(p, str(step.mark), GOLD, "story")


## Side work that is done at places: as many of them as are still missing, on the map from the start.
func _side_spots() -> void:
	for q in Game.quests:
		var d := Quests.get_def(q.id)
		if not d.has("spots") or d.region != map.region or int(q.progress) >= int(d.count):
			continue
		var seen: Array = (q.get("spots", []) as Array).duplicate()
		var list: Array = map.pois.filter(func(p): return p.name in d.spots)
		for i in range(list.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var tmp: Dictionary = list[i]
			list[i] = list[j]
			list[j] = tmp
		var n := int(d.count) - int(q.progress)
		if q.id == "i_probes":
			list.sort_custom(func(a,b): return map.cell_center(a.rect.get_center()).distance_to(map.player_spawn) < map.cell_center(b.rect.get_center()).distance_to(map.player_spawn))
		for p in list:
			if n <= 0:
				break
			if p.name in seen and not d.get("again", false):
				continue
			var at := _spot_in(p.rect, d.get("inside", false))
			if at == Vector2.INF:
				continue
			n -= 1
			seen.append(p.name)
			raid.interacts.append({"kind": "device", "id": "spot", "quest": q.id, "spot": p.name, "pos": at, "label": d.label})
			raid.add_marker(at, str(d.mark), SIDE, "spot")


## Somewhere to stand in (or beside) a place that can be walked to, with a little room around it.
func _spot_in(rc: Rect2i, inside: bool) -> Vector2:
	var r := rc if inside else rc.grow(3)
	for i in 80:
		var c := Vector2i(rng.randi_range(r.position.x, r.end.x - 1), rng.randi_range(r.position.y, r.end.y - 1))
		if not map.in_bounds(c) or (map.inside_at(c) > 0) != inside or (not inside and rc.grow(-1).has_point(c) and map.snowy()):
			continue
		var ok := true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				ok = ok and not map.is_solid(c + Vector2i(dx, dy))
		var p := map.cell_center(c)
		for it in raid.interacts:
			ok = ok and it.pos.distance_to(p) > 46.0
		if not ok:
			continue
		var path := raid.find_path(map.player_spawn, p)
		if path.size() > 1 and path[path.size() - 1].distance_to(p) < 24.0:
			return p
	return Vector2.INF


func unmark() -> void:
	raid.markers = raid.markers.filter(func(m): return m.kind != "story")


## The line under the clock while the running step is on this map.
func line() -> String:
	if Story.ending() != "" and not Game.flags.get("ending_seen", false):
		return "上老葛的卡车，离开这里"
	if step.is_empty():
		return ""
	if step.type == "visit" and visited.has(step.what):
		return "活着回到营地"
	if not at_core() and not Game.quest_ready(step.id):
		var n := Game.quest_progress(step.id)
		if step.id == "m_badger" and Game.quest_part(step.id) == 0:
			for run in runs:
				if run.id != step.id:
					continue
				for post in run.spots:
					if raid.player.global_position.distance_to(post.pos) < 310:
						var left := (post.men as Array).filter(func(e): return is_instance_valid(e) and not e.dead).size()
						var action := "守卫剩 %d 人" % left if left else "靠近标点确认"
						if post.has("radio"):
							action = "守卫 %d 人 · 可断线" % left if left else action
						return "%s岗哨 · %s  %s" % [post.name, action, n]
				if run.spots.any(func(c): return c.has("radio")):
					return "解除岗哨 · 清剿或切断电台线路  " + n
		return Game.quest_goal(step.id) + ("  " + n if n != "" else "")
	if Game.quest_ready(step.id):
		return "活着回到营地" if step.type == "fetch" else "回营地告诉%s" % Quests.GIVERS[step.giver]
	return Game.quest_goal(step.id)


func _process(delta: float) -> void:
	if raid.state != "play" or raid.player == null or raid.player.dead:
		return
	tick -= delta
	if tick <= 0.0:
		tick = 0.4
		_watch_parts()
		if at_core() and step.type == "visit" and not visited.has(step.what) and map.places.has(step.what):
			if raid.player.global_position.distance_to(map.places[step.what]) < R_VISIT:
				visited[step.what] = true
				unmark()
				Sfx.ui("stinger", -14.0)
				raid.hud.notify("到了：%s。活着回去告诉%s。" % [step.mark, Quests.GIVERS[step.giver]], GOLD)
		glint_t -= 0.4
		if glint_t <= 0.0:         # a faint ring shows where the side work is to be done
			glint_t = 1.6
			for it in raid.interacts:
				if str(it.get("id", "")) in ["spot", "part", "post_radio"] and not it.get("off", false) and raid.player.global_position.distance_to(it.pos) < 230.0:
					raid.fx.ring(it.pos, 13.0, Color(GOLD if it.id == "post_radio" else SIDE, 0.55), 0.9)
	if not escort.is_empty():
		escort_t -= delta
		if escort_t <= 0.0:
			escort_t = 0.6
			_lead_out()
	if not task.is_empty():
		_run(delta)
	for f in falling:
		f[0] -= delta
		if f[0] <= 0.0 and is_instance_valid(f[1]) and not f[1].dead:
			f[1].die(null)
	falling = falling.filter(func(f): return f[0] > 0.0)


# ------------------------------------------------------------------ devices
## E on a story device. False: nothing of the story's business.
func use_device(it: Dictionary) -> void:
	var sid := str(step.get("id", ""))
	match str(it.id):
		"post_radio":
			if sid == "m_badger" and task.is_empty() and it in raid.interacts and raid.player.global_position.distance_to(it.pos) <= 26:
				_hold("post_radio", "切断电台线路", 12.0, it, 32.0)
				Sfx.play("equip", it.pos, -6.0)
		"spot":
			_use_spot(it)
		"part":
			var p: Dictionary = it.run.p
			if task.is_empty():
				_hold("part", str(p.busy), float(p.secs), it, float(p.get("r", 34.0)), (p.get("waves", []) as Array).duplicate(true))
				task["loud"] = p.get("loud", false)
				task["stay"] = p.has("waves")
				Sfx.play("equip" if p.get("loud", false) else "search", it.pos, -4.0, 0.0)
				if p.has("waves"):
					raid.hud.notify("动静不小——守住这里，别走远。", Color8(220, 84, 64))
		"relay_tap":
			_hold("tap", "接监听器", 6.0, it, 42.0)
			Sfx.play("terminal", it.pos, 0.0, 0.0)
		"server":
			if not raid.ops.power_on():
				raid.ops._refuse("没有电。屏幕是黑的。")
			elif sid != "m_server" or copied or not at_core():
				raid.ops._refuse("数据已经拷出来了。" if copied else "屏幕上只有一行字：需要授权磁盘。")
			else:
				_hold("copy", "拷贝数据", 28.0, it, 74.0, [[4.0, {"tower_guard": 1}], [17.0, {"tower_guard": 1, "tower_officer": 1}]])
				Sfx.play("terminal", it.pos, 2.0, 0.0)
				raid.hud.notify("警报响了——守住终端，别走远。", Color8(220, 84, 64))
		"transmitter":
			if Story.ending() != "":
				raid.ops._refuse("控制台已经没有反应了。")
			elif sid != "m_final":
				raid.ops._refuse("控制台缺一块主板，按什么键都没有反应。")
			elif not at_core():
				raid.ops._refuse("供电还在自动档，塔里随时能掐断。" + Game.quest_goal("m_final") + "。")
			elif not raid.ops.power_on():
				raid.ops._refuse("没有电。")
			else:
				_hold("broadcast", "发射机预热", 90.0, it, 210.0, [[2.0, {"mutant": 5}], [17.0, {"mutant": 4}], [31.0, {"screamer": 1, "mutant": 3}],
					[46.0, {"tower_guard": 3}], [60.0, {"mutant": 6}], [73.0, {"brute": 1, "mutant": 2}]])
				Sfx.play("tower_up", it.pos, 4.0, 0.0)
				raid.hud.notify("塔响了。整个镇子都听见了——守在控制台附近！", Color8(220, 84, 64))


func _use_spot(it: Dictionary) -> void:
	var d := Quests.get_def(it.quest)
	for u in d.get("use", []):
		var have := 0
		for inv in Game.carried_invs():
			have += inv.count(u[0])
		if have < int(u[1]):
			raid.ops._refuse("缺 %s。每一处要 %s。" % [Items.name_of(u[0]), "、".join(d.use.map(func(x): return "%s×%d" % [Items.name_of(x[0]), int(x[1])]))])
			return
	if not task.is_empty():
		return
	_hold("spot", str(d.busy), float(d.secs), it, 120.0 if d.get("loud", false) else 34.0)
	task["quest"] = d
	if str(d.get("model", "")) in ["probe", "finder"] and not it.has("model"):
		it["model"] = true
		if raid.view3d:
			raid.view3d.spot_model(d.model, it.pos)
	Sfx.play("equip" if not d.get("inside", false) else "search", it.pos, -4.0, 0.0)


func _hold(kind: String, label: String, need: float, it: Dictionary, r: float, waves_ := []) -> void:
	if not task.is_empty():
		return
	it["off"] = true
	task = {"kind": kind, "label": label, "t": 0.0, "need": need, "pos": it.pos, "r": r, "near": true, "it": it}
	waves = waves_
	call_t = 0.0


func _run(delta: float) -> void:
	task.near = raid.player.global_position.distance_to(task.pos) < task.r
	if task.near:
		task.t += delta
	elif task.kind in ["tap", "spot", "part", "post_radio"] and not task.get("stay", false):       # let go of the wires: start again
		task.t -= delta * 3.0
		if task.t <= 0.0:
			task.it["off"] = false
			task = {}
			return
	while not waves.is_empty() and task.t >= float(waves[0][0]):
		_wave(waves.pop_front()[1])
	if (task.kind == "spot" and task.quest.get("loud", false)) or (task.kind == "part" and task.loud):
		call_t -= delta
		if call_t <= 0.0:
			call_t = 2.4
			Sfx.play("terminal", task.pos, -2.0, 0.0)
			raid.make_noise(task.pos, 340.0, raid.player)
			raid.fx.ring(task.pos, 60.0, Color(SIDE, 0.5), 1.0)
	elif not task.kind in ["tap", "spot", "part", "post_radio"]:
		call_t -= delta
		if call_t <= 0.0:
			call_t = 6.5
			Sfx.play("alarm", task.pos, -3.0 if task.kind == "copy" else -6.0, 0.0)
			raid.make_noise(task.pos, 420.0 if task.kind == "copy" else 760.0, raid.player)
			if task.kind == "broadcast":
				raid.fx.ring(map.places["tower"], 260.0, Color(1.0, 0.5, 0.4, 0.5), 1.6)
	if task.t >= task.need:
		var kind: String = task.kind
		var at: Vector2 = task.pos
		var it: Dictionary = task.it
		task = {}
		waves.clear()
		if kind == "post_radio":
			for run in runs:
				if run.id != "m_badger":
					continue
				for post in run.spots:
					if post.get("radio", {}) == it:
						post["cut"] = true
						_part_done(run, post)
						return
		elif kind == "spot":
			_spot_done(it)
		elif kind == "part":
			_part_done(it.run, it.spot)
		else:
			_done(kind, at)


func _spot_done(it: Dictionary) -> void:
	var d := Quests.get_def(it.quest)
	for u in d.get("use", []):
		var n := int(u[1])
		for inv in Game.carried_invs():
			if n > 0:
				n -= inv.take(u[0], n)
	raid.markers = raid.markers.filter(func(m): return m.kind != "spot" or m.pos != it.pos)
	if str(d.get("model", "")) == "cache" and raid.view3d:
		raid.view3d.spot_model("cache", it.pos)
	Sfx.ui("build" if d.has("model") else "stinger", -12.0)
	var say: Array = d.get("say", [])
	var i := 0
	for q in Game.quests:
		if q.id == d.id:
			i = int(q.progress)
	Game.quest_spot(d.id, str(it.spot))
	if i < say.size():
		raid.hud.toast(say[i], 5.0)


func _wave(what: Dictionary) -> void:
	for k in what:
		for i in int(what[k]):
			var p: Vector2 = raid.ops.hidden_spot(task.pos, 230.0, 520.0)
			var guns: Array = ["kr5", "kr5", "vsk"] if str(k).begins_with("tower") else (["kr7", "vsk", "bk41"] if k == "deserter" else ["pm9", "toz12", "kr7"])
			var a := raid.spawn_ai(k, p, 960, guns[rng.randi() % 3])
			if a is Hound:
				a._aggro(raid.player)
			elif a is Raider:
				a.alerted(raid.player.global_position)


func _done(kind: String, at: Vector2) -> void:
	match kind:
		"tap":
			Sfx.ui("radio", -2.0)
			unmark()
			Game.quest_event("do", "relay_tap")
			_open("m_listen")
			raid.make_noise(at, 420.0, raid.player)
			raid.hud.toast("监听器接好了。耳机里有个女人的声音：“……四〇七一。四〇七二。四〇七三……”", 6.0)
			raid.hud.notify("下一步：%s" % Game.quest_goal("m_listen"), GOLD)
		"copy":
			copied = true
			unmark()
			Sfx.ui("radio", -2.0)
			var left := 1
			for inv in Game.carried_invs():
				if left > 0:
					left = inv.add("lab_data", 1)
			if left > 0:
				raid.drop_to_ground(Inventory.new_item("lab_data", 1))
			raid.hud.notify("拷完了。硬盘到手" + ("，在你脚边。" if left > 0 else "，离开这里。"), GOLD)
		"broadcast":
			raid.hud.story_choice(finish)


# ------------------------------------------------------------------ the end
func finish(kind: String) -> void:
	Game.flags["ending"] = kind
	Game.complete_quest("m_final")
	step = {}
	unmark()
	var c: Vector2 = map.places["tower"]
	if kind == "silence":
		Sfx.play("breaker", c, 6.0, 0.0)
		raid.hud.notify("信号断了。街上的脚步声一下子全停了。", GOLD)
		for e in raid.enemies:
			if is_instance_valid(e) and e is Hound and e.team == 2 and not e.dead:
				falling.append([0.6 + e.global_position.distance_to(c) / 760.0, e])
	else:
		Sfx.play("tower_up", c, 6.0, 0.0)
		raid.hud.notify("所有频率上同时响起她的声音。四千一百一十三个名字。", GOLD)
		raid.make_noise(c, 1500.0, raid.player)
		for i in 3:
			raid.fx.ring(c, 300.0 + i * 140.0, Color(1.0, 0.85, 0.5, 0.6), 1.6 + i * 0.5)
	# 老葛 comes for the player
	if not raid.ops.opened.has("gate"):
		raid.ops.open_door("gate")
	var tp := raid.free_pos_near(map.places["gate"] + Vector2(0, 62))
	raid.extracts.append({"pos": tp, "name": "老葛的卡车", "r": 72.0})
	raid.add_marker(tp, "老葛的卡车", Color8(120, 214, 140), "story")
	Sfx.play("truck", tp, 2.0, 0.0)
	raid.park_truck(tp, 0.0)
	_take_gate(tp)
	for i in 4:           # two stay with the truck, two come in
		var at := raid.free_pos_near(tp + Vector2.from_angle(i * TAU / 4.0 + 0.66) * 48.0)
		var w: Raider = raid.spawn_ai("warden", at, 970, ["kr7", "toz12", "vsk", "kr7"][i])
		w.home = at
		if i >= 2:
			w.pace = 0.95
			w.errand = true
			w.max_hp = 320.0        # 老葛 sends his best men
			w.hp = w.max_hp
			escort.append(w)
	raid.hud.notify("无线电：老葛：车停在研究所大门口，我派了两个人进去接你。出来！", Color8(120, 214, 140))


## The wardens shot their way in: whoever of the garrison stood between the gate and the player or could have come to
## stop them, out of the player's sight, lies there now.
func _take_gate(at: Vector2) -> void:
	var n := 0
	var p := raid.player.global_position
	for e in raid.enemies.duplicate():
		if is_instance_valid(e) and e is Raider and not e.dead and e.team == 3 and e.title == "" and not e.seen_by_player:
			var q: Vector2 = e.global_position
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, at, p)) < 700.0 and q.distance_to(p) > 160.0:
				e.die(null)
				n += 1
	for i in (5 if n > 0 else 0):
		get_tree().create_timer(0.1 + i * 0.28, false).timeout.connect(Sfx.play_far.bind("shot_far", at, -5.0))


## The two who came in stay close to the player, whatever way he takes. They fight whom they see, but they do not
## wait for somebody behind a wall or go looking for him.
func _lead_out() -> void:
	var p := raid.player.global_position
	for i in escort.size():
		var w = escort[i]
		if not is_instance_valid(w) or w.dead:
			continue
		if not w.state in [Raider.S.IDLE, Raider.S.PATROL]:
			if w.can_see or (w.state in [Raider.S.COMBAT, Raider.S.COVER] and w.lost_t < 1.5):
				continue
			w.target = null
			w._set_state(Raider.S.IDLE)
		w.home = p
		if w.global_position.distance_to(p) > 70.0:
			if w.state == Raider.S.IDLE or w.repath_t <= 0.0:
				w._set_state(Raider.S.PATROL)
				w._go(raid.free_pos_near(p + Vector2.from_angle(PI * i + 0.6) * 34.0))
				w.repath_t = 1.2
		elif not met and w.seen_by_player:
			met = true
			raid.hud.bark(w, "自己人！车在大门口，跟我们走。")


## Only actual setbacks count. Pick one job, before dropping the inventory.
## Unrelated errands, retained kill progress and routine deaths are exempt.
func interrupted_job() -> String:
	if not task.is_empty():
		var it: Dictionary = task.it
		var id := str(it.get("quest", it.get("run", {}).get("id", step.get("id", ""))))
		if Game.quest_active(id) and not Game.quest_ready(id):
			return id
	if not step.is_empty() and step.type == "visit" and visited.has(step.what):
		return step.id
	for id in fetch_before:
		var d := Quests.get_def(id)
		if d.is_empty() or not Game.quest_active(id) or Quests.region_of(d) not in ["", map.region]:
			continue
		var found := Game.count_owned(d.item)
		if found >= int(d.count) and found > int(fetch_before[id]) and Game.stash.count(d.item) < int(d.count):
			return id
	for q in Game.quests:
		var d := Quests.get_def(q.id)
		if d.is_empty() or Game.quest_ready(q.id) or Quests.region_of(d) not in ["", map.region]:
			continue
		if d.type == "night" and raid.night_level() > 0.55 and raid.raid_time >= 60.0:
			return q.id
		if d.type == "haul" and raid._carried_value() - raid.start_value >= int(d.count):
			return q.id
	return ""


## The raid is over: places count only if the player lived to tell.
func on_end(success: bool, gain: int) -> void:
	if not success:
		return
	for v in visited:
		Game.quest_event("visit", v)
	Game.quest_event("haul", "", gain)
	if map.snowy() and raid.shots == 0 and gain >= 15000:
		Game.quest_event("do", "quiet_town")
	if raid.night_level() > 0.55:
		Game.quest_event("night", "")
