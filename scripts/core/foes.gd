class_name Foes
extends RefCounted
## What the game has to know about each kind of enemy, in one place.
## name: kill list; cause: "被…击杀" (default: name); team (Actor.team): 0 player + wardens, 1 raiders, 2 mutants and
## hounds, 3 troops of the institute (garrison, deserters); xp; loot: [table, min, max]; drops: always on the body.

const LIST := {
	"raider_a": {"name": "掠夺者", "team": 1, "xp": 45, "loot": ["raider", 1, 3]},
	"raider_b": {"name": "掠夺者", "team": 1, "xp": 45, "loot": ["raider", 1, 3]},
	"raider_c": {"name": "掠夺者", "team": 1, "xp": 45, "loot": ["raider", 1, 3]},
	"raider_elite": {"name": "头目", "cause": "掠夺者头目", "team": 1, "xp": 120, "loot": ["elite", 1, 3]},
	"raider_sniper": {"name": "狙击手", "team": 1, "xp": 110, "loot": ["elite", 1, 3]},
	"warden": {"name": "守林人", "team": 0, "xp": 45, "loot": ["raider", 1, 3]},
	"deserter": {"name": "逃兵", "cause": "研究所逃兵", "team": 3, "xp": 90, "loot": ["deserter", 1, 3]},
	"hound": {"name": "猎犬", "cause": "变异猎犬", "team": 2, "xp": 20, "loot": ["hound", 0, 2]},
	"mutant": {"name": "游荡者", "team": 2, "xp": 24, "loot": ["mutant", 0, 2]},
	"screamer": {"name": "尖啸者", "team": 2, "xp": 55, "loot": ["screamer", 1, 2]},
	"brute": {"name": "巨怪", "team": 2, "xp": 200, "loot": ["brute", 2, 4], "drops": [["brute_heart", 1]]},
	"tower_guard": {"name": "守备队员", "cause": "研究所守备队员", "team": 3, "xp": 80, "loot": ["tower", 1, 2]},
	"tower_officer": {"name": "守备队军官", "team": 3, "xp": 140, "loot": ["tower", 2, 3], "drops": [["dog_tag", 1]]},
	"tower_sniper": {"name": "守备队狙击手", "team": 3, "xp": 130, "loot": ["tower", 1, 3]},
	"boss_badger": {"name": "灰獾", "cause": "逃兵队长“灰獾”", "team": 3, "xp": 500, "loot": ["elite", 3, 4], "drops": [["gate_key", 1]]},
	"boss_crow": {"name": "白鸦", "cause": "指挥官“白鸦”", "team": 3, "xp": 900, "loot": ["vault", 3, 4], "drops": [["tower_core", 1]]},
}


static func of(kind: String) -> Dictionary:
	return LIST.get(kind, LIST.raider_a)


static func name_of(kind: String) -> String:
	return LIST[kind].name if LIST.has(kind) else "敌人"


static func is_beast(kind: String) -> bool:
	return int(of(kind).team) == 2
