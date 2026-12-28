class_name World
extends RefCounted
## Day-to-day world state of the forest: threat level and the events that will happen in the next raid.
## Rolled in Game.next_day(); read by Raid (spawns) and by the radio intel in camp.

const EVENTS := {
	"airdrop": {"name": "空投", "w": 3, "intel": "无线电里有飞机在报坐标——今天会有物资空投。"},
	"reinforce": {"name": "掠夺者集结", "w": 3, "intel": "掠夺者在某个据点集结，带头的是个硬茬。",
		"town": "一伙掠夺者摸进了镇子，在某栋楼里扎了营，带头的是个硬茬。"},
	"hounds": {"name": "兽群迁徙", "w": 2, "intel": "猎犬群在林子里迁徙，注意开阔地。",
		"town": "游荡者成群地在街上走动，别走大路中间。"},
	"patrol": {"name": "巡逻队", "w": 3, "intel": "掠夺者的巡逻队在道路上来回游荡。", "town": "掠夺者的搜刮队在街上来回转。"},
	"wardens": {"name": "守林人巡逻", "w": 2, "intel": "守林人派了一队人进林子，他们会帮你。", "town": "守林人派了一队人进镇子，他们会帮你。"},
	"storm": {"name": "天气突变", "w": 2, "intel": "天气不稳定，行动中可能变天。"},
}
const THREAT_NAMES := ["", "平静", "紧张", "危险"]


static func roll(g: Node) -> void:
	var rng: RandomNumberGenerator = g.rng
	var w: Dictionary = g.world
	var threat := int(w.get("threat", 1))
	threat = clampi(threat + rng.randi_range(-1, 1), 1, 3)
	var pool: Array = EVENTS.keys()
	var events: Array = []
	var n := 1 if rng.randf() < 0.55 else 2
	for i in n:
		var total := 0
		for k in pool:
			total += int(EVENTS[k].w)
		var r := rng.randi() % total
		for k in pool:
			r -= int(EVENTS[k].w)
			if r < 0:
				events.append({"kind": k})
				pool.erase(k)
				break
	g.world = {"threat": threat, "events": events, "day": g.day}


static func has(kind: String) -> bool:
	for e in Game.world.get("events", []):
		if e.kind == kind:
			return true
	return false


static func threat() -> int:
	return int(Game.world.get("threat", 1))


static func enemy_mul() -> float:
	return [1.0, 0.85, 1.0, 1.25][threat()]


## Intel text for the deploy dialog (needs a radio).
static func intel_lines(region := "forest") -> Array:
	var out: Array = []
	var t := threat()
	var advice := ["敌情较少，适合补给和熟悉路线。", "敌情正常，按装备和任务取舍搜刮。", "敌人更密集，建议先完成目标再撤离。"]
	out.append("威胁等级：%s（%s）" % [THREAT_NAMES[t], advice[t - 1]])
	for e in Game.world.get("events", []):
		out.append(EVENTS[e.kind].get("town" if region == "institute" else region, EVENTS[e.kind].intel))
	return out
