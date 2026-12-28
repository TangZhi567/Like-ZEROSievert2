class_name Story
extends RefCounted
## Where the player stands in the main line (Quests.MAIN), and what the maps have to contain for it.


## The story step the player is on: the first one not delivered yet ({} once the story is over).
static func step() -> Dictionary:
	for q in Quests.MAIN:
		if not q.id in Game.quests_done:
			return q
	return {}


static func index() -> int:
	for i in Quests.MAIN.size():
		if not Quests.MAIN[i].id in Game.quests_done:
			return i
	return Quests.MAIN.size()


## The step if it has been accepted, else {}.
static func active() -> Dictionary:
	var s := step()
	return s if not s.is_empty() and Game.quest_active(s.id) else {}


static func ending() -> String:
	return str(Game.flags.get("ending", ""))


## One line for the HUD: what to do next, wherever the player is.
static func line() -> String:
	var s := step()
	if s.is_empty():
		return ""
	if Game.quest_active(s.id):
		return "交给%s" % Quests.GIVERS[s.giver] if Game.quest_ready(s.id) else Game.quest_goal(s.id)
	if Game.rep_of(s.giver) < int(s.req_rep):
		return "%s还不放心你（声望 %d/%d）" % [Quests.GIVERS[s.giver], Game.rep_of(s.giver), int(s.req_rep)]
	return "去找%s谈谈" % Quests.GIVERS[s.giver]


## Recommend a job for the faction blocking the story. Prioritise immediate
## hand-ins, then work already underway or supplies already owned.
static func rep_job(main: Dictionary) -> Dictionary:
	if main.is_empty() or Game.quest_state(main.id) != "locked":
		return {}
	var gap := int(main.req_rep) - Game.rep_of(main.giver)
	var best := {}
	var top := -INF
	for q in Quests.LIST + Game.contracts:
		if Quests.rep_key(q.giver) != Quests.rep_key(main.giver) or int(q.rep) <= 0:
			continue
		var state := Game.quest_state(q.id)
		if not state in ["ready", "active", "open"]:
			continue
		var score := float(mini(int(q.rep), gap))
		if state == "ready":
			score += 1000.0
		if q.type == "fetch":
			var owned := Game.count_owned(q.item)
			score += 35.0 * minf(1.0, float(owned) / q.count)
			if owned >= q.count and Quests.parts(q) == 1:
				score += 500.0
		if state == "active":
			score += 20.0
		if Quests.region_of(q) == main.region:
			score += 5.0
		if score > top:
			best = q
			top = score
	return best


## Where the story leads in this region just now: names of POIs, "#x" places, "@x" exits (as in Quests). The opening chapter favours a shorter approach.
static func targets(region: String) -> Array:
	var s := active()
	if s.is_empty() or Quests.region_of(s) != region or Game.quest_ready(s.id):
		return []
	var i := Game.quest_part(s.id)
	if i == Quests.core(s):
		return [{"route_map": "货运站", "badger": "检查站", "clinic": "诊所", "breaker": "#substation", "crow": "#transmitter"}.get(s.place, "#" + str(s.place))]
	var seen: Array = Game.quest_entry(s.id).get("seen", [])
	return (Quests.part(s, i).get("at", []) as Array).filter(func(a): return a not in seen)


const KINDS := {"木屋": "cabin", "农场": "farm", "加油站": "gas", "检查站": "checkpoint", "货运站": "railyard", "中继站": "relay",
	"锯木厂": "sawmill", "哨站": "outpost", "废墟": "ruin", "营地": "camp", "铁皮棚": "shed", "林场新村": "village", "采石场": "quarry", "军需库": "armory", "瞭望塔": "firewatch", "@铁路隧道": "tunnel"}


## Forest places that the work in hand needs (MapGen kinds): the story first, then side work that has no choice of places.
static func must() -> Array:
	var out: Array = []
	var s := active()
	var list: Array = [] if s.is_empty() else [s.id]
	for q in Game.quests:
		if not q.id in list:
			list.append(q.id)
	for id in list:
		var d := Quests.get_def(id)
		if d.is_empty() or Quests.region_of(d) != "forest" or Game.quest_ready(id):
			continue
		for k in d.get("must", []):
			if not k in out:
				out.append(k)
		for i in range(Game.quest_part(id), Quests.parts(d)):
			var p := Quests.part(d, i)
			if p.is_empty() or (p.at as Array).size() > int(p.get("n", 1)):
				continue
			for a in p.at:
				if KINDS.has(a) and not KINDS[a] in out:
					out.append(KINDS[a])
	return out
