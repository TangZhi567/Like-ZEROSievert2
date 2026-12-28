extends Node
## Item database. All names original.
## Common fields: name, type, w, h (grid cells), weight (kg), price, stack, icon, desc
## types: weapon, ammo, med, food, drink, valuable, armor, backpack, misc, key, mod
## mod: slot (optic/muzzle/grip/mag/stock), fits [weapon ids], fx {stat: multiplier | mag_add | scope}

var db := {}


func _ready() -> void:
	_weapons()
	_melee_weapons()
	_ammo()
	_consumables()
	_loot()
	_gear()
	_mods()


func get_def(id: String) -> Dictionary:
	return db.get(id, {})


## Both firearms and hand tools occupy weapon slots. Only firearms need ammunition.
func is_firearm(id: String) -> bool:
	var d := get_def(id)
	return d.get("type") == "weapon" and not d.get("melee", false) and d.get("caliber", "") != ""


func name_of(id: String) -> String:
	return db.get(id, {}).get("name", id)


func _add(id: String, d: Dictionary) -> void:
	d["id"] = id
	if not d.has("stack"):
		d["stack"] = 1
	if not d.has("icon"):
		d["icon"] = "icon_" + id
	db[id] = d


func _weapons() -> void:
	# interval = seconds between shots; spread/bloom in degrees; kick = camera px; recoil = gun rad kick
	_add("pm9", {"name": "PM-9 手枪", "type": "weapon", "w": 2, "h": 1, "weight": 0.8, "price": 4200,
		"caliber": "9x18", "mag": 8, "interval": 0.16, "damage": 22, "pellets": 1, "spread": 2.2, "bloom": 2.4,
		"bloom_max": 9.0, "bloom_decay": 14.0, "kick": 1.5, "recoil": 0.12, "speed": 620.0, "range": 360.0,
		"modes": ["semi"], "ricochet": 0.32, "reload": 1.4, "ads": 0.55, "snd": "shot_pistol", "fx": "pistol", "sprite": "gun_pm9", "pen": 1,
		"desc": "老式军用手枪，可靠但威力有限。"})
	_add("vsk", {"name": "VSK 冲锋枪", "type": "weapon", "w": 3, "h": 2, "weight": 2.6, "price": 14800,
		"caliber": "9x19", "mag": 30, "interval": 0.075, "damage": 20, "pellets": 1, "spread": 2.8, "bloom": 1.0,
		"bloom_max": 10.0, "bloom_decay": 12.0, "kick": 1.2, "recoil": 0.07, "speed": 680.0, "range": 400.0,
		"modes": ["auto", "semi"], "ricochet": 0.24, "reload": 2.0, "ads": 0.6, "snd": "shot_smg", "fx": "smg", "sprite": "gun_vsk", "pen": 1,
		"desc": "射速很高的折叠托冲锋枪，适合近距离。"})
	_add("kr7", {"name": "KR-7 突击步枪", "type": "weapon", "w": 4, "h": 2, "weight": 3.6, "price": 32000,
		"caliber": "762x39", "mag": 30, "interval": 0.1, "damage": 34, "pellets": 1, "spread": 1.6, "bloom": 1.5,
		"bloom_max": 9.0, "bloom_decay": 10.0, "kick": 2.4, "recoil": 0.1, "speed": 860.0, "range": 560.0,
		"modes": ["auto", "semi"], "ricochet": 0.18, "reload": 2.4, "ads": 0.45, "snd": "shot_rifle", "fx": "rifle", "sprite": "gun_kr7", "pen": 2,
		"desc": "皮实的木托突击步枪，荒野里最常见的武器。"})
	_add("toz12", {"name": "TK-12 霰弹枪", "type": "weapon", "w": 4, "h": 1, "weight": 3.2, "price": 16500,
		"caliber": "12ga", "mag": 5, "interval": 0.7, "damage": 14, "pellets": 8, "spread": 7.0, "bloom": 3.0,
		"bloom_max": 10.0, "bloom_decay": 8.0, "kick": 5.0, "recoil": 0.28, "speed": 560.0, "range": 260.0,
		"modes": ["semi"], "ricochet": 0.06, "reload": 0.55, "reload_single": true, "ads": 0.75, "snd": "shot_shotgun", "fx": "shotgun",
		"sprite": "gun_toz12", "pen": 1, "desc": "泵动霰弹枪，逐发装填。近距离一击致命。"})
	_add("mr3", {"name": "MR-3 栓动步枪", "type": "weapon", "w": 5, "h": 1, "weight": 4.4, "price": 41000,
		"caliber": "762x54", "mag": 5, "interval": 1.1, "damage": 88, "pellets": 1, "spread": 0.6, "bloom": 4.0,
		"bloom_max": 8.0, "bloom_decay": 6.0, "kick": 6.0, "recoil": 0.3, "speed": 1200.0, "range": 900.0,
		"modes": ["semi"], "ricochet": 0.10, "reload": 3.0, "ads": 0.2, "snd": "shot_sniper", "fx": "sniper", "sprite": "gun_mr3", "pen": 3,
		"scope": true, "desc": "带瞄准镜的栓动步枪。开镜后视野更远。"})
	# second batch. noise / flash: the gun's own (an integral suppressor); ai_burst: how long enemies hold the trigger
	_add("bk41", {"name": "BK-41 冲锋枪", "type": "weapon", "w": 3, "h": 2, "weight": 3.4, "price": 8600,
		"caliber": "9x18", "mag": 35, "interval": 0.105, "damage": 19, "pellets": 1, "spread": 3.4, "bloom": 1.1,
		"bloom_max": 10.0, "bloom_decay": 11.0, "kick": 1.4, "recoil": 0.07, "speed": 600.0, "range": 340.0,
		"modes": ["auto"], "ricochet": 0.26, "reload": 2.3, "ads": 0.62, "snd": "shot_smg", "fx": "smg", "sprite": "gun_bk41", "pen": 1,
		"desc": "老仓库里翻出来的木托冲锋枪。便宜、能压制，和 PM-9 用同一种子弹。"})
	_add("rv44", {"name": "RV-44 重型左轮", "type": "weapon", "w": 2, "h": 1, "weight": 1.4, "price": 19500,
		"caliber": "11mm", "mag": 6, "interval": 0.36, "damage": 58, "pellets": 1, "spread": 1.5, "bloom": 5.0,
		"bloom_max": 12.0, "bloom_decay": 12.0, "kick": 4.4, "recoil": 0.3, "speed": 780.0, "range": 430.0,
		"modes": ["semi"], "ricochet": 0.40, "reload": 0.5, "reload_single": true, "ads": 0.5, "snd": "shot_revolver", "fx": "revolver", "sprite": "gun_rv44",
		"pen": 2, "no_casing": true, "desc": "六发大口径。两枪放倒一个人，但装弹得一颗一颗来。"})
	_add("db12", {"name": "DB-12 短管双筒", "type": "weapon", "w": 3, "h": 1, "weight": 2.1, "price": 7800,
		"caliber": "12ga", "mag": 2, "interval": 0.2, "damage": 13, "pellets": 10, "spread": 10.5, "bloom": 3.0,
		"bloom_max": 8.0, "bloom_decay": 9.0, "kick": 6.5, "recoil": 0.34, "speed": 540.0, "range": 200.0,
		"modes": ["semi"], "ricochet": 0.06, "reload": 1.8, "ads": 0.85, "snd": "shot_shotgun", "fx": "shotgun", "sprite": "gun_db12", "pen": 1,
		"no_casing": true, "desc": "锯短的双管猎枪。两发连着打，屋子里没有比它更凶的东西。"})
	_add("kr5", {"name": "KR-5 卡宾枪", "type": "weapon", "w": 3, "h": 2, "weight": 3.0, "price": 44000,
		"caliber": "545x39", "mag": 30, "interval": 0.082, "damage": 28, "pellets": 1, "spread": 1.5, "bloom": 0.95,
		"bloom_max": 7.5, "bloom_decay": 12.0, "kick": 1.6, "recoil": 0.065, "speed": 940.0, "range": 520.0,
		"modes": ["auto", "semi"], "ricochet": 0.20, "reload": 2.1, "ads": 0.45, "snd": "shot_carbine", "fx": "rifle", "sprite": "gun_kr5", "pen": 2,
		"desc": "白塔守备队的制式卡宾枪。小口径、后坐轻，连射也压得住。"})
	_add("dr10", {"name": "DR-10 精确步枪", "type": "weapon", "w": 5, "h": 1, "weight": 4.3, "price": 69000,
		"caliber": "762x54", "mag": 10, "interval": 0.24, "damage": 60, "pellets": 1, "spread": 0.8, "bloom": 3.4,
		"bloom_max": 9.0, "bloom_decay": 9.0, "kick": 4.4, "recoil": 0.2, "speed": 1120.0, "range": 840.0,
		"modes": ["semi"], "ricochet": 0.12, "reload": 2.7, "ads": 0.3, "snd": "shot_dmr", "fx": "sniper", "sprite": "gun_dr10", "pen": 3,
		"desc": "半自动精确步枪。装上瞄具，远处的人还没听见枪声就倒了。"})
	_add("vk9", {"name": "VK-9 微声步枪", "type": "weapon", "w": 4, "h": 2, "weight": 2.9, "price": 78000,
		"caliber": "9x39", "mag": 20, "interval": 0.11, "damage": 44, "pellets": 1, "spread": 1.7, "bloom": 1.4,
		"bloom_max": 8.0, "bloom_decay": 11.0, "kick": 1.8, "recoil": 0.08, "speed": 580.0, "range": 420.0,
		"modes": ["auto", "semi"], "ricochet": 0.20, "reload": 2.4, "ads": 0.5, "snd": "shot_sub", "fx": "smg", "sprite": "gun_vk9", "pen": 3,
		"noise": 0.32, "flash": 0.1, "desc": "枪管整个藏在消音器里的无托步枪，打的是重型亚音速弹。几乎没有枪声。"})
	_add("rl75", {"name": "RL-75 轻机枪", "type": "weapon", "w": 5, "h": 2, "weight": 6.8, "price": 86000,
		"caliber": "762x39", "mag": 75, "interval": 0.092, "damage": 35, "pellets": 1, "spread": 2.2, "bloom": 0.85,
		"bloom_max": 9.0, "bloom_decay": 9.0, "kick": 2.1, "recoil": 0.085, "speed": 860.0, "range": 600.0,
		"modes": ["auto"], "ricochet": 0.14, "reload": 4.6, "ads": 0.5, "snd": "shot_lmg", "fx": "lmg", "sprite": "gun_rl75", "pen": 2,
		"ai_burst": [6, 14], "desc": "75 发弹鼓。沉，换弹慢，但没人敢在它响的时候抬头。"})


## Hand-held tools are weapons too.  They deliberately keep the weapon type so they can
## occupy either weapon slot, while their melee fields are consumed by Player.melee().
## `damage` and `interval` are present for old inventory and comparison code.  A melee
## weapon never uses a magazine or ammunition reserve.
func _melee_weapons() -> void:
	_add("knife", {"name": "野外直刀", "type": "weapon", "w": 2, "h": 1, "weight": 0.7, "price": 2600,
		"mag": 0, "interval": 0.42, "damage": 42, "pellets": 1, "range": 28.0,
		"melee": true, "melee_damage": 42.0, "melee_reach": 34.0, "melee_cd": 0.42,
		"melee_stamina": 10.0, "melee_noise": 42.0, "melee_pen": 1, "melee_knock": 110.0, "melee_arc": 1.35,
		"melee_wear": 1.0, "melee_takedown": true, "door_damage": 7.0,
		"sprite": "melee_knife", "desc": "短而快的直刀。背后接近时可以无声放倒普通人，弹药耗尽时也能保命。"})
	_add("crowbar", {"name": "撬棍", "type": "weapon", "w": 3, "h": 1, "weight": 2.4, "price": 1800,
		"mag": 0, "interval": 0.68, "damage": 58, "pellets": 1, "range": 32.0,
		"melee": true, "melee_damage": 58.0, "melee_reach": 32.0, "melee_cd": 0.68,
		"melee_stamina": 16.0, "melee_noise": 96.0, "melee_pen": 2, "melee_knock": 175.0,
		"melee_wear": 0.65, "melee_takedown": true, "door_damage": 26.0,
		"sprite": "melee_crowbar", "desc": "结实的撬棍。破门和对付有护甲的敌人更合适，挥动声比较大。"})
	_add("hatchet", {"name": "短柄斧", "type": "weapon", "w": 2, "h": 2, "weight": 2.2, "price": 3200,
		"mag": 0, "interval": 0.82, "damage": 72, "pellets": 1, "range": 30.0,
		"melee": true, "melee_damage": 72.0, "melee_reach": 30.0, "melee_cd": 0.82,
		"melee_stamina": 21.0, "melee_noise": 132.0, "melee_pen": 3, "melee_knock": 220.0,
		"melee_wear": 1.35, "melee_takedown": true, "door_damage": 34.0,
		"sprite": "melee_hatchet", "desc": "沉重的短柄斧。伤害、破甲和破门能力强，但很吵，也更费体力。"})
	_add("shovel", {"name": "工兵铲", "type": "weapon", "w": 3, "h": 1, "weight": 3.0, "price": 2200,
		"mag": 0, "interval": 0.88, "damage": 48, "pellets": 1, "range": 38.0,
		"melee": true, "melee_damage": 48.0, "melee_reach": 38.0, "melee_cd": 0.88,
		"melee_stamina": 18.0, "melee_noise": 82.0, "melee_pen": 1, "melee_knock": 240.0,
		"melee_wear": 0.8, "melee_takedown": true, "door_damage": 19.0,
		"sprite": "melee_shovel", "desc": "有更长攻击距离的工兵铲，击退明显，适合在弹药耗尽时拉开一点距离。"})


func _ammo() -> void:
	_add("a_9x18", {"name": "9×18 手枪弹", "type": "ammo", "w": 1, "h": 1, "weight": 0.01, "price": 40, "stack": 60, "caliber": "9x18"})
	_add("a_9x19", {"name": "9×19 手枪弹", "type": "ammo", "w": 1, "h": 1, "weight": 0.012, "price": 60, "stack": 60, "caliber": "9x19"})
	_add("a_762x39", {"name": "7.62×39 FMJ", "type": "ammo", "w": 1, "h": 1, "weight": 0.016, "price": 120, "stack": 60, "caliber": "762x39"})
	_add("a_12ga", {"name": "12号 鹿弹", "type": "ammo", "w": 1, "h": 1, "weight": 0.04, "price": 90, "stack": 20, "caliber": "12ga"})
	_add("a_762x54", {"name": "7.62×54R", "type": "ammo", "w": 1, "h": 1, "weight": 0.022, "price": 260, "stack": 40, "caliber": "762x54"})
	_add("a_11mm", {"name": "11mm 左轮弹", "type": "ammo", "w": 1, "h": 1, "weight": 0.022, "price": 130, "stack": 30, "caliber": "11mm"})
	_add("a_545x39", {"name": "5.45×39 钢芯", "type": "ammo", "w": 1, "h": 1, "weight": 0.011, "price": 110, "stack": 60, "caliber": "545x39"})
	_add("a_9x39", {"name": "9×39 亚音速弹", "type": "ammo", "w": 1, "h": 1, "weight": 0.023, "price": 230, "stack": 40, "caliber": "9x39"})


func _consumables() -> void:
	_add("bandage", {"name": "绷带", "type": "med", "w": 1, "h": 1, "weight": 0.05, "price": 600, "stack": 4,
		"use_time": 2.0, "heal": 0, "cures": ["bleed"], "desc": "止住流血。"})
	_add("medkit", {"name": "急救包", "type": "med", "w": 2, "h": 1, "weight": 0.4, "price": 4800, "stack": 1,
		"use_time": 4.0, "heal": 60, "uses": 3, "cures": ["bleed"], "desc": "恢复生命并止血，可用 3 次。"})
	_add("splint", {"name": "夹板", "type": "med", "w": 1, "h": 2, "weight": 0.2, "price": 1800, "stack": 1,
		"use_time": 4.0, "heal": 0, "cures": ["fracture"], "desc": "固定骨折。"})
	_add("antirad", {"name": "抗辐射针", "type": "med", "w": 1, "h": 1, "weight": 0.05, "price": 3200, "stack": 1,
		"use_time": 2.0, "heal": 0, "rad": -60, "desc": "大幅降低体内辐射。"})
	_add("painkiller", {"name": "止痛片", "type": "med", "w": 1, "h": 1, "weight": 0.05, "price": 1400, "stack": 4,
		"use_time": 1.5, "heal": 10, "desc": "少量回复生命。"})
	_add("canned_meat", {"name": "肉罐头", "type": "food", "w": 1, "h": 1, "weight": 0.35, "price": 900, "stack": 1,
		"use_time": 3.0, "food": 45, "water": -5, "desc": "油腻但顶饱。"})
	_add("crackers", {"name": "压缩饼干", "type": "food", "w": 1, "h": 1, "weight": 0.2, "price": 500, "stack": 2,
		"use_time": 2.5, "food": 25, "water": -8, "desc": ""})
	_add("water", {"name": "瓶装水", "type": "drink", "w": 1, "h": 2, "weight": 0.6, "price": 700, "stack": 1,
		"use_time": 2.5, "water": 50, "desc": "干净的水，荒野里的硬通货。"})
	_add("kvass", {"name": "格瓦斯", "type": "drink", "w": 1, "h": 2, "weight": 0.5, "price": 800, "stack": 1,
		"use_time": 2.5, "water": 30, "food": 8, "desc": ""})
	_add("chocolate", {"name": "巧克力", "type": "food", "w": 1, "h": 1, "weight": 0.1, "price": 1100, "stack": 3,
		"use_time": 1.5, "food": 20, "desc": "镇上商店里剩下的。包装上的日期早就过了，味道还行。"})
	_add("coffee", {"name": "速溶咖啡", "type": "drink", "w": 1, "h": 1, "weight": 0.2, "price": 1700, "stack": 2,
		"use_time": 2.0, "water": 10, "food": 4, "desc": "干吃也提神。营地里的人见了它比见了钱还高兴。"})
	_add("serum", {"name": "白塔血清", "type": "med", "w": 1, "h": 1, "weight": 0.05, "price": 14000, "stack": 1,
		"use_time": 1.8, "heal": 45, "rad": -60, "cures": ["bleed", "fracture"], "desc": "研究所给守备队配的针剂。什么都治，没人说得清里面是什么。"})


func _loot() -> void:
	_add("scrap", {"name": "废金属", "type": "valuable", "w": 1, "h": 1, "weight": 0.5, "price": 350, "stack": 5})
	_add("wires", {"name": "铜线", "type": "valuable", "w": 1, "h": 1, "weight": 0.2, "price": 900, "stack": 5})
	_add("battery", {"name": "电池", "type": "valuable", "w": 1, "h": 1, "weight": 0.1, "price": 1500, "stack": 3})
	_add("radio_parts", {"name": "电台零件", "type": "valuable", "w": 2, "h": 1, "weight": 0.6, "price": 4200})
	_add("gold_chain", {"name": "金链子", "type": "valuable", "w": 1, "h": 1, "weight": 0.05, "price": 8800})
	_add("old_watch", {"name": "旧怀表", "type": "valuable", "w": 1, "h": 1, "weight": 0.1, "price": 5600})
	_add("rad_sample", {"name": "辐射土样", "type": "valuable", "w": 1, "h": 1, "weight": 0.3, "price": 3600, "stack": 3,
		"desc": "密封罐里的泥土在发微光。研究所会出好价钱。"})
	_add("grenade", {"name": "F-1 手雷", "type": "throwable", "w": 1, "h": 1, "weight": 0.6, "price": 3500, "stack": 1,
		"desc": "拉环、松手、数三秒。"})
	_add("signal_flare", {"name": "信号棒", "type": "flare", "w": 1, "h": 1, "weight": 0.3, "price": 6000, "stack": 1,
		"use_time": 1.5, "desc": "在林子里点燃，守林人会开卡车来接你。红烟也会把别人引过来。"})
	_add("vodka", {"name": "伏特加", "type": "drink", "w": 1, "h": 2, "weight": 0.7, "price": 2400, "stack": 1,
		"use_time": 2.0, "water": 5, "rad": -15, "desc": "老兵说喝一口能排辐射。多少有点用。"})
	_add("cigarettes", {"name": "香烟", "type": "valuable", "w": 1, "h": 1, "weight": 0.05, "price": 1200, "stack": 5})
	_add("gas_filter", {"name": "防毒滤罐", "type": "valuable", "w": 1, "h": 1, "weight": 0.3, "price": 2600})
	_add("waybill", {"name": "铁路运单", "type": "valuable", "w": 1, "h": 1, "weight": 0.05, "price": 2400, "stack": 5,
		"desc": "盖着旧铁路局红章的货运单据。商人在收。"})
	_add("documents", {"name": "研究所文件", "type": "valuable", "w": 2, "h": 1, "weight": 0.2, "price": 12000,
		"desc": "白塔研究所的实验记录。"})
	_add("gunpowder", {"name": "火药", "type": "valuable", "w": 1, "h": 1, "weight": 0.3, "price": 900, "stack": 5,
		"desc": "受潮不多。在工作台能复装子弹。"})
	_add("cloth", {"name": "布料", "type": "valuable", "w": 1, "h": 1, "weight": 0.15, "price": 400, "stack": 5,
		"desc": "做绷带、帐篷都用得上。"})
	_add("tools", {"name": "工具", "type": "valuable", "w": 2, "h": 1, "weight": 1.2, "price": 3500,
		"desc": "一套扳手和锉刀。营地建设和制作配件需要。"})
	_add("relay_module", {"name": "中继模块", "type": "valuable", "w": 1, "h": 1, "weight": 0.4, "price": 6000,
		"desc": "中继站机柜里拆下来的信号模块。研究所一直在找这个。"})
	_add("drop_manifest", {"name": "空投货单", "type": "valuable", "w": 1, "h": 1, "weight": 0.05, "price": 2500,
		"desc": "钉在空投箱上的货单，盖着看不懂的印章。"})
	_add("hound_fang", {"name": "猎犬獠牙", "type": "valuable", "w": 1, "h": 1, "weight": 0.1, "price": 1600, "stack": 5,
		"desc": "变异猎犬的牙，研究员愿意收。"})
	# --- White Tower town
	_add("silver_fork", {"name": "银餐具", "type": "valuable", "w": 1, "h": 1, "weight": 0.1, "price": 3200, "stack": 3,
		"desc": "撤离那天没来得及收走的餐具。"})
	_add("icon_frame", {"name": "鎏金肖像", "type": "valuable", "w": 2, "h": 2, "weight": 1.8, "price": 18500,
		"desc": "画框比画值钱。占地方。"})
	_add("microscope", {"name": "显微镜", "type": "valuable", "w": 2, "h": 2, "weight": 2.6, "price": 15500,
		"desc": "诊所和实验室里才有的精密仪器。"})
	_add("med_records", {"name": "病历档案", "type": "valuable", "w": 2, "h": 1, "weight": 0.3, "price": 4200,
		"desc": "白塔镇诊所的病历。最后几页全是同一天写的。"})
	_add("fuse", {"name": "高压熔断器", "type": "valuable", "w": 1, "h": 1, "weight": 0.4, "price": 3000, "stack": 3,
		"desc": "变电站用的陶瓷熔断器。"})
	_add("power_cell", {"name": "高能电池组", "type": "valuable", "w": 1, "h": 2, "weight": 1.6, "price": 9800,
		"desc": "研究所设备用的电池组，沉甸甸的，还有电。"})
	_add("dog_tag", {"name": "守备队身份牌", "type": "valuable", "w": 1, "h": 1, "weight": 0.02, "price": 2400, "stack": 5,
		"desc": "白塔守备队的钢牌，背面刻着编号。"})
	_add("mut_tissue", {"name": "变异组织", "type": "valuable", "w": 1, "h": 1, "weight": 0.2, "price": 2600, "stack": 5,
		"desc": "密封罐里的组织样本还在轻轻抽动。"})
	_add("mut_gland", {"name": "尖啸腺体", "type": "valuable", "w": 1, "h": 1, "weight": 0.2, "price": 7200, "stack": 3,
		"desc": "尖啸者喉咙里长出来的东西。林博士说这不是疾病，是改造。"})
	_add("brute_heart", {"name": "巨怪心脏", "type": "valuable", "w": 2, "h": 2, "weight": 3.2, "price": 32000,
		"desc": "有人头那么大，离体之后还跳了十几分钟。"})
	_add("route_map", {"name": "铁路调度图", "type": "valuable", "w": 2, "h": 1, "weight": 0.1, "price": 1500,
		"desc": "标着通往白塔镇的支线和隧道。"})
	_add("lab_data", {"name": "加密硬盘", "type": "valuable", "w": 1, "h": 1, "weight": 0.3, "price": 9000,
		"desc": "从研究所服务器上拆下来的硬盘。"})
	_add("tower_core", {"name": "发射机主板", "type": "valuable", "w": 2, "h": 1, "weight": 0.8, "price": 16000,
		"desc": "白塔发射机的主控板。指挥官一直带在身上。"})


func _gear() -> void:
	_add("vest_light", {"name": "轻型防弹衣", "type": "armor", "w": 3, "h": 3, "weight": 4.0, "price": 18000,
		"armor": 2, "reduce": 0.30, "durability": 60, "desc": "挡得住手枪弹。"})
	_add("vest_heavy", {"name": "重型防弹衣", "type": "armor", "w": 3, "h": 3, "weight": 9.0, "price": 52000,
		"armor": 3, "reduce": 0.5, "durability": 110, "desc": "沉重，但能挡步枪弹。"})
	_add("bag_small", {"name": "小背包", "type": "backpack", "w": 3, "h": 3, "weight": 0.8, "price": 6000, "grid": [5, 4]})
	_add("bag_large", {"name": "登山背包", "type": "backpack", "w": 4, "h": 4, "weight": 1.6, "price": 22000, "grid": [6, 6]})
	_add("key_sawmill", {"name": "锯木厂钥匙", "type": "key", "w": 1, "h": 1, "weight": 0.02, "price": 7000,
		"desc": "能打开锯木厂办公室的保险柜。"})
	_add("key_tunnel", {"name": "隧道钥匙", "type": "key", "w": 1, "h": 1, "weight": 0.02, "price": 6000,
		"desc": "旧铁路隧道检修门的钥匙。有它就能从隧道撤离——门开了，钥匙也就留在锁上了。"})
	_add("gate_key", {"name": "隧道闸门钥匙", "type": "key", "w": 1, "h": 1, "weight": 0.1, "price": 5600,
		"desc": "红牌子上写着“白塔镇方向”。逃兵队长把它挂在脖子上。"})
	_add("town_key", {"name": "镇公所钥匙", "type": "key", "w": 1, "h": 1, "weight": 0.02, "price": 9500,
		"desc": "能打开白塔镇镇公所的保险柜。"})
	_add("lab_card", {"name": "研究所门禁卡", "type": "key", "w": 1, "h": 1, "weight": 0.01, "price": 14000,
		"desc": "打开研究所大门只要亮一下；楼里的内门（机房、样本库）刷一次就会把卡吞掉。"})
	_add("suit_haz", {"name": "白塔防护服", "type": "armor", "w": 3, "h": 3, "weight": 5.0, "price": 38000,
		"armor": 1, "reduce": 0.18, "durability": 60, "rad_mul": 0.25, "desc": "挡不住多少子弹，但能挡掉四分之三的辐射。"})
	_add("vest_plate", {"name": "陶瓷插板背心", "type": "armor", "w": 3, "h": 3, "weight": 6.4, "price": 98000,
		"armor": 3, "reduce": 0.52, "durability": 150, "desc": "守备队军官的装备。比重型防弹衣轻，也更耐打。"})


## "Treasure": valuables / keys worth 5600+, attachments worth 7500+, the big backpack. Weapons and armour
## are left out - every raider corpse carries them. A find chimes and the item gets a gold corner.
func is_rare(id: String) -> bool:
	var d := get_def(id)
	var t: String = d.get("type", "")
	var pr := int(d.get("price", 0))
	return ((t == "valuable" or t == "key") and pr >= 5600) or (t == "mod" and pr >= 7500) or id == "bag_large"


func _mod(id: String, name_: String, slot: String, fits: Array, fx: Dictionary, price: int, w: int, h: int, weight: float, desc := "") -> void:
	_add(id, {"name": name_, "type": "mod", "slot": slot, "fits": fits, "fx": fx, "price": price, "w": w, "h": h,
		"weight": weight, "desc": desc})


func _mods() -> void:
	_mod("opt_rd", "RD-1 红点镜", "optic", ["vsk", "kr7", "toz12", "kr5", "dr10", "vk9", "rl75"], {"ads": 0.8, "spread": 0.92}, 6500, 1, 1, 0.2,
		"开镜更稳，中近距离好用。")
	_mod("opt_4x", "PO-4 四倍镜", "optic", ["vsk", "kr7", "kr5", "dr10", "vk9", "rl75"], {"scope": true, "ads": 0.65}, 16000, 2, 1, 0.45,
		"开镜后能看得更远。")
	_mod("muz_sup9", "PBS-9 消音器", "muzzle", ["pm9", "vsk", "bk41"], {"noise": 0.4, "flash": 0.25, "damage": 0.93, "range": 0.9}, 9000, 2, 1, 0.3,
		"9毫米消音器。枪声小得多，敌人很难循声找来。")
	_mod("muz_sup762", "PBS-7 消音器", "muzzle", ["kr7", "mr3", "dr10", "rl75"], {"noise": 0.45, "flash": 0.25, "damage": 0.94, "range": 0.92}, 14000, 2, 1, 0.45,
		"7.62毫米消音器。")
	_mod("muz_brake", "DT-2 制退器", "muzzle", ["vsk", "kr7", "mr3", "bk41", "kr5", "dr10", "rl75"], {"recoil": 0.72, "kick": 0.8, "noise": 1.15, "flash": 1.3}, 5200, 1, 1, 0.15,
		"大幅降低后坐，但枪声更响。")
	_mod("muz_choke", "收束器", "muzzle", ["toz12", "db12"], {"spread": 0.7, "range": 1.15}, 4800, 1, 1, 0.1, "霰弹更集中。")
	_mod("grip_v", "垂直握把", "grip", ["vsk", "kr7", "kr5", "vk9"], {"bloom": 0.75, "recoil": 0.88}, 3800, 1, 1, 0.12, "连射更好控制。")
	_mod("grip_a", "斜角握把", "grip", ["vsk", "kr7", "kr5", "vk9"], {"ads": 0.88, "kick": 0.88}, 3400, 1, 1, 0.1, "抬枪更顺手。")
	_mod("mag_kr45", "45发弹匣", "mag", ["kr7"], {"mag_add": 15, "reload": 1.12}, 7500, 1, 2, 0.5, "KR-7 用的加长弹匣。")
	_mod("mag_vsk50", "50发弹鼓", "mag", ["vsk"], {"mag_add": 20, "reload": 1.3}, 9000, 1, 1, 0.7, "VSK 用的弹鼓，换弹慢。")
	_mod("mag_pm12", "12发加长弹匣", "mag", ["pm9"], {"mag_add": 4}, 2400, 1, 1, 0.08, "PM-9 用的加长弹匣。")
	_mod("mag_tube", "延长弹仓", "mag", ["toz12"], {"mag_add": 3}, 5000, 2, 1, 0.3, "TK-12 多装三发。")
	_mod("mag_mr10", "10发弹匣", "mag", ["mr3"], {"mag_add": 5, "reload": 1.1}, 8000, 1, 1, 0.25, "MR-3 用的大容量弹匣。")
	_mod("stock_tac", "战术枪托", "stock", ["vsk", "kr7", "kr5"], {"kick": 0.75, "recoil": 0.85, "bloom_decay": 1.2}, 6000, 2, 1, 0.4,
		"可调节枪托，压枪更轻松。")
	_mod("opt_6x", "PO-6 六倍镜", "optic", ["kr7", "kr5", "dr10", "vk9", "rl75"], {"scope": true, "ads": 0.5, "spread": 0.92}, 27000, 2, 1, 0.6,
		"看得更远，开镜更准。")
	_mod("muz_sup545", "PBS-5 消音器", "muzzle", ["kr5"], {"noise": 0.42, "flash": 0.2, "damage": 0.95, "range": 0.93}, 13500, 2, 1, 0.4,
		"5.45毫米消音器，KR-5 用。")
	_mod("grip_bi", "两脚架", "grip", ["dr10", "rl75"], {"recoil": 0.68, "bloom": 0.7, "ads": 0.85}, 7200, 1, 1, 0.5, "压住枪身，连射不再乱飘。")
	_mod("mag_kr5_45", "45发弹匣（5.45）", "mag", ["kr5"], {"mag_add": 15, "reload": 1.1}, 8200, 1, 2, 0.4, "KR-5 用的加长弹匣。")
	_mod("mag_bk71", "71发弹鼓", "mag", ["bk41"], {"mag_add": 36, "reload": 1.35}, 6800, 1, 1, 0.9, "BK-41 用的弹鼓。哒哒哒哒哒。")
	_mod("mag_dr20", "20发弹匣", "mag", ["dr10"], {"mag_add": 10, "reload": 1.12}, 12500, 1, 1, 0.35, "DR-10 用的大容量弹匣。")
	_mod("mag_vk30", "30发弹匣", "mag", ["vk9"], {"mag_add": 10, "reload": 1.08}, 11000, 1, 1, 0.3, "VK-9 用的加长弹匣。")
	_mod("load_rv", "快速装弹器", "mag", ["rv44"], {"reload": 0.5}, 3600, 1, 1, 0.08, "RV-44 用。装弹时间减半。")


## random loot table per container kind
const LOOT := {
	"freight": [["scrap", 10], ["wires", 7], ["tools", 3], ["battery", 4], ["radio_parts", 2], ["gunpowder", 5],
		["cloth", 5], ["a_762x54", 4], ["a_762x39", 4], ["gas_filter", 2], ["cigarettes", 3], ["vodka", 2],
		["canned_meat", 3], ["grenade", 1], ["waybill", 3], ["key_tunnel", 1]],
	"crate": [["scrap", 10], ["wires", 6], ["a_762x39", 6], ["a_9x18", 6], ["a_12ga", 4], ["battery", 3], ["knife", 1],
		["bandage", 4], ["crackers", 4], ["water", 3], ["radio_parts", 1], ["gas_filter", 2], ["gunpowder", 4],
		["cloth", 5], ["tools", 1], ["a_11mm", 1]],
	"medbox": [["bandage", 10], ["painkiller", 8], ["medkit", 3], ["splint", 4], ["antirad", 2]],
	"cabinet": [["documents", 1], ["old_watch", 2], ["cigarettes", 6], ["vodka", 4], ["battery", 4], ["key_sawmill", 1],
		["key_tunnel", 1], ["kvass", 3], ["canned_meat", 3], ["gold_chain", 1], ["cloth", 4], ["tools", 1]],
	"weapons": [["grenade", 2], ["a_762x39", 8], ["a_9x19", 6], ["a_12ga", 5], ["a_762x54", 2], ["pm9", 2], ["vsk", 1], ["toz12", 1],
		["bk41", 2], ["db12", 2], ["rv44", 1], ["a_9x18", 3], ["a_11mm", 4], ["a_545x39", 2], ["mag_bk71", 1], ["load_rv", 1],
		["knife", 2], ["crowbar", 2], ["hatchet", 1], ["shovel", 1],
		["gunpowder", 5], ["tools", 1],
		["opt_rd", 2], ["muz_brake", 2], ["grip_v", 2], ["grip_a", 2], ["mag_pm12", 2], ["muz_choke", 1], ["mag_kr45", 1],
		["stock_tac", 1], ["muz_sup9", 1]],
	"raider": [["grenade", 2], ["a_762x39", 8], ["a_9x18", 6], ["bandage", 5], ["cigarettes", 5], ["canned_meat", 3], ["water", 3],
		["gold_chain", 1], ["painkiller", 3], ["scrap", 4], ["cloth", 2], ["gunpowder", 2], ["knife", 1], ["crowbar", 1]],
	"hound": [["hound_fang", 10]],
	"safe": [["gold_chain", 6], ["old_watch", 6], ["documents", 3], ["battery", 4], ["a_762x54", 3], ["radio_parts", 3],
		["antirad", 2], ["medkit", 2], ["opt_4x", 1], ["muz_sup762", 1], ["mag_mr10", 1], ["rv44", 1], ["opt_6x", 1]],
	"elite": [["grenade", 4], ["a_762x39", 6], ["medkit", 3], ["painkiller", 3], ["gold_chain", 2], ["radio_parts", 2], ["battery", 3],
		["documents", 1], ["vest_light", 1], ["key_sawmill", 2], ["key_tunnel", 1], ["muz_sup762", 1], ["opt_4x", 1], ["mag_kr45", 1]],
	"car": [["scrap", 8], ["wires", 6], ["battery", 5], ["cigarettes", 3], ["water", 2], ["vodka", 2], ["a_9x18", 3],
		["tools", 2], ["cloth", 2]],
	"deserter": [["grenade", 3], ["antirad", 4], ["medkit", 2], ["documents", 2], ["rad_sample", 3], ["gas_filter", 4], ["a_762x39", 5],
		["a_9x19", 4], ["battery", 3], ["painkiller", 3], ["signal_flare", 1]],
	"radstash": [["rad_sample", 8], ["antirad", 4], ["medkit", 2], ["gold_chain", 2], ["documents", 1], ["opt_4x", 1], ["muz_sup762", 1],
		["radio_parts", 2], ["old_watch", 2], ["mag_kr45", 1], ["vest_heavy", 1]],
	"tech": [["radio_parts", 4], ["battery", 5], ["wires", 6], ["documents", 1], ["gas_filter", 3], ["tools", 2],
		["opt_rd", 1], ["opt_4x", 1]],
	"airdrop": [["grenade", 3], ["signal_flare", 2], ["medkit", 4], ["a_762x39", 6], ["a_762x54", 3], ["opt_4x", 2], ["muz_sup762", 2], ["muz_sup9", 2],
		["mag_kr45", 2], ["stock_tac", 2], ["tools", 3], ["radio_parts", 2], ["battery", 3], ["antirad", 2],
		["vest_heavy", 1], ["kr7", 1], ["mr3", 1], ["a_545x39", 4], ["kr5", 1], ["dr10", 1], ["rl75", 1], ["grip_bi", 2],
		["crowbar", 1], ["hatchet", 1],
		["mag_dr20", 1]],
	# --- White Tower town
	"home": [["canned_meat", 4], ["crackers", 5], ["chocolate", 6], ["coffee", 4], ["water", 4], ["kvass", 4], ["vodka", 3],
		["cigarettes", 5], ["cloth", 6], ["silver_fork", 4], ["old_watch", 2], ["gold_chain", 1], ["icon_frame", 1], ["battery", 3],
		["painkiller", 3], ["a_12ga", 2], ["db12", 1], ["town_key", 1]],
	"shop": [["crackers", 7], ["canned_meat", 7], ["water", 6], ["kvass", 5], ["chocolate", 8], ["coffee", 6], ["cigarettes", 6],
		["vodka", 4], ["battery", 4], ["cloth", 4], ["scrap", 3], ["tools", 1]],
	"clinic": [["bandage", 8], ["painkiller", 8], ["medkit", 5], ["splint", 5], ["antirad", 5], ["med_records", 4], ["serum", 1], ["microscope", 2]],
	"office": [["documents", 2], ["battery", 5], ["radio_parts", 3], ["coffee", 5], ["cigarettes", 4], ["old_watch", 3], ["cloth", 2],
		["wires", 4], ["town_key", 1], ["gold_chain", 1], ["med_records", 1]],
	"police": [["a_9x19", 8], ["a_545x39", 7], ["a_9x18", 5], ["a_11mm", 6], ["a_12ga", 5], ["rv44", 3], ["vsk", 2], ["bk41", 2], ["toz12", 2],
		["vest_light", 2], ["grenade", 3], ["muz_sup9", 2], ["opt_rd", 3], ["load_rv", 3], ["bandage", 4], ["mag_vsk50", 1], ["kr5", 1]],
	"garage": [["tools", 5], ["scrap", 10], ["wires", 7], ["battery", 6], ["gunpowder", 6], ["fuse", 5], ["gas_filter", 3], ["cloth", 4], ["power_cell", 1], ["crowbar", 2], ["shovel", 2], ["hatchet", 1]],
	"lab": [["documents", 3], ["rad_sample", 4], ["microscope", 3], ["serum", 2], ["gas_filter", 5], ["power_cell", 3], ["battery", 5],
		["radio_parts", 4], ["antirad", 5], ["suit_haz", 1], ["lab_card", 1], ["mut_tissue", 4], ["fuse", 3]],
	"vault": [["power_cell", 4], ["serum", 4], ["opt_6x", 2], ["vest_plate", 1], ["a_9x39", 6], ["mag_vk30", 2], ["muz_sup545", 2],
		["gold_chain", 4], ["documents", 4], ["microscope", 2], ["vk9", 1], ["mag_dr20", 2], ["suit_haz", 2]],
	"townsafe": [["gold_chain", 6], ["icon_frame", 4], ["old_watch", 5], ["silver_fork", 4], ["documents", 3], ["rv44", 2], ["a_11mm", 3],
		["opt_6x", 1], ["lab_card", 2], ["serum", 1]],
	"tower": [["a_545x39", 9], ["a_9x39", 3], ["grenade", 4], ["medkit", 3], ["bandage", 4], ["antirad", 3], ["dog_tag", 7], ["battery", 3],
		["gas_filter", 3], ["painkiller", 3], ["serum", 1], ["lab_card", 1], ["opt_rd", 1], ["muz_sup545", 1], ["mag_kr5_45", 1]],
	"mutant": [["mut_tissue", 8], ["cloth", 5], ["cigarettes", 3], ["silver_fork", 2], ["old_watch", 1], ["town_key", 1]],
	"screamer": [["mut_gland", 5], ["mut_tissue", 6], ["cloth", 2]],
	"brute": [["mut_tissue", 8], ["gold_chain", 2], ["dog_tag", 4], ["serum", 1]],
}


# ---------------------------------------------------------------- weapon condition
## Condition lost per shot (percent).
const WEAR := {"pm9": 0.045, "vsk": 0.04, "kr7": 0.055, "toz12": 0.1, "mr3": 0.13, "bk41": 0.045, "rv44": 0.07, "db12": 0.12,
	"kr5": 0.045, "dr10": 0.08, "vk9": 0.06, "rl75": 0.03}

const MELEE_WEAR := {"knife": 1.0, "crowbar": 0.65, "hatchet": 1.35, "shovel": 0.8}


func wear_of(id: String) -> float:
	return WEAR.get(id, 0.05)


func melee_wear_of(id: String) -> float:
	return MELEE_WEAR.get(id, 1.0)


func cond_of(it: Dictionary) -> float:
	return float(it.get("data", {}).get("cond", 100.0))


## Chance per shot that a weapon in this condition jams.
func jam_chance(c: float) -> float:
	if c >= 75.0:
		return 0.0
	return pow((75.0 - c) / 75.0, 1.5) * 0.08


func roll_loot(kind: String, n: int, rng: RandomNumberGenerator) -> Array:
	var table: Array = LOOT.get(kind, LOOT["crate"])
	var total := 0
	for e in table:
		total += e[1]
	var out := []
	for i in n:
		var r := rng.randi() % total
		for e in table:
			r -= e[1]
			if r < 0:
				var d: Dictionary = db[e[0]]
				var cnt := 1
				if d["stack"] > 1:
					cnt = rng.randi_range(max(1, d["stack"] / 4), d["stack"] if d["type"] != "ammo" else d["stack"] / 2)
				if d["type"] == "weapon":
					out.append({"id": e[0], "n": 1, "data": {"cond": float(rng.randi_range(45, 95))}})
				else:
					out.append({"id": e[0], "n": cnt})
				break
	return out
