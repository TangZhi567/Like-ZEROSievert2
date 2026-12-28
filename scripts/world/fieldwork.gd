extends RefCounted
## One instance per raid. Only completed disciplines bank on extraction.
const TRACKS := {
	"search": ["搜箱", 3, "搜索耗时 −20%"],
	"combat": ["击杀", 3, "装填耗时 −12%"],
	"scout": ["探访", 2, "耐力恢复 +15%"],
}
const MILESTONES := [[2, 4], [5, 6], [9, 8]]
var progress := {"search": 0, "combat": 0, "scout": 0}
var visited := {}
var settled := false


func active(key: String) -> bool:
	return progress[key] >= TRACKS[key][1]


func advance(key: String) -> bool:
	if settled or active(key):
		return false
	progress[key] += 1
	return active(key)


func visit(pois: Array, cell: Vector2i) -> bool:
	if settled or active("scout"):
		return false
	for poi in pois:
		if poi.rect.has_point(cell):
			if visited.has(poi.rect):
				return false
			visited[poi.rect] = true
			return advance("scout")
	return false


func earned() -> int:
	var total := 0
	for key in TRACKS:
		if active(key):
			total += 1
	return total


static func points(region: String) -> int:
	return int(Game.flags.get("field_" + region, 0))


static func goal(region: String) -> String:
	var n := points(region)
	for step in MILESTONES:
		if n < step[0]:
			return "%d/%d · %s +%d" % [n, step[0], "守林人" if region == "forest" else "研究所", step[1]]
	return "9/9 · 已精通"


func settle(region: String, success: bool) -> String:
	if settled:
		return ""
	settled = true
	if not success or earned() == 0:
		return ""
	var before := points(region)
	var after := mini(before + earned(), MILESTONES.back()[0])
	if after == before:
		return "已精通"
	Game.flags["field_" + region] = after
	var faction := "wardens" if region == "forest" else "institute"
	var bonus := 0
	for step in MILESTONES:
		if before < step[0] and after >= step[0]:
			bonus += step[1]
	Game.rep[faction] = int(Game.rep[faction]) + bonus
	var result := "+%d（%d/9）" % [after - before, after]
	if bonus > 0:
		result += " · %s声望 +%d" % ["守林人" if region == "forest" else "研究所", bonus]
	return result
