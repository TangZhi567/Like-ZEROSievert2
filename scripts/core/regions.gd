class_name Regions
extends RefCounted
## The places a raid can go to. The forest is open from the start; the town is opened by the story (Story).

const LIST := {
	"forest": {"name": "第四林场", "title": "第 四 林 场", "sub": "南部林区", "minutes": 40,
		"desc": "第四林场：南部林区。哨站、木屋、锯木厂、农场、加油站，还有一座旧中继站。\n掠夺者盘踞在建筑里、沿路巡逻，变异猎犬在林中游荡。林中有几处辐射热点。\n~时限 40 分钟 · 4 个撤离点"},
	"town": {"name": "白塔镇", "title": "白 塔 镇", "sub": "隧道以北 · 疏散区", "minutes": 50,
		"desc": "白塔镇：隧道以北，研究所脚下的小镇，疏散后再没有人回来。初雪盖住了街道。\n留下来的人变成了别的东西：它们听声音找人。大街北头是研究所的岗哨，守备队还在。\n~时限 50 分钟 · 4 个撤离点 · 弹药和药品要带够"},
	"institute": {"name": "白塔研究所", "title": "白 塔 研 究 所", "sub": "镇北 · 封锁区", "minutes": 45,
		"desc": "白塔研究所：镇子北面的山坡上，围墙里是研究楼和发射塔，围墙外是宿舍、食堂和车队。\n守备队没有撤走。里面的门要门禁卡，也要电。\n~时限 45 分钟 · 4 个撤离点 · 穿防护服可以走围墙的缺口"},
}


static func info(region: String) -> Dictionary:
	return LIST.get(region, LIST.forest)


static func unlocked(region: String) -> bool:
	return region == "forest" or Game.flags.get(region, false)


## must: places the current story step needs on the map (MapGen POI kinds).
static func generate(region: String, seed_: int, must := []) -> MapData:
	if not ModelLib.off and LevelLoad.has(region):
		return LevelLoad.raid(region, seed_, must)
	match region:
		"town": return TownGen.new().generate_town(seed_)
		"institute": return TownGen.new().generate_institute(seed_)
	return MapGen.new().generate(seed_, must)
