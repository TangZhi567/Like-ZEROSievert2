class_name Base
extends RefCounted
## Camp building: facilities with levels, build costs, daily production and workbench recipes.
## Levels live in Game.base {facility_id: level}. Facilities stand on fixed plots in the camp (see MapGen.generate_hub).

## cell = top-left of the footprint, size = footprint in cells. levels[i] = level i+1:
## {money, mats [[id, n]], req {fac: level}, text}
const FAC := {
	"workbench": {"name": "工作台", "cell": Vector2i(19, 7), "size": Vector2i(3, 2),
		"desc": "制作物资，维修武器和身上穿的护甲。",
		"levels": [
			{"money": 2500, "mats": [["scrap", 4]], "req": {}, "text": "可制作弹药与医疗品"},
			{"money": 7000, "mats": [["scrap", 6], ["wires", 3], ["tools", 1]], "req": {"generator": 1},
				"text": "可制作轻型防弹衣、握把、制退器、枪托和弹匣"},
			{"money": 16000, "mats": [["wires", 4], ["battery", 2], ["tools", 2]], "req": {"generator": 2},
				"text": "可制作消音器、瞄具和步枪弹"},
			{"money": 34000, "mats": [["tools", 3], ["power_cell", 1], ["documents", 1]], "req": {"generator": 3},
				"text": "可制作防护服、插板背心和高级配件"},
		]},
	"generator": {"name": "发电机", "cell": Vector2i(28, 7), "size": Vector2i(2, 2),
		"desc": "给营地供电。很多设施需要电。",
		"levels": [
			{"money": 5000, "mats": [["scrap", 5], ["battery", 2]], "req": {}, "text": "营地通电，夜里亮灯"},
			{"money": 14000, "mats": [["wires", 5], ["battery", 3], ["tools", 1]], "req": {}, "text": "稳定供电，支持高级设施"},
			{"money": 28000, "mats": [["power_cell", 2], ["fuse", 2], ["wires", 4]], "req": {}, "text": "高能供电：每一项每日产出 +1"},
		]},
	"radio": {"name": "无线电台", "cell": Vector2i(24, 7), "size": Vector2i(2, 2),
		"desc": "收听林区里的消息。",
		"levels": [
			{"money": 6000, "mats": [["radio_parts", 1], ["wires", 2]], "req": {"generator": 1},
				"text": "出发前能收到今日情报（会发生什么事）"},
			{"money": 14000, "mats": [["radio_parts", 2], ["battery", 2]], "req": {"generator": 2},
				"text": "情报会标出事件地点，地图上显示所有地点"},
			{"money": 24000, "mats": [["radio_parts", 3], ["power_cell", 1]], "req": {"generator": 3},
				"text": "和外面的营地通上话：悬赏板每天多贴两张"},
		]},
	"medbay": {"name": "医疗站", "cell": Vector2i(18, 22), "size": Vector2i(3, 2),
		"desc": "简易的医疗帐篷。",
		"levels": [
			{"money": 4000, "mats": [["cloth", 3], ["scrap", 2]], "req": {}, "text": "每天产出 绷带×1，每天恢复 15 生命"},
			{"money": 9000, "mats": [["cloth", 4], ["battery", 1]], "req": {"generator": 1},
				"text": "每天产出 绷带×2、止痛片×1，每天恢复 30 生命"},
			{"money": 18000, "mats": [["radio_parts", 1], ["cloth", 4], ["tools", 1]], "req": {"generator": 2},
				"text": "每天还有一半几率产出 急救包，并降低 20 辐射"},
			{"money": 30000, "mats": [["microscope", 1], ["mut_gland", 1], ["med_records", 1]], "req": {"generator": 3},
				"text": "每天必出 急救包×1，恢复 60 生命；有时配出 白塔血清"},
		]},
	"water": {"name": "净水器", "cell": Vector2i(34, 17), "size": Vector2i(2, 2),
		"desc": "收集并过滤雨水。",
		"levels": [
			{"money": 2500, "mats": [["scrap", 3]], "req": {}, "text": "每天产出 瓶装水×1"},
			{"money": 6000, "mats": [["scrap", 3], ["gas_filter", 1]], "req": {}, "text": "每天产出 瓶装水×2"},
			{"money": 12000, "mats": [["gas_filter", 2], ["wires", 2]], "req": {"generator": 1}, "text": "每天产出 瓶装水×3"},
		]},
	"smokehouse": {"name": "熏肉架", "cell": Vector2i(38, 17), "size": Vector2i(2, 2),
		"desc": "熏制林子里打到的肉。",
		"levels": [
			{"money": 3000, "mats": [["scrap", 2], ["cloth", 1]], "req": {}, "text": "每天产出 肉罐头×1"},
			{"money": 7000, "mats": [["scrap", 4], ["tools", 1]], "req": {}, "text": "每天产出 肉罐头×1、压缩饼干×2"},
		]},
	"tent": {"name": "宿营帐篷", "cell": Vector2i(33, 22), "size": Vector2i(3, 2),
		"desc": "比睡在篝火边强多了。",
		"levels": [
			{"money": 2000, "mats": [["cloth", 3]], "req": {}, "text": "篝火休息的饱食、水分消耗减半"},
			{"money": 6000, "mats": [["cloth", 4], ["scrap", 2]], "req": {}, "text": "生命上限 +10"},
			{"money": 12000, "mats": [["cloth", 5], ["tools", 1]], "req": {"generator": 1}, "text": "生命上限 +20，体力上限 +20"},
		]},
	"storage": {"name": "仓库扩建", "cell": Vector2i(13, 7), "size": Vector2i(3, 1),
		"desc": "给仓库加几排货架。",
		"levels": [
			{"money": 10000, "mats": [["scrap", 6], ["tools", 1]], "req": {}, "text": "仓库扩大到 12×16"},
			{"money": 24000, "mats": [["scrap", 8], ["wires", 4], ["tools", 2]], "req": {}, "text": "仓库扩大到 14×18"},
		]},
}

const STASH_SIZES := [Vector2i(10, 14), Vector2i(12, 16), Vector2i(14, 18)]

## recipes: out [id, n], mats [[id, n]], bench level
const RECIPES := [
	{"out": ["a_9x18", 30], "mats": [["scrap", 1], ["gunpowder", 1]], "lv": 1},
	{"out": ["a_9x19", 30], "mats": [["scrap", 1], ["gunpowder", 1]], "lv": 1},
	{"out": ["a_762x39", 30], "mats": [["scrap", 2], ["gunpowder", 1]], "lv": 1},
	{"out": ["a_12ga", 10], "mats": [["scrap", 1], ["gunpowder", 1]], "lv": 1},
	{"out": ["bandage", 2], "mats": [["cloth", 1]], "lv": 1},
	{"out": ["splint", 1], "mats": [["scrap", 1], ["cloth", 1]], "lv": 1},
	{"out": ["a_11mm", 18], "mats": [["scrap", 1], ["gunpowder", 1]], "lv": 1},
	{"out": ["a_545x39", 30], "mats": [["scrap", 2], ["gunpowder", 1]], "lv": 2},
	{"out": ["vest_light", 1], "mats": [["scrap", 6], ["cloth", 4], ["tools", 1]], "lv": 2},
	{"out": ["grip_v", 1], "mats": [["scrap", 3], ["tools", 1]], "lv": 2},
	{"out": ["grip_a", 1], "mats": [["scrap", 3], ["tools", 1]], "lv": 2},
	{"out": ["muz_brake", 1], "mats": [["scrap", 4], ["wires", 1]], "lv": 2},
	{"out": ["muz_choke", 1], "mats": [["scrap", 3], ["wires", 1]], "lv": 2},
	{"out": ["stock_tac", 1], "mats": [["scrap", 4], ["cloth", 1], ["tools", 1]], "lv": 2},
	{"out": ["mag_pm12", 1], "mats": [["scrap", 2]], "lv": 2},
	{"out": ["mag_kr45", 1], "mats": [["scrap", 5], ["wires", 1]], "lv": 2},
	{"out": ["mag_tube", 1], "mats": [["scrap", 4], ["tools", 1]], "lv": 2},
	{"out": ["mag_bk71", 1], "mats": [["scrap", 5], ["tools", 1]], "lv": 2},
	{"out": ["mag_kr5_45", 1], "mats": [["scrap", 5], ["wires", 1]], "lv": 2},
	{"out": ["load_rv", 1], "mats": [["scrap", 2], ["wires", 1]], "lv": 2},
	{"out": ["a_762x54", 20], "mats": [["scrap", 2], ["gunpowder", 2]], "lv": 3},
	{"out": ["muz_sup9", 1], "mats": [["scrap", 4], ["wires", 2], ["gas_filter", 1]], "lv": 3},
	{"out": ["muz_sup762", 1], "mats": [["scrap", 6], ["wires", 2], ["gas_filter", 1]], "lv": 3},
	{"out": ["opt_rd", 1], "mats": [["battery", 1], ["radio_parts", 1], ["scrap", 2]], "lv": 3},
	{"out": ["medkit", 1], "mats": [["cloth", 2], ["painkiller", 1], ["bandage", 1]], "lv": 3},
	{"out": ["a_9x39", 20], "mats": [["scrap", 2], ["gunpowder", 2]], "lv": 3},
	{"out": ["muz_sup545", 1], "mats": [["scrap", 5], ["wires", 2], ["gas_filter", 1]], "lv": 3},
	{"out": ["grip_bi", 1], "mats": [["scrap", 5], ["tools", 1]], "lv": 3},
	{"out": ["antirad", 2], "mats": [["mut_tissue", 1], ["cloth", 1]], "lv": 3},
	{"out": ["serum", 1], "mats": [["mut_gland", 1], ["medkit", 1], ["antirad", 1]], "lv": 3},
	{"out": ["grenade", 2], "mats": [["gunpowder", 3], ["scrap", 2]], "lv": 3},
	{"out": ["suit_haz", 1], "mats": [["cloth", 6], ["gas_filter", 3], ["wires", 2]], "lv": 4},
	{"out": ["vest_plate", 1], "mats": [["vest_heavy", 1], ["scrap", 8], ["tools", 2]], "lv": 4},
	{"out": ["mag_dr20", 1], "mats": [["scrap", 5], ["tools", 1]], "lv": 4},
	{"out": ["mag_vk30", 1], "mats": [["scrap", 5], ["wires", 2]], "lv": 4},
	{"out": ["opt_6x", 1], "mats": [["opt_4x", 1], ["wires", 2], ["tools", 1]], "lv": 4},
]


static func level(id: String) -> int:
	return int(Game.base.get(id, 0))


static func max_level(id: String) -> int:
	return FAC[id].levels.size()


static func next_def(id: String) -> Dictionary:
	var lv := level(id)
	if lv >= max_level(id):
		return {}
	return FAC[id].levels[lv]


static func plan() -> String:
	var id := str(Game.flags.get("build_plan", ""))
	return id if FAC.has(id) and not next_def(id).is_empty() else ""


static func track(id: String) -> void:
	if FAC.has(id) and not next_def(id).is_empty():
		Game.flags["build_plan"] = id
	else:
		Game.flags.erase("build_plan")


static func recipe_plan() -> Dictionary:
	var item := str(Game.flags.get("recipe_plan", ""))
	if item != "":
		for recipe in RECIPES:
			if recipe.out[0] == item:
				return recipe
	return {}


static func material_note(item: String) -> String:
	var notes := []
	for mat in recipe_plan().get("mats", []):
		if mat[0] == item:
			notes.append("%s · %d/%d" % [Items.name_of(recipe_plan().out[0]), have(item), mat[1]])
	var id := plan()
	if id != "":
		for mat in next_def(id).mats:
			if mat[0] == item:
				notes.append("%s Lv%d · %d/%d" % [FAC[id].name, level(id) + 1, have(item), mat[1]])
	return " / ".join(notes)


static func label(id: String) -> String:
	var lv := level(id)
	if lv == 0:
		return "%s（未建造）" % FAC[id].name
	return "%s Lv%d" % [FAC[id].name, lv]


## Count of an item across stash + carried inventories.
static func have(item: String) -> int:
	var n := Game.stash.count(item)
	for inv in Game.carried_invs():
		n += inv.count(item)
	return n


static func take(item: String, n: int) -> void:
	n -= Game.stash.take(item, n)
	for inv in Game.carried_invs():
		if n > 0:
			n -= inv.take(item, n)


## [ok, reason]
static func can_build(id: String) -> Array:
	var nd := next_def(id)
	if nd.is_empty():
		return [false, "已经是最高等级"]
	for r in nd.req:
		if level(r) < int(nd.req[r]):
			return [false, "需要 %s Lv%d" % [FAC[r].name, int(nd.req[r])]]
	if Game.money < int(nd.money):
		return [false, "资金不足"]
	for m in nd.mats:
		if have(m[0]) < int(m[1]):
			return [false, "材料不足"]
	return [true, ""]


static func build(id: String) -> bool:
	if not can_build(id)[0]:
		return false
	var nd := next_def(id)
	Game.money -= int(nd.money)
	for m in nd.mats:
		take(m[0], int(m[1]))
	if plan() == id:
		track("")
	Game.base[id] = level(id) + 1
	if id == "storage":
		var sz: Vector2i = STASH_SIZES[level(id)]
		Game.stash.resize(sz.x, sz.y)
	return true


## Items produced by the camp for one day: [[id, n]]
static func daily_output(rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var w := level("water")
	if w > 0:
		out.append(["water", w])
	var s := level("smokehouse")
	if s >= 1:
		out.append(["canned_meat", 1])
	if s >= 2:
		out.append(["crackers", 2])
	var m := level("medbay")
	if m >= 1:
		out.append(["bandage", 1 if m == 1 else 2])
	if m >= 2:
		out.append(["painkiller", 1])
	if level("generator") >= 3:
		for o in out:
			o[1] += 1
	if m >= 4 or (m >= 3 and rng.randf() < 0.5):
		out.append(["medkit", 1])
	if m >= 4 and rng.randf() < 0.34:
		out.append(["serum", 1])
	return out


# ---------------------------------------------------------------- weapon repair (workbench)
## Highest condition the workbench can restore a weapon to.
static func repair_cap() -> float:
	return [0.0, 80.0, 95.0, 100.0][clampi(level("workbench"), 0, 3)]


static func weapons_owned() -> Array:
	var out := []
	for k in ["w0", "w1"]:
		var g: Dictionary = Game.gear[k]
		if not g.is_empty():
			out.append(g)
	for inv in [Game.stash] + Game.carried_invs():
		for it in inv.items:
			if Items.get_def(it.id).get("type", "") == "weapon":
				out.append(it)
	return out


static func repair_cost(it: Dictionary) -> int:
	var pts: float = max(0.0, repair_cap() - Items.cond_of(it))
	return int(ceil(pts * max(8.0, float(Items.get_def(it.id).get("price", 0)) / 450.0) / 10.0) * 10.0)


static func repair(it: Dictionary) -> bool:
	var cost := repair_cost(it)
	if cost <= 0 or Game.money < cost:
		return false
	Game.money -= cost
	if not it.has("data"):
		it["data"] = {}
	it.data["cond"] = repair_cap()
	return true


# Patches restore protection but do not raise the trader's appraisal.
static func patch_target() -> float:
	var it: Dictionary = Game.gear.armor
	if it.is_empty() or level("workbench") < 1:
		return 0.0
	var max_hp := float(Items.get_def(it.id).durability)
	var cap := floorf(max_hp * repair_cap() / 100.0)
	var current := float(it.data.get("durability", max_hp))
	return minf(cap, current + 20.0)


static func patch_armor() -> bool:
	var it: Dictionary = Game.gear.armor
	var target := patch_target()
	if it.is_empty() or target <= float(it.data.get("durability", INF)) or have("scrap") < 1 or have("cloth") < 1:
		return false
	take("scrap", 1)
	take("cloth", 1)
	it.data["appraisal"] = minf(float(it.data.get("appraisal", INF)), float(it.data.durability))
	it.data["durability"] = target
	return true


static func daily_heal() -> float:
	return [0.0, 15.0, 30.0, 30.0, 60.0][clampi(level("medbay"), 0, 4)]


static func hp_bonus() -> float:
	return [0.0, 0.0, 10.0, 20.0][clampi(level("tent"), 0, 3)]


static func stamina_bonus() -> float:
	return 20.0 if level("tent") >= 3 else 0.0


static func rest_cost_mul() -> float:
	return 0.5 if level("tent") >= 1 else 1.0


static func recipe_ok(r: Dictionary) -> bool:
	if level("workbench") < int(r.lv):
		return false
	for m in r.mats:
		if have(m[0]) < int(m[1]):
			return false
	return true


static func craft(r: Dictionary) -> bool:
	if not recipe_ok(r):
		return false
	# Consume and place on copies first. Spending components can free slots.
	var actual := [Game.stash] + Game.carried_invs()
	var staged: Array[Inventory] = []
	for inv in actual:
		staged.append(Inventory.from_dict(inv.to_dict()))
	for m in r.mats:
		var need := int(m[1])
		for inv in staged:
			need -= inv.take(m[0], need)
			if need == 0:
				break
		if need > 0:
			return false
	var left := int(r.out[1])
	for inv in staged:
		left = inv.add(r.out[0], left)
		if left == 0:
			break
	if left > 0:
		return false
	for i in actual.size():
		actual[i].items = staged[i].items
	if Game.flags.get("recipe_plan", "") == r.out[0]:
		Game.flags.erase("recipe_plan")
	for inv in actual:
		inv.changed.emit()
	return true
