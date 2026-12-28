extends Node
## Design tool (not part of run_all): how long does the game last? Plays the story, the side work and the camp many times
## on sampled maps of all three regions with a simple model of a player, and reports raids / hours until the ending,
## until every quest is done and until the camp is fully built. Distances, loot, enemies, prices, rewards and reputation
## gates are the game's own numbers; walking, fighting and deciding speed and the death rate are ASSUMPTIONS (PROFILES).
## Run headless:  Godot --headless --path . -- --autotest=playtime --start=hub      (--old=1: only what the game had before
## the White Tower content: one region, 18 quests, no story, the camp's first levels)

const PROFILES := {
	# speed: average px/s incl. sprint bursts and stops; detour: path length / straight line;
	# human / beast / hard: seconds per enemy (captains count 5x hard); box: seconds per container on top of the search time;
	# camp: seconds in camp per raid; death: chance to lose a raid (first raids -> after 15 raids); risk: how much the
	# town (x 0.1, fading over ten raids there) and the big story fights (x 0.15) add to that;
	# sites: how many places he visits per raid before heading out; corpses: searches every body; picky: goes only where
	# something he needs can be; aim: how often the others do (else simply the nearest place)
	"speedrun (story only)": {"speed": 84.0, "detour": 1.25, "human": 6.0, "beast": 2.5, "hard": 9.0, "box": 1.5, "camp": 60.0,
		"death": [0.05, 0.05], "risk": 0.4, "sites": 99, "corpses": false, "picky": true, "shops": true, "camp_too": false, "story_only": true},
	"expert (everything)": {"speed": 84.0, "detour": 1.25, "human": 6.0, "beast": 3.0, "hard": 9.0, "box": 1.5, "camp": 75.0,
		"death": [0.05, 0.05], "risk": 0.4, "sites": 99, "corpses": false, "picky": true, "shops": true, "camp_too": true, "story_only": false},
	"average": {"speed": 55.0, "detour": 1.5, "human": 15.0, "beast": 8.0, "hard": 28.0, "box": 7.0, "camp": 240.0,
		"death": [0.4, 0.15], "risk": 1.0, "sites": 6, "corpses": true, "picky": false, "aim": 0.5, "shops": false, "camp_too": true, "story_only": false},
	"careful beginner": {"speed": 42.0, "detour": 1.7, "human": 22.0, "beast": 12.0, "hard": 40.0, "box": 10.0, "camp": 330.0,
		"death": [0.6, 0.25], "risk": 1.5, "sites": 5, "corpses": true, "picky": false, "aim": 0.35, "shops": false, "camp_too": true, "story_only": false},
}
const LOAD := 4.0        # seconds of loading / fades per raid
const MAX_RAID := {"forest": 35.0 * 60.0, "town": 45.0 * 60.0, "institute": 40.0 * 60.0}
const MAPS := {"forest": 30, "town": 20, "institute": 12}      # raids rolled in each level scene
const RUNS := 60
const FIGHTS := ["m_badger", "m_server", "m_crow", "m_final"]
const HARD := ["raider_elite", "raider_sniper", "tower_officer", "tower_sniper", "brute"]

var rng := RandomNumberGenerator.new()
var maps := {"forest": [], "town": [], "institute": []}
var holds := {"forest": {}, "town": {}, "institute": {}}      # item or enemy kinds that can be found there
var open_quests := {}
var side: Array = Quests.LIST
var main: Array = Quests.MAIN
var fac := {}                                # facility -> levels
const NEW_SIDE := ["w_quiet", "w_night", "w_caches", "w_snipers", "i_probes", "i_counter"]


func run() -> void:
	await AutoTest.frames(2)
	rng.seed = 99
	for fid in Base.FAC:
		fac[fid] = Base.FAC[fid].levels
	if "--old=1" in OS.get_cmdline_user_args():
		side = side.filter(func(q): return not q.has("needs") and not q.id in NEW_SIDE)
		main = []
		for x in [["workbench", 3], ["generator", 2], ["radio", 2], ["medbay", 3]]:
			fac[x[0]] = fac[x[0]].slice(0, x[1])
	for reg in MAPS:
		for i in MAPS[reg]:
			maps[reg].append(_sites(Regions.generate(reg, 5000 + i * 7919)))
	for reg in maps:
		for mp in maps[reg]:
			for s in mp.sites:
				for b in s.boxes:
					for l in b.loot:
						holds[reg][l.id] = true
				for f in s.foes:
					holds[reg][f] = true
					for e in Items.LOOT[Foes.of(f).loot[0]]:
						holds[reg][e[0]] = true
	for k in ["deserter", "drop_manifest", "rad_sample"]:
		holds.forest[k] = true
	for q in side:
		if q.type == "do" or q.type == "haul" or q.type == "night":
			for reg in (["forest", "town", "institute"] if q.region == "" else [q.region]):
				holds[reg]["#" + q.id] = true
	holds.town["brute_heart"] = true
	holds.institute["brute_heart"] = true
	for pname in PROFILES:
		var res: Array = []
		open_quests = {}
		for i in RUNS:
			res.append(_play(PROFILES[pname]))
		_report(pname, res)
		if not open_quests.is_empty() and not PROFILES[pname].story_only:
			AutoTest.log_msg("   not finished in time: %s" % str(open_quests))
	AutoTest.finish(0)


## A map boiled down to places worth a visit: {pos, boxes: [{kind, loot, key}], foes: [kind]}.
func _sites(m: MapData) -> Dictionary:
	var sites: Array = []
	for p in m.pois:
		var r: Rect2 = Rect2(Vector2(p.rect.position) * 16.0, Vector2(p.rect.size) * 16.0)
		if p.name == "白塔研究所":       # the whole walled yard: its buildings are listed on their own
			continue
		sites.append({"pos": r.get_center(), "rect": r.grow(40.0), "boxes": [], "foes": [], "name": p.name})
	for z in m.rad_zones:
		sites.append({"pos": z.pos, "rect": Rect2(z.pos - Vector2(60, 60), Vector2(120, 120)), "boxes": [], "foes": [], "name": "rad"})
	for c in m.containers:
		var s := _site_at(sites, c.pos)
		if s.is_empty():
			s = {"pos": c.pos, "rect": Rect2(c.pos, Vector2.ZERO), "boxes": [], "foes": [], "name": "road"}
			sites.append(s)
		s.boxes.append({"kind": c.kind, "loot": c.loot, "key": c.get("key", "")})
	var packs := {}
	for e in m.enemies:
		var s := _site_at(sites, e.pos)
		if s.is_empty():
			if not packs.has(e.group):
				packs[e.group] = {"pos": e.pos, "rect": Rect2(e.pos, Vector2.ZERO), "boxes": [], "foes": [], "name": "pack"}
				sites.append(packs[e.group])
			s = packs[e.group]
		s.foes.append(e.kind)
	var ex: Array = []
	for e in m.extracts:
		if not e.has("need"):
			ex.append(e.pos)
	var names := {}
	for s in sites:
		if not names.has(s.name):
			names[s.name] = s
	return {"ways": m.exits, "spawn": m.player_spawn, "sites": sites, "extracts": ex, "size": m.px_size(), "places": m.places, "names": names}


func _site_at(sites: Array, p: Vector2) -> Dictionary:
	for s in sites:
		if s.rect.size.x > 0.0 and s.rect.has_point(p):
			return s
	return {}


func _play(pf: Dictionary) -> Dictionary:
	var st := {"checkpoints": {}, "field": {"forest": 0, "town": 0, "institute": 0}, "rep": {"wardens": 0, "institute": 0}, "active": {}, "done": {}, "bag": {}, "money": 18000.0, "xp": 0.0, "step": 0, "got": false,
		"base": {}, "t": 0.0, "raids": 0, "deaths": 0, "t_raid": 0.0, "pre": {}, "q_t": -1.0, "q_raids": 0, "b_t": -1.0, "b_raids": 0,
		"s_t": -1.0, "s_raids": 0, "s_side": 0, "town_t": -1.0, "town_n": 0, "threat": 1, "spots": {}}
	for it in [["scrap", 4], ["cloth", 3]]:
		st.bag[it[0]] = it[1]
	_camp(st, pf)
	while st.raids < 400:
		var previous: int = st.step
		_raid(st, pf)
		_camp(st, pf)
		if previous != st.step:
			var points := 1
			var balance := int(st.xp)
			while balance >= Skills.xp_need(points):
				balance -= Skills.xp_need(points)
				points += 1
			var built := 0
			for id in st.base:
				built += int(st.base[id])
			st.checkpoints[st.step] = [st.t/60, st.raids, points, built, st.deaths, st.done.size()]
		if st.town_t < 0.0 and st.step >= 3:
			st.town_t = st.t
		if main.is_empty():
			st.s_t = 0.0
		if st.s_t < 0.0 and st.step >= main.size():
			st.s_t = st.t
			st.s_raids = st.raids
			st.s_side = st.done.size()
			if pf.story_only:
				break
		if st.q_t < 0.0 and st.done.size() == side.size() and st.s_t >= 0.0:
			st.q_t = st.t
			st.q_raids = st.raids
		if st.b_t < 0.0 and _base_full(st):
			st.b_t = st.t
			st.b_raids = st.raids
		if st.q_t >= 0.0 and (st.b_t >= 0.0 or not pf.camp_too):
			break
	for q in side:
		if not st.done.has(q.id):
			open_quests[q.id] = int(open_quests.get(q.id, 0)) + 1
	return st


# ------------------------------------------------------------------ what he is after
func _step(st: Dictionary) -> Dictionary:
	return main[st.step] if st.step < main.size() else {}


func _step_open(st: Dictionary) -> bool:
	var q := _step(st)
	return not q.is_empty() and int(st.rep[Quests.rep_key(q.giver)]) >= int(q.req_rep)


## Side work he cares about: all of it, or only what the story's next reputation gates ask for.
func _cares(st: Dictionary, pf: Dictionary, q: Dictionary) -> bool:
	if not pf.story_only:
		return true
	var key := Quests.rep_key(q.giver)
	var have := int(st.rep[key])
	for i in range(st.step, main.size()):
		var mq: Dictionary = main[i]
		if Quests.rep_key(mq.giver) != key:
			continue
		if have < int(mq.req_rep):
			return true
		have += int(mq.rep)
	return false


## Items some open quest (and, if he builds, the rest of the camp) still needs {id: count}.
func _wants(st: Dictionary, pf: Dictionary) -> Dictionary:
	var w := {}
	for q in side:
		if q.type == "fetch" and not st.done.has(q.id) and st.active.has(q.id) and _cares(st, pf, q):
			w[q.item] = int(w.get(q.item, 0)) + int(q.count)
	if pf.camp_too:
		for fid in Base.FAC:
			for i in range(int(st.base.get(fid, 0)), fac[fid].size()):
				for mt in fac[fid][i].mats:
					w[mt[0]] = int(w.get(mt[0], 0)) + int(mt[1])
	for id in w.keys():
		w[id] -= int(st.bag.get(id, 0))
		if w[id] <= 0:
			w.erase(id)
	return w


func _kill_wants(st: Dictionary, pf: Dictionary) -> Dictionary:
	var w := {}
	for q in side:
		if q.type == "kill" and st.active.has(q.id) and int(st.active[q.id]) < int(q.count) and _cares(st, pf, q):
			for k in q.targets:
				w[k] = true
	return w


func _can_hold(table: String, wants: Dictionary) -> bool:
	for e in Items.LOOT.get(table, []):
		if wants.has(e[0]):
			return true
	return wants.has("waybill") and table == "freight" or wants.has("relay_module") and table == "tech"


## Side work of the other kinds (places, knife work, night, haul) that is still open in this region.
func _deeds(st: Dictionary, pf: Dictionary, reg: String) -> Array:
	var out: Array = []
	for q in side:
		if not q.type in ["kill", "fetch"] and st.active.has(q.id) and int(st.active[q.id]) < int(q.count):
			if (q.region == "" or q.region == reg) and _cares(st, pf, q):
				out.append(q)
	return out


func _region(st: Dictionary, pf: Dictionary) -> String:
	if st.step < 3:
		return "forest"
	var n := {"forest": 0.3, "town": 0.3}
	if st.step > 6:
		n["institute"] = 0.3
	for reg in n:
		for id in _wants(st, pf):
			n[reg] += 1.0 if holds[reg].has(id) else 0.0
		for k in _kill_wants(st, pf):
			n[reg] += 1.0 if holds[reg].has(k) else 0.0
		for q in _deeds(st, pf, reg):
			n[reg] += 1.0 if q.region == reg else 0.0
	if _step_open(st) and (pf.picky or rng.randf() < 0.65):
		return _step(st).region
	var x: float = rng.randf() * n.values().reduce(func(a, b): return a + b, 0.0)
	for reg in n:
		x -= n[reg]
		if x <= 0.0:
			return reg
	return "town"


## The parts of a quest before or after its own goal: way, work and whoever comes for it. Returns [seconds, where he is then].
func _parts(list: Array, mp: Dictionary, pos: Vector2, pf: Dictionary) -> Array:
	var t := 0.0
	for p: Dictionary in list:
		var spots: Array = []
		for a: String in p.at:
			if a.begins_with("#"):
				if mp.places.has(a.substr(1)):
					spots.append(mp.places[a.substr(1)])
			elif a.begins_with("@"):
				spots.append_array(mp.ways.filter(func(e): return e.name == a.substr(1)).map(func(e): return e.pos))
			else:
				spots.append_array(mp.sites.filter(func(s): return s.name == a).map(func(s): return s.pos))
		for k in mini(int(p.get("n", 1)), spots.size()):
			spots.sort_custom(func(a, b): return a.distance_to(pos) < b.distance_to(pos))
			var to: Vector2 = spots.pop_front()
			t += pos.distance_to(to) * pf.detour / pf.speed + float(p.get("secs", 0.0)) + (0.0 if pf.picky else 6.0)
			pos = to
			var foes: Array = p.get("squad", []).map(func(q): return q[0])
			if p.do == "clear":
				foes += mp.sites.filter(func(s): return s.pos == to).reduce(func(a, s): return s.foes, [])
			for w in p.get("waves", []):
				for kind in w[1]:
					for i in int(w[1][kind]):
						foes.append(kind)
			for f in foes:
				t += pf.hard if f in HARD else (pf.beast if Foes.is_beast(f) else pf.human)
	return [t, pos]


## The story's work in this raid as one more place: {pos, secs, foes, name: "goal"}.
func _goal(st: Dictionary, mp: Dictionary) -> Dictionary:
	var g := {"pos": Vector2.ZERO, "rect": Rect2(), "boxes": [], "foes": [], "name": "goal", "secs": 5.0, "boss": 0}
	var home := ""
	match _step(st).id:
		"m_listen":
			home = "中继站"
			g.pos = mp.places.get("relay_tap", Vector2.ZERO)
			g.secs = 8.0
		"m_route":
			home = "货运站"
		"m_badger":
			home = "检查站"
			g.foes = ["deserter", "deserter", "deserter"]
			g.boss = 1
		"m_town":
			g.pos = mp.places.square
			g.foes = ["mutant", "mutant", "mutant", "mutant"]
		"m_records":
			home = "诊所"
			g.secs = 20.0
		"m_power":
			home = "变电站"
			g.secs = 18.0
		"m_card":
			g.pos = mp.places.gate
			home = "研究所岗哨"
			g.foes = ["tower_guard", "tower_guard", "tower_officer"]
			g.secs = 5.0
		"m_server":
			home = "研究楼"
			g.pos = mp.places.server
			g.foes = ["tower_guard", "tower_guard", "tower_guard", "tower_guard"]
			g.secs = 28.0
		"m_crow":
			home = "发射塔"
			g.pos = mp.places.transmitter
			g.foes = ["tower_guard", "tower_guard", "tower_guard", "mutant", "mutant", "mutant"]
			g.boss = 1
		"m_final":
			home = "发射塔"
			g.pos = mp.places.transmitter
			g.secs = 96.0          # the fighting happens while the transmitter warms up
	if home != "":
		var s: Dictionary = mp.names.get(home, {})
		if s.is_empty():
			return {}
		if g.pos == Vector2.ZERO:
			g.pos = s.pos
		if _step(st).id == "m_listen":
			g.foes = ["raider_a"]
			g.secs = 6.0
		elif _step(st).id == "m_route":
			g.foes = ["raider_a","raider_b"]
		elif _step(st).id != "m_badger":
			g.foes.append_array(s.foes)
		g.boxes = s.boxes
		g["home"] = s
	return g


func _raid(st: Dictionary, pf: Dictionary) -> void:
	var reg := _region(st, pf)
	var mp: Dictionary
	var goal := {}
	for tries in 60:
		mp = maps[reg][rng.randi() % maps[reg].size()]
		if not _step_open(st) or _step(st).region != reg:
			break
		goal = _goal(st, mp)
		if not goal.is_empty():
			break
	st.raids += 1
	st.town_n += int(reg != "forest")
	st.threat = clampi(st.threat + rng.randi_range(-1, 1), 1, 3)
	var t := 0.0
	var pos: Vector2 = mp.spawn
	var found := {}
	var value := 0.0
	var left: Array = mp.sites.duplicate()
	if goal.has("home"):
		left.erase(goal.home)
	# today's extras: an airdrop on about 28% of the days
	if rng.randf() < 0.28:
		left.append({"pos": (pos + Vector2.from_angle(rng.randf() * TAU) * 700.0).clamp(Vector2(160, 160), mp.size - Vector2(160, 160)),
			"rect": Rect2(), "boxes": [{"kind": "airdrop", "loot": Items.roll_loot("airdrop", 5, rng) + [{"id": "drop_manifest", "n": 1}], "key": ""}],
			"foes": ["raider_a", "raider_b", "raider_c"] if reg == "forest" else ["tower_guard", "tower_guard", "tower_guard"], "name": "drop", "after": 125.0})
	var chance: float = lerpf(pf.death[0], pf.death[1], clampf(st.raids / 15.0, 0.0, 1.0))
	if reg != "forest":
		chance += 0.1 * pf.risk * clampf(1.0 - st.town_n / 10.0, 0.2, 1.0)
	if not goal.is_empty() and _step(st).id in FIGHTS:
		chance += 0.15 * pf.risk
	var lost := rng.randf() < chance
	var sites_max: int = pf.sites
	if lost:
		sites_max = rng.randi_range(1, 4)
		goal = {}
	var searched := 0
	var kills := 0
	var landmarks := {}
	var visited := 0
	var got := false
	if not lost:                # the first parts of the side work that is open here
		for q in side:
			if st.active.has(q.id) and not st.pre.has(q.id) and not q.get("pre", []).is_empty() and Quests.region_of(q) == reg and _cares(st, pf, q) and t < 600.0:
				var w := _parts(q.pre, mp, pos, pf)
				t += w[0]
				pos = w[1]
				st.pre[q.id] = true
	while visited < sites_max and t < MAX_RAID[reg]:
		var wants := _wants(st, pf)
		for id in found:
			if wants.has(id):
				wants[id] -= found[id]
				if wants[id] <= 0:
					wants.erase(id)
		var kw := _kill_wants(st, pf)
		var deeds := _deeds(st, pf, reg)
		# A haul objective is value-based, so item-ID filtering alone would skip every box.
		var cargo := value
		for id in found:
			cargo += found[id] * float(Items.get_def(id).price)
		var hauling := deeds.any(func(q): return q.type == "haul" and cargo < q.count)
		# the story first (the average player looks at two places on the way), then the nearest place that can still help
		var best := {}
		if not goal.is_empty() and not got and (pf.picky or visited >= 2):
			best = goal
		else:
			var bd := INF
			var aim: bool = pf.picky or rng.randf() < float(pf.aim)
			for s in left:
				if aim:
					var ok: bool = hauling and not s.boxes.is_empty()
					for q in deeds:
						if q.has("spots") and s.name in q.spots and (q.get("again", false) or not s.name in st.spots.get(q.id, [])):
							ok = true
					for b in s.boxes:
						if _can_hold(b.kind, wants):
							ok = true
						for l in b.loot:
							if l.id == "drop_manifest" and wants.has("drop_manifest"):
								ok = true
					for f in s.foes + (["deserter"] if s.name == "rad" and reg == "forest" else []):
						if kw.has(f) or _can_hold(Foes.of(f).loot[0], wants):
							ok = true
					if not ok:
						continue
				var d: float = pos.distance_to(s.pos)
				if d < bd:
					bd = d
					best = s
			if best.is_empty() and not pf.picky:        # nothing he needs: take the nearest place
				for s in left:
					if pos.distance_to(s.pos) < bd:
						bd = pos.distance_to(s.pos)
						best = s
		if best.is_empty():
			break
		left.erase(best)
		visited += 1
		if best.name not in ["pack", "road", "rad", "drop"]:
			landmarks[best.pos] = true
		if best.name == "goal":
			var w := _parts(_step(st).get("pre", []), mp, pos, pf)
			t += w[0]
			pos = w[1]
		t += pos.distance_to(best.pos) * pf.detour / pf.speed
		t = max(t, best.get("after", 0.0))
		pos = best.pos
		var foes: Array = best.foes.duplicate()
		for q in deeds:
			if q.has("spots") and best.name in q.spots and (q.get("again", false) or not best.name in st.spots.get(q.id, [])):
				t += float(q.secs) + pf.box
				st.active[q.id] = int(st.active[q.id]) + 1
				if not st.spots.has(q.id):
					st.spots[q.id] = []
				st.spots[q.id].append(best.name)
		if best.name == "rad" and reg == "forest" and rng.randf() < 0.6 + 0.15 * (st.threat - 1):
			for i in (2 if rng.randf() < 0.65 else 3):
				foes.append("deserter")
		if visited == 2 and reg == "forest":
			for i in rng.randi_range(0, 3):
				foes.append("raider_a")      # the road patrol
		if best.name == "goal":
			got = true
			t += best.secs + best.boss * 5.0 * pf.hard
			var w := _parts(_step(st).get("post", []), mp, pos, pf)
			t += w[0]
			pos = w[1]
			st.xp += 500.0 * best.boss
			if _step(st).id == "m_final":
				foes = []                    # they are fought while he waits
		kills += foes.size()
		for f in foes:
			t += pf.hard if f in HARD else (pf.beast if Foes.is_beast(f) else pf.human)
			st.xp += float(Foes.of(f).xp)
			for q in deeds:        # knife work: a careful player gets close now and then
				if q.get("what", "") == ("counter" if Foes.is_beast(f) else "takedown") and rng.randf() < (0.5 if pf.picky else 0.2):
					st.active[q.id] = mini(int(q.count), int(st.active[q.id]) + 1)
			for q in side:
				if q.type == "kill" and st.active.has(q.id) and f in q.targets:
					st.active[q.id] = mini(int(q.count), int(st.active[q.id]) + 1)
			var lt: Array = Foes.of(f).loot
			for d in Foes.of(f).get("drops", []):
				found[d[0]] = int(found.get(d[0], 0)) + int(d[1])
			if (pf.corpses and not (f == "mutant" and rng.randf() < 0.5)) or _can_hold(lt[0], wants):
				var loot: Array = Items.roll_loot(lt[0], rng.randi_range(lt[1], lt[2]), rng)
				var gun: bool = not Foes.is_beast(f)
				t += pf.box + (0.36 if searched >= 3 else 0.45) * (loot.size() + (2 if gun else 0))
				if gun:
					value += 6000.0 if reg == "forest" else 9000.0      # his gun, worn, at the trader's price
				value += _take(loot, found)
		for b in best.boxes:
			if pf.picky and not hauling and not _can_hold(b.kind, wants) and b.kind != "airdrop":
				continue
			if b.key != "" and not found.has(b.key) and not st.bag.has(b.key) and rng.randf() > 0.35:
				continue
			t += pf.box + (0.36 if searched >= 3 else 0.45) * b.loot.size()
			searched += 1
			st.xp += 40 if "safe" in b.kind else 8
			value += _take(b.loot, found)
	if lost:
		st.deaths += 1
		st.t += t + pf.camp + LOAD
		st.t_raid += t
		st.money = max(0.0, st.money - 12000.0)     # buying a new kit
		return
	# Approximate site and combat counts. Auxiliary encounters during multipart tasks
	# are timed separately, so their kills do not contribute to these estimates.
	var earned := int(searched >= 3) + int(kills >= 3) + int(landmarks.size() >= 2)
	var before := int(st.field[reg])
	st.field[reg] = mini(9, before + earned)
	for milestone in Raid.Fieldwork.MILESTONES:
		if before < milestone[0] and st.field[reg] >= milestone[0]:
			st.rep["wardens" if reg == "forest" else "institute"] += milestone[1]
	var de := INF
	for e in mp.extracts:
		de = min(de, pos.distance_to(e))
	t += de * pf.detour / pf.speed + 6.0
	for id in found:
		st.bag[id] = int(st.bag.get(id, 0)) + found[id]
	st.money += value - 2500.0     # ammo, food, repairs
	st.xp += 120 + value * 2.0 / 250.0
	var gain := value
	for id in found:
		gain += found[id] * float(Items.get_def(id).price)
	for q in _deeds(st, pf, reg):
		if q.type == "night" and rng.randf() < 0.35:
			st.active[q.id] = int(st.active[q.id]) + 1
		elif q.type == "haul" and gain >= float(q.count):
			st.active[q.id] = q.count
		elif q.get("what", "") == "quiet_town" and rng.randf() < (0.6 if pf.picky else 0.15):
			st.active[q.id] = 1
	st.got = got
	st.t += t + pf.camp + LOAD
	st.t_raid += t


## Puts loot into the bag; returns what the rest would sell for.
func _take(loot: Array, found: Dictionary) -> float:
	var v := 0.0
	for l in loot:
		var d: Dictionary = Items.get_def(l.id)
		if d.type == "weapon" or d.type == "armor" or d.type == "mod":
			v += d.price * 0.35
		else:
			found[l.id] = int(found.get(l.id, 0)) + int(l.n)
	return v


func _camp(st: Dictionary, pf: Dictionary) -> void:
	if st.got:
		var mq := _step(st)
		st.money += mq.money
		st.xp += 80 + int(mq.money / 40)
		st.rep[Quests.rep_key(mq.giver)] += int(mq.rep)
		st.step += 1
		st.got = false
	for pass_ in 6:
		for q in side:
			if st.done.has(q.id) or (q.has("needs") and st.step < 3) or (not main.is_empty() and int(q.get("ch", 1)) > st.step + 1):
				continue
			var key := Quests.rep_key(q.giver)
			if not st.active.has(q.id) and st.rep[key] >= int(q.req_rep):
				st.active[q.id] = 0
			if not st.active.has(q.id):
				continue
			if q.has("pre") and not st.pre.has(q.id):
				continue
			var ready := int(st.active[q.id]) >= int(q.count) if q.type != "fetch" else int(st.bag.get(q.item, 0)) >= int(q.count)
			if not ready and pf.shops and q.type == "fetch" and _cares(st, pf, q):
				# buy what is missing if somebody sells it
				for who in Quests.STOCK:
					for s in Quests.STOCK[who]:
						if s[0] == q.item and st.rep[Quests.rep_key(who)] >= int(s[1]) and not ready:
							var miss: int = int(q.count) - int(st.bag.get(q.item, 0))
							var cost: float = miss * Items.get_def(q.item).price * 1.15
							if st.money >= cost + 3000.0:
								st.money -= cost
								st.bag[q.item] = int(q.count)
								ready = true
			if ready:
				if q.type == "fetch":
					st.bag[q.item] -= int(q.count)
				st.money += q.money
				st.rep[key] += int(q.rep)
				st.xp += 80 + q.money / 40.0
				st.done[q.id] = true
				st.active.erase(q.id)
	if not pf.camp_too:
		return
	# build whatever is affordable (quest items are kept back)
	var keep := {}
	for q in side:
		if q.type == "fetch" and st.active.has(q.id):
			keep[q.item] = int(keep.get(q.item, 0)) + int(q.count)
	for pass_ in 3:
		for fid in Base.FAC:
			var lv := int(st.base.get(fid, 0))
			if lv >= fac[fid].size():
				continue
			var nd: Dictionary = fac[fid][lv]
			var ok: bool = st.money >= nd.money + 4000.0
			for r in nd.req:
				ok = ok and int(st.base.get(r, 0)) >= int(nd.req[r])
			for mt in nd.mats:
				ok = ok and int(st.bag.get(mt[0], 0)) - int(keep.get(mt[0], 0)) >= int(mt[1])
			if ok:
				st.money -= nd.money
				for mt in nd.mats:
					st.bag[mt[0]] -= int(mt[1])
				st.base[fid] = lv + 1


func _base_full(st: Dictionary) -> bool:
	for fid in Base.FAC:
		if int(st.base.get(fid, 0)) < fac[fid].size():
			return false
	return true


func _pct(a: Array, k: float) -> float:
	if a.is_empty():
		return -1.0
	a.sort()
	return a[clampi(int(a.size() * k), 0, a.size() - 1)]


func _line(what: String, res: Array, t_key: String, r_key: String) -> void:
	var h := []
	var r := []
	for s in res:
		if s[t_key] >= 0.0:
			h.append(s[t_key] / 3600.0)
			if r_key != "":
				r.append(float(s[r_key]))
	if h.is_empty():
		return
	var raids := ", raids %d (%d-%d)" % [_pct(r, 0.5), _pct(r, 0.1), _pct(r, 0.9)] if r_key != "" else ""
	AutoTest.log_msg("   %s: %.1f h (p10 %.1f, p90 %.1f)%s, %d of %d runs" % [what, _pct(h, 0.5), _pct(h, 0.1), _pct(h, 0.9), raids, h.size(), res.size()])


func _report(pname: String, res: Array) -> void:
	var raid_min := 0.0
	var deaths := 0.0
	var raids := 0.0
	var xp := 0.0
	var town := 0.0
	var by_then := 0.0
	for s in res:
		raid_min += s.t_raid / 60.0
		deaths += s.deaths
		raids += s.raids
		xp += s.xp
		town += s.town_n
		by_then += s.s_side
	var ranks := 0
	for k in Skills.TREE:
		ranks += int(Skills.TREE[k].max)
	var xp_all := 0.0
	for lv in range(1, ranks):
		xp_all += Skills.xp_need(lv)
	AutoTest.log_msg("== %s: raid %.1f min on average, %.0f%% lost, %.0f%% in the town, %.0f xp per raid" % [pname, raid_min / raids, 100.0 * deaths / raids,
		100.0 * town / raids, xp / raids])
	_line("tunnel open", res, "town_t", "")
	if not main.is_empty():
		for chapter in [1, 2, 3, 7, 10]:
			var median := []
			for col in 6:
				var values := []
				for state in res:
					if state.checkpoints.has(chapter):
						values.append(state.checkpoints[chapter][col])
				if not values.is_empty():
					median.append(_pct(values,0.5))
			if not median.is_empty():
				AutoTest.log_msg(("   ch %d median: %.1f minutes, %d deployments, L%d, %d facility upgrades, %d deaths, %d side quests") % ([chapter]+median))
		_line("ending", res, "s_t", "s_raids")
		AutoTest.log_msg("   side quests done by then: %.1f of %d" % [by_then / res.size(), side.size()])
	_line("all %d quests" % (side.size() + main.size()), res, "q_t", "q_raids")
	_line("camp fully built", res, "b_t", "b_raids")
	AutoTest.log_msg("   skill tree full (%d ranks, %d xp): ~%d raids" % [ranks, xp_all, xp_all / (xp / raids)])
