class_name Skills
extends RefCounted
## Skill tree: three branches, nodes with ranks and prerequisites. Ranks live in Game.skills {id: rank}.
## Effects are read through the helpers below (each system asks for its own multiplier).

const BRANCHES := [
	{"id": "gun", "name": "射手", "col": Color8(226, 132, 58)},
	{"id": "surv", "name": "生存", "col": Color8(124, 214, 146)},
	{"id": "scav", "name": "拾荒", "col": Color8(120, 176, 226)},
]

## per node: branch, tier (row), lane (0/1 column inside the branch), max ranks, req [id, rank], short (2 chars),
## per (effect per rank, text with %d / %s)
const TREE := {
	"steady": {"name": "稳定射击", "short": "稳定", "branch": "gun", "tier": 0, "lane": 0, "max": 3, "req": [],
		"per": 10, "text": "后坐与枪口跳动 -%d%%"},
	"reload": {"name": "快速换弹", "short": "换弹", "branch": "gun", "tier": 1, "lane": 0, "max": 3, "req": ["steady", 1],
		"per": 10, "text": "换弹时间 -%d%%"},
	"breath": {"name": "屏息", "short": "屏息", "branch": "gun", "tier": 1, "lane": 1, "max": 2, "req": ["steady", 1],
		"per": 12, "text": "开镜散布 -%d%%"},
	"control": {"name": "连射控制", "short": "连射", "branch": "gun", "tier": 2, "lane": 1, "max": 2, "req": ["breath", 1],
		"per": 12, "text": "连射扩散 -%d%%"},
	"weakspot": {"name": "弱点打击", "short": "弱点", "branch": "gun", "tier": 3, "lane": 0, "max": 3, "req": ["control", 1],
		"per": 5, "text": "武器伤害 +%d%%"},
	"vitality": {"name": "强健体魄", "short": "体魄", "branch": "surv", "tier": 0, "lane": 0, "max": 3, "req": [],
		"per": 10, "text": "生命上限 +%d"},
	"endurance": {"name": "耐力", "short": "耐力", "branch": "surv", "tier": 0, "lane": 1, "max": 3, "req": [],
		"per": 15, "text": "体力上限 +%d，恢复更快"},
	"medic": {"name": "战地急救", "short": "急救", "branch": "surv", "tier": 1, "lane": 0, "max": 2, "req": ["vitality", 1],
		"per": 20, "text": "用药速度 +%d%%，治疗量 +%d%%"},
	"packmule": {"name": "负重训练", "short": "负重", "branch": "surv", "tier": 1, "lane": 1, "max": 3, "req": ["endurance", 1],
		"per": 4, "text": "负重上限 +%dkg"},
	"tough": {"name": "坚韧", "short": "坚韧", "branch": "surv", "tier": 2, "lane": 0, "max": 2, "req": ["vitality", 2],
		"per": 25, "text": "流血速度 -%d%%"},
	"iron": {"name": "铁胃", "short": "铁胃", "branch": "surv", "tier": 2, "lane": 1, "max": 2, "req": ["medic", 1],
		"per": 15, "text": "饥饿与口渴消耗 -%d%%"},
	"search": {"name": "快手", "short": "快手", "branch": "scav", "tier": 0, "lane": 0, "max": 3, "req": [],
		"per": 15, "text": "搜索速度 +%d%%"},
	"stealth": {"name": "潜行", "short": "潜行", "branch": "scav", "tier": 0, "lane": 1, "max": 3, "req": [],
		"per": 15, "text": "脚步与枪声传播 -%d%%"},
	"barter": {"name": "讨价还价", "short": "议价", "branch": "scav", "tier": 1, "lane": 0, "max": 3, "req": ["search", 1],
		"per": 5, "text": "出售价格 +%d%%，购买价格 -%d%%"},
	"perception": {"name": "鹰眼", "short": "鹰眼", "branch": "scav", "tier": 1, "lane": 1, "max": 2, "req": ["stealth", 1],
		"per": 8, "text": "视野距离 +%d%%"},
	"lucky": {"name": "拾荒者", "short": "拾荒", "branch": "scav", "tier": 2, "lane": 0, "max": 2, "req": ["search", 2],
		"per": 15, "text": "容器多出物品的几率 +%d%%"},
}


static func rank(id: String) -> int:
	return int(Game.skills.get(id, 0))


static func effect_text(id: String, r: int) -> String:
	var n: Dictionary = TREE[id]
	var v: int = int(n.per) * r
	var t: String = n.text
	if t.count("%d") == 2:
		return t % [v, v if id != "barter" else int(v * 0.8)]
	return t % v


static func can_learn(id: String) -> bool:
	var n: Dictionary = TREE[id]
	if Game.skill_points <= 0 or rank(id) >= int(n.max):
		return false
	return req_met(id)


static func req_met(id: String) -> bool:
	var req: Array = TREE[id].req
	return req.is_empty() or rank(req[0]) >= int(req[1])


static func learn(id: String) -> bool:
	if not can_learn(id):
		return false
	Game.skills[id] = rank(id) + 1
	Game.skill_points -= 1
	return true


static func spent() -> int:
	var t := 0
	for k in Game.skills:
		t += int(Game.skills[k])
	return t


# ------------------------------------------------------------------ effect helpers
static func weapon_mul() -> Dictionary:
	var st := 1.0 - 0.10 * rank("steady")
	return {"recoil": st, "kick": st, "reload": 1.0 - 0.10 * rank("reload"), "ads": 1.0 - 0.12 * rank("breath"),
		"bloom": 1.0 - 0.12 * rank("control"), "damage": 1.0 + 0.05 * rank("weakspot")}


static func max_hp() -> float:
	return 100.0 + 10.0 * rank("vitality") + Base.hp_bonus()


static func max_stamina() -> float:
	return 100.0 + 15.0 * rank("endurance") + Base.stamina_bonus()


static func stamina_regen_mul() -> float:
	return 1.0 + 0.1 * rank("endurance")


static func use_time_mul() -> float:
	return 1.0 / (1.0 + 0.2 * rank("medic"))


static func heal_mul() -> float:
	return 1.0 + 0.2 * rank("medic")


static func carry_limit() -> float:
	return 25.0 + 4.0 * rank("packmule")


static func bleed_mul() -> float:
	return 1.0 - 0.25 * rank("tough")


static func hunger_mul() -> float:
	return 1.0 - 0.15 * rank("iron")


static func search_mul() -> float:
	return 1.0 / (1.0 + 0.15 * rank("search"))


static func noise_mul() -> float:
	return 1.0 - 0.15 * rank("stealth")


static func sell_mul() -> float:
	return 1.0 + 0.05 * rank("barter")


static func buy_mul() -> float:
	return 1.0 - 0.04 * rank("barter")


static func sight_mul() -> float:
	return 1.0 + 0.08 * rank("perception")


static func extra_loot_chance() -> float:
	return 0.15 * rank("lucky")


# ------------------------------------------------------------------ xp
static func xp_need(level: int) -> int:
	return 250 + (level - 1) * 175
