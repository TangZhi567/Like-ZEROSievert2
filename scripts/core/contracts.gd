class_name Contracts
extends RefCounted
## The notice board at the gate (哨兵老周): three small jobs a day (five with the best radio) for money and warden reputation, forever. A job that has
## been taken stays until it is done or given up; the others change every morning.

const N := 3
const HUNTS := [
	{"kinds": ["hound"], "region": "forest", "n": [3, 6], "pay": 1500, "name": "猎犬", "why": ["昨晚又有一只摸到了营地边上。", "巡逻队说它们开始跟着人走了。"]},
	{"kinds": ["raider_a", "raider_b", "raider_c", "raider_elite"], "region": "forest", "n": [4, 8], "pay": 2100, "name": "掠夺者", "why": ["他们在公路上设卡收钱。", "有个收破烂的老人没能走到我们这儿。"]},
	{"kinds": ["raider_elite"], "region": "forest", "n": [1, 2], "pay": 7500, "name": "掠夺者头目", "why": ["少一个带头的，他们能乱上一个礼拜。"]},
	{"kinds": ["raider_sniper", "tower_sniper"], "region": "forest", "n": [1, 1], "pay": 11000, "name": "狙击手", "why": ["有人在高处盯着路口。今天走不了车。"]},
	{"kinds": ["deserter"], "region": "forest", "n": [2, 4], "pay": 4200, "name": "逃兵", "why": ["辐射区边上那几个戴面具的又往外挪了。"]},
	{"kinds": ["mutant"], "region": "town", "n": [6, 12], "pay": 1700, "name": "游荡者", "why": ["有一群顺着铁路往隧道这边走。", "白塔镇的路得有人清。"]},
	{"kinds": ["screamer"], "region": "town", "n": [1, 3], "pay": 5200, "name": "尖啸者", "why": ["隔着山都听得见。营地里的孩子睡不着。"]},
	{"kinds": ["tower_guard", "tower_officer"], "region": "town", "n": [2, 5], "pay": 4600, "name": "守备队", "why": ["他们往隧道口派了哨。"]},
	{"kinds": ["brute"], "region": "town", "n": [1, 1], "pay": 24000, "name": "巨怪", "why": ["它昨晚在闸门上撞了三下。"]},
]
const BRINGS := [["cloth", 4, 8, "forest"], ["gunpowder", 3, 6, "forest"], ["scrap", 6, 12, "forest"], ["battery", 2, 5, "forest"], ["gas_filter", 2, 4, "forest"],
	["hound_fang", 3, 6, "forest"], ["cigarettes", 4, 8, "forest"], ["waybill", 2, 4, "forest"], ["rad_sample", 1, 3, "forest"], ["radio_parts", 1, 2, "forest"],
	["tools", 1, 3, "forest"], ["old_watch", 1, 2, "forest"], ["chocolate", 3, 6, "town"], ["coffee", 2, 4, "town"], ["silver_fork", 2, 5, "town"],
	["mut_tissue", 3, 6, "town"], ["fuse", 2, 4, "town"], ["dog_tag", 2, 5, "town"], ["power_cell", 1, 2, "town"]]
const GIFTS := [["medkit", 1], ["grenade", 2], ["a_762x39", 60], ["a_12ga", 20], ["antirad", 1], ["signal_flare", 1], ["splint", 2], ["a_545x39", 60], ["a_762x54", 15]]


static func per_day() -> int:
	return N + (2 if Base.level("radio") >= 3 else 0)


## Replace every job nobody has taken. Called every new day.
static func roll(g: Node) -> void:
	var rng: RandomNumberGenerator = g.rng
	var keep: Array = []
	for c in g.contracts:
		if g.quest_active(c.id):
			keep.append(c)
	var names: Array = keep.map(func(c): return c.name)
	var tries := 0
	while keep.size() < per_day() and tries < 60:
		tries += 1
		var c := _make(g, rng)
		if c.is_empty() or c.name in names:
			continue
		g.contract_no += 1
		c["id"] = "c_%d" % g.contract_no
		names.append(c.name)
		keep.append(c)
	g.contracts = keep


static func _make(g: Node, rng: RandomNumberGenerator) -> Dictionary:
	var town: bool = g.flags.get("town", false)
	var c := {"giver": "guard", "items": [], "rep": 3, "req_rep": 0}
	var r := rng.randf()
	var pay := 0.0
	if r < 0.5:
		var h: Dictionary = HUNTS[rng.randi() % HUNTS.size()]
		if h.region == "town" and not town:
			return {}
		if "tower_guard" in h.kinds and g.flags.get("institute", false):
			h = h.merged({"region": "institute"}, true)
		c.merge({"type": "kill", "targets": h.kinds, "count": rng.randi_range(h.n[0], h.n[1]), "name": "悬赏：" + str(h.name), "region": h.region,
			"desc": h.why[rng.randi() % h.why.size()]})
		pay = 2500.0 + float(h.pay) * c.count
	elif r < 0.78:
		var b: Array = BRINGS[rng.randi() % BRINGS.size()]
		if b[3] == "town" and not town:
			return {}
		c.merge({"type": "fetch", "item": b[0], "count": rng.randi_range(b[1], b[2]), "name": "征集：" + Items.name_of(b[0]), "region": b[3],
			"desc": ["营地缺这个，有多少要多少。", "谁先带回来算谁的。", "价钱比老葛那儿高一点，别跟他说。"][rng.randi() % 3]})
		pay = 1500.0 + float(Items.get_def(b[0]).get("price", 500)) * c.count * 1.15
	elif r < 0.9:
		c.merge({"type": "haul", "count": rng.randi_range(6, 12 if not town else 20) * 2500, "name": "满载而归", "region": "",
			"desc": "营地要过冬。一趟带回来够分量的东西，我另外给你一份。"})
		c["goal"] = "一次行动带出价值 %d 以上的物资" % c.count
		pay = 3000.0 + c.count * 0.3
	else:
		c.merge({"type": "night", "count": rng.randi_range(1, 2), "name": "守夜人", "region": "",
			"desc": "天黑以后谁都不愿意出门。我得知道夜里外头是什么样。"})
		c["goal"] = "在夜里活着撤离"
		pay = 7000.0 * c.count
	c["money"] = int(pay / 100.0) * 100
	if rng.randf() < 0.45:
		c["items"] = [GIFTS[rng.randi() % GIFTS.size()]]
	if c.money >= 20000:
		c["rep"] = 5
	return c
