class_name Quests
extends RefCounted
## Quest definitions (original). MAIN is the story, one step after the other; LIST the side work; the guard's daily
## contracts (Contracts) use the same fields.
## type: kill (targets, count) / fetch (item, count) / do (what: a device worked, see RaidStory) / visit (place: been
## there and came back alive) / flag (Game.flags[flag] set) / haul (count: money brought out of one raid) / night (count:
## raids finished in the dark). needs: a flag that has to be set first (the town's work waits for the tunnel).
## Side work of type "do" with "spots" is done at places of a raid (RaidStory): names of places to choose from, label (the
## E hint), busy (while it runs), secs, inside (in a room), loud (it beeps), use (goods it takes), say (what he sees), model.
## Story steps also have: region + place (map marker), must (forest POI that has to exist), goal, done (what the giver
## says afterwards), unlock (flag set on delivery).
##
## Work in several parts: "pre" are the parts that come before the quest's own goal (its core), "post" those after it.
## Parts are done one after the other, in one raid or in several (RaidStory). A part:
##   do: "use" (E for secs at n of the places; with waves one has to hold out), "clear" (a squad holds each of n places),
##       "reach" (get there)
##   at: places to choose from: names of POIs, "#x" MapData.places, "@x" an exit's name
##   goal, mark (on the map), label (E hint), busy, secs, n, inside, loud, r (how far one may go), waves [[s, {kind: n}]],
##   squad [[kind, gun]], say (what he sees or hears), model, flag (Game.flags set when done), use (goods it takes)
## ch: the chapter side work belongs to: it is offered from then on.

const WARDENS := ["trader", "guard", "hunter", "mechanic"]
const GIVERS := {"trader": "老葛", "scientist": "林博士", "guard": "哨兵老周", "hunter": "阿岚", "mechanic": "老秦", "medic": "小满"}

const MAIN := [
	{"id": "m_listen", "giver": "scientist", "name": "监听", "type": "do", "what": "relay_tap", "count": 1, "region": "forest", "must": ["relay"],
		"place": "relay_tap", "mark": "接监听器", "goal": "在中继站铁塔下的机柜上接好监听器",
		"pre": [
			{"do": "use", "at": ["木屋"], "goal": "去护林员的木屋，找中继站的值班簿", "mark": "值班簿", "label": "翻值班簿", "busy": "翻找", "secs": 4.0,
				"say": "值班簿最后一页：“三号柜，第七对线。夜里有人来换过锁——不是我们的人。”"}],
		"post": [
			{"do": "use", "at": ["#relay_tap"], "goal": "守在铁塔下，录完一整段广播", "mark": "录音", "label": "开始录音", "busy": "录音", "secs": 30.0, "r": 130.0, "loud": true,
				"waves": [[4.0, {"hound": 2}], [15.0, {"raider_a": 1, "raider_b": 1}]],
				"say": "磁带转到了头。她一口气念了一百多个编号，没有停，也没有喝过一口水。"}],
		"desc": "每天凌晨三点，有人用白塔的频率说话。我这台收音机听不清。林子里的中继站还连着那条线路——铁塔底下有个机柜，把监听器接上去，我就能在这里录音。",
		"done": "录到了。是个女人的声音，在念编号，一个接一个，念了四十分钟。\n我认得她：许岚，白塔的值班工程师。可她三周前就该跟最后一班车撤走了。\n编号中间夹着一句话，只有一句：“北口的闸门还关着。”她说的是铁路隧道。去找老葛，路的事他熟。",
		"money": 9000, "items": [["radio_parts", 1]], "rep": 10, "req_rep": 0},
	{"id": "m_route", "giver": "trader", "name": "旧铁路线", "type": "fetch", "item": "route_map", "count": 1, "region": "forest", "must": ["railyard"],
		"place": "route_map", "mark": "调度图", "goal": "在货运站站房里找到铁路调度图",
		"pre": [
			{"do": "use", "at": ["农场"], "goal": "去农场，找巡道工老秦留下的钥匙", "mark": "老秦的家", "label": "翻抽屉", "busy": "翻找", "secs": 4.0,
				"say": "抽屉里一串钥匙，木牌上写着“货运站”。底下压着字条：“别走二号道。塌了，人也在里面。”"}],
		"post": [
			{"do": "use", "at": ["@铁路隧道"], "goal": "带图去隧道口核对岔道，绕开地图上的辐射区", "mark": "隧道口", "label": "对照调度图", "busy": "核对岔道", "secs": 6.0,
				"say": "三个洞口，两个是塌方。中间那条有风，从里面往外吹，带着雪的味道。"}],
		"desc": "去白塔镇的公路早塌了，只剩铁路隧道。里头三条岔道，两条是死路。货运站站房的柜子里应该还压着调度图——没有图，我不会让任何人进去。",
		"done": "就是它。走中间那条，到头是北口闸门。\n闸门的钥匙在逃兵手里。他们有个队长，外号灰獾，以前是白塔的保安主任。他知道那扇门后面是什么，所以才一直守着它。",
		"money": 12000, "items": [["a_762x39", 60]], "rep": 10, "req_rep": 8},
	{"id": "m_badger", "giver": "trader", "name": "灰獾", "type": "fetch", "item": "gate_key", "count": 1, "region": "forest", "must": ["checkpoint"],
		"place": "badger", "mark": "灰獾", "goal": "在检查站打倒灰獾，拿到隧道闸门钥匙", "unlock": "town",
		"pre": [
			{"do": "clear", "at": ["加油站", "哨站", "锯木厂", "货运站"], "n": 2, "goal": "清除并靠近确认两处外围岗哨（可分次出勤）", "mark": "外围岗哨",
				"squad": [["deserter", "kr7"], ["deserter", "toz12"], ["raider_b", "vsk"]],
				"say": "岗哨的电台还开着：“……二号岗，回话。二号岗？”没有人再回话了。"}],
		"post": [
			{"do": "use", "at": ["@铁路隧道"], "goal": "带着钥匙去隧道口，打开北口的外闸", "mark": "外闸", "label": "打开外闸", "busy": "摇开闸门", "secs": 18.0, "r": 90.0, "loud": true,
				"waves": [[3.0, {"deserter": 2}], [11.0, {"hound": 3}]],
				"say": "闸门升起来半人高，卡住了。够一个人弯腰过去。里面很黑，风是冷的。"}],
		"desc": "灰獾带人占了检查站，钥匙就挂在他脖子上。他穿插板，用机枪，伤重了会放烟叫人。别站着跟他对射：逼他挪窝，等他换弹链。",
		"done": "他衣服里还有本值班日志。念给我听：“第九天。白塔下令封北口，镇上的人一个也不许出来。我们没照做——我们走了。”\n……难怪叫逃兵。\n钥匙拿好，隧道通了。出发的时候可以选白塔镇。那边冷，弹药和药都带够。",
		"money": 18000, "items": [["medkit", 2], ["antirad", 2]], "rep": 15, "req_rep": 30},
	{"id": "m_town", "giver": "scientist", "name": "白塔镇", "type": "visit", "what": "square", "count": 1, "region": "town",
		"place": "square", "mark": "镇中心广场", "goal": "走到白塔镇中心广场，活着回来",
		"pre": [
			{"do": "use", "at": ["民房"], "inside": true, "goal": "在镇口的民房里落脚，留一份补给", "mark": "落脚点", "label": "藏好补给", "busy": "布置落脚点", "secs": 5.0,
				"say": "门后挂着一家三口的外套。你把补给塞进灶台底下，没有动那些外套。"},
			{"do": "use", "at": ["镇公所"], "inside": true, "goal": "去镇公所，找疏散登记簿", "mark": "登记簿", "label": "翻登记簿", "busy": "翻登记簿", "secs": 5.0,
				"say": "登记簿上四千一百一十三个名字，每一个后面都盖着“待运”。没有一个盖着“已发车”。"}],
		"desc": "隧道那头就是白塔镇。四千一百一十三个人，我在那里住过六年。到镇中心的广场看一眼，然后活着回来告诉我还剩下什么。\n脚步放轻：你带回来的录音里，有东西在跟着声音走。",
		"done": "……它们还穿着自己的衣服。\n（林博士很久没有说话。）\n四千一百一十三。许岚念的编号，也是四千一百一十三个。她念的不是编号，是人。",
		"money": 15000, "items": [["suit_haz", 1]], "rep": 10, "req_rep": 0},
	{"id": "m_records", "giver": "scientist", "name": "最后一页", "type": "fetch", "item": "med_records", "count": 3, "region": "town",
		"place": "clinic", "mark": "诊所", "goal": "从镇诊所带回 3 份病历档案",
		"pre": [
			{"do": "use", "at": ["学校"], "inside": true, "goal": "去学校，看最后一天的晨检表", "mark": "晨检表", "label": "看晨检表", "busy": "翻看", "secs": 4.0,
				"say": "全校二百零六人，晨检表的备注栏里是同一句话，二百零六遍：“听见有人叫我。”"}],
		"post": [
			{"do": "use", "at": ["公寓楼"], "inside": true, "goal": "按病历上的住址，去第一个病人家里看看", "mark": "第一个病人", "label": "查看房间", "busy": "查看", "secs": 5.0,
				"say": "床头的收音机调在一个没有标注的频率上。日历撕到那一天为止。她是塔上值班员的邻居。"}],
		"desc": "他们是从哪天开始变的？镇上的诊所一定记着。带三份病历回来，要最后几天的。",
		"done": "都翻到最后一页，同一天，两百多个人，同一句主诉：“听见有人叫我的名字。”\n那天晚上，白塔第一次满功率开机。\n不是病。是信号。塔还开着，它们就停不下来。",
		"money": 18000, "items": [["serum", 1]], "rep": 10, "req_rep": 40},
	{"id": "m_power", "giver": "trader", "name": "让灯亮起来", "type": "flag", "flag": "power", "count": 1, "region": "town",
		"place": "breaker", "mark": "电闸", "goal": "在一次行动里合上变电站的三处电闸",
		"pre": [
			{"do": "use", "at": ["汽修厂", "警察局"], "inside": true, "goal": "先找三只能用的高压熔断器", "mark": "熔断器", "label": "拆下熔断器", "busy": "拆熔断器", "secs": 8.0, "loud": true,
				"say": "三只熔断器，其中一只的瓷管裂了一道缝。凑合能用。"}],
		"post": [
			{"do": "use", "at": ["#substation"], "goal": "守住变电站，等电压稳下来", "mark": "稳压柜", "label": "接通稳压柜", "busy": "稳定电压", "secs": 40.0, "r": 170.0, "loud": true,
				"waves": [[4.0, {"mutant": 4}], [16.0, {"mutant": 4}], [28.0, {"screamer": 1, "mutant": 3}]],
				"say": "指针不抖了。远处，研究所的窗户一层一层亮起来，像是有人在里面上楼。"}],
		"desc": "研究所的内门要电。全镇的电都从变电站走，那里有三处电闸，得在一次行动里全合上，不然会跳回去。合闸的动静不小，合一处换一个地方，别傻站着。",
		"done": "从山口都能看见，整个镇子亮了。\n灯亮着，我们的人看得见路，里面的东西也看得见你。往后进镇子，绕着光走。",
		"money": 20000, "items": [["power_cell", 1]], "rep": 10, "req_rep": 60},
	{"id": "m_card", "giver": "scientist", "name": "门禁卡", "type": "fetch", "item": "lab_card", "count": 1, "region": "town",
		"unlock": "institute", "place": "gate", "mark": "守备队军官", "goal": "从守备队军官身上拿到研究所门禁卡",
		"pre": [
			{"do": "use", "at": ["警察局"], "inside": true, "goal": "去警察局，查守备队的换岗表", "mark": "换岗表", "label": "看换岗表", "busy": "抄换岗表", "secs": 5.0,
				"say": "换岗表钉在墙上：大门岗，军官一名，带卡。下次趁交班再来，护卫只剩两人。旁边有人用红笔写：“家属问起，一律说已撤离。”"},
			{"do": "clear", "at": ["镇公所", "商店街", "公园", "学校"], "n": 1, "goal": "打掉镇上的守备队巡逻班", "mark": "巡逻班",
				"squad": [["tower_guard", "kr5"], ["tower_guard", "kr5"], ["tower_guard", "vsk"], ["tower_sniper", "dr10"]],
				"say": "巡逻班回不了岗了。下次交班，军官身边只剩一名护卫。班长的口袋里有一张全家福，背面写着门牌号：白塔镇东街 12 号。"}],
		"desc": "研究所在镇子北面的山坡上，大门刷卡后会退卡，机房开门会吞卡。大街北头有守备队的岗哨，领头的军官身上就有。带一张回来，我能照着复制。",
		"done": "复制好了，两张。老葛问到一条绕过岗哨的山路，出发的时候可以选白塔研究所了。\n机房在研究楼走廊北侧的尽头，样本库在南侧。样本库里的东西归你，我只要机房里的那块硬盘。\n不想走大门？围墙西面有一处塌了，缺口里面辐射很重，穿上防护服。",
		"money": 12000, "items": [["lab_card", 2]], "rep": 10, "req_rep": 0},
	{"id": "m_server", "giver": "scientist", "name": "服务器里的真相", "type": "fetch", "item": "lab_data", "count": 1, "region": "institute",
		"place": "server", "mark": "机房", "goal": "在研究楼机房拷出数据，带回加密硬盘",
		"pre": [
			{"do": "reach", "at": ["#lab"], "goal": "潜入研究楼", "mark": "研究楼", "r": 70.0,
				"say": "走廊里的灯是新换的。墙上的值班表停在一个月以后——他们早就排好了班。"}],
		"post": [
			{"do": "use", "at": ["营房"], "inside": true, "goal": "去营房，用电台发一条假命令，引开追兵", "mark": "电台", "label": "发假命令", "busy": "呼叫", "secs": 8.0, "flag": "false_order",
				"say": "“各岗注意，目标往北口去了。”有人回答：“收到。”过了一会儿又问：“你是哪个岗？”"}],
		"desc": "把机房服务器里的数据拷出来。一开始拷，警报就会响，守备队会过来拔线。守在终端旁边，撑到拷完。",
		"done": "许岚没有走。她把自己锁在塔里，录下了镇上每一个人的编号和名字，让它每天凌晨播一遍。那是她唯一能做的。\n它们听见有人叫自己的名字，是塔在叫。\n指挥官白鸦不肯关机。他的家人也在镇上。他相信只要一直叫下去，总有一天它们会答应。",
		"money": 26000, "items": [["vest_plate", 1]], "rep": 15, "req_rep": 65},
	{"id": "m_crow", "giver": "trader", "name": "白鸦", "type": "fetch", "item": "tower_core", "count": 1, "region": "institute",
		"place": "crow", "mark": "白鸦", "goal": "在发射塔下打倒白鸦，拿到发射机主板",
		"pre": [
			{"do": "use", "at": ["营房"], "inside": true, "goal": "切断营房的电台，别让白鸦叫到援兵", "mark": "营房电台", "label": "剪断天线", "busy": "剪断天线", "secs": 6.0,
				"say": "电台里一直有人在念名字。剪断天线以后，它还响了两三秒。"},
			{"do": "clear", "at": ["#yard"], "goal": "清掉塔下的外围岗", "mark": "外围岗",
				"squad": [["tower_guard", "kr5"], ["tower_guard", "kr5"], ["tower_officer", "vk9"]],
				"say": "塔上的扩音器响了：“我知道是你。上来吧。”"}],
		"desc": "发射机的主板在白鸦身上。没有它，塔只会重复同一段录音，谁也关不掉。他守在发射塔底下，身边都是老兵。他受伤会叫援兵，还会把关着的东西放出来。",
		"done": "他最后说了什么？“它们还认得我。”……唉。\n主板给我。林博士说能修，修好了你带着它去，剩下的事由你定。",
		"money": 32000, "items": [["a_762x39", 120], ["medkit", 2]], "rep": 15, "req_rep": 80},
	{"id": "m_final", "giver": "scientist", "name": "最后的广播", "type": "flag", "flag": "ending", "count": 1, "region": "institute",
		"place": "transmitter", "mark": "控制台", "goal": "把主板装回控制台，守到发射机预热完成",
		"pre": [
			{"do": "use", "at": ["#plant"], "goal": "去研究所的配电房，把供电切到手动档", "mark": "切换开关", "label": "切到手动档", "busy": "切换", "secs": 10.0, "r": 90.0, "loud": true,
				"waves": [[3.0, {"mutant": 4}]],
				"say": "手柄落到“手动”。现在谁也不能从塔里把电掐掉了。"}],
		"desc": "主板修好了，你带着。装回控制台，预热要一分半钟。塔一响，全镇的东西都会朝你走过来。\n预热完，你可以把许岚的录音和这些数据发给外面所有的人，塔会一直开到有人来关掉它；也可以把信号切断，它们会停下来，但外面永远不会知道这里发生过什么。\n我不替你选。",
		"done": "", "money": 0, "items": [], "rep": 0, "req_rep": 0},
]

const LIST := [
	{"id": "w_raiders", "giver": "trader", "name": "清理南哨站", "type": "kill", "targets": ["raider_a", "raider_b", "raider_c", "raider_elite"], "count": 3, "goal": "再击杀 3 个掠夺者",
		"region": "forest", "must": ["outpost"], "pre": [
			{"do": "clear", "at": ["哨站"], "goal": "打掉占着哨站的掠夺者", "mark": "哨站", "squad": [["raider_a", "pm9"], ["raider_b", "toz12"], ["raider_a", "kr7"]]},
			{"do": "use", "at": ["哨站"], "goal": "在哨站挂上守林人的旗", "mark": "挂旗", "label": "挂旗", "busy": "挂旗", "secs": 5.0, "say": "旗挂上去了。风很大，从营地的瞭望台上应该看得见。"}],
		"desc": "掠夺者又占了南边的哨站。把人赶走，挂上我们的旗，再清掉附近的三个，路才走得通。", "money": 6000, "items": [["a_762x39", 40]], "rep": 10, "ch": 1, "req_rep": 0},
	{"id": "w_hounds", "giver": "trader", "name": "猎犬之患", "type": "kill", "targets": ["hound"], "count": 4,
		"region": "forest", "pre": [
			{"do": "use", "at": ["废墟", "营地", "农场", "铁皮棚"], "n": 2, "goal": "在 2 处地方看看狗群留下的痕迹", "mark": "兽迹", "label": "查看兽迹", "busy": "查看", "secs": 4.0,
				"say": ["爪印比普通的狗大一圈。它们绕着这里转了很久，却没有进去。", "骨头堆得整整齐齐，像是有谁在数数。"]}],
		"desc": "林子里的猎犬越来越多，晚上都能听见它们叫。先看看它们在哪儿落脚，再杀四只。", "money": 5000, "items": [["medkit", 1]], "rep": 10, "ch": 1, "req_rep": 0},
	{"id": "w_supply", "giver": "trader", "name": "营地补给", "type": "fetch", "item": "water", "count": 3,
		"desc": "营地的水快喝完了。带三瓶干净的水回来。", "money": 4500, "items": [["canned_meat", 2]], "rep": 8, "ch": 1, "req_rep": 0},
	{"id": "w_wires", "giver": "trader", "name": "修发电机", "type": "fetch", "item": "wires", "count": 4,
		"desc": "发电机的线烧了。我需要四卷铜线。", "money": 7000, "items": [["battery", 1]], "rep": 12, "ch": 3, "req_rep": 15},
	{"id": "w_raiders2", "giver": "trader", "name": "以牙还牙", "type": "kill", "targets": ["raider_a", "raider_b", "raider_c", "raider_elite"], "count": 5, "goal": "再击杀 5 个掠夺者",
		"region": "forest", "pre": [
			{"do": "clear", "at": ["锯木厂", "加油站", "货运站", "检查站"], "n": 2, "goal": "端掉他们的 2 处窝点", "mark": "窝点", "squad": [["raider_a", "kr7"], ["raider_b", "vsk"], ["raider_c", "db12"], ["raider_elite", "bk41"]]}],
		"desc": "他们抢了我们的车队。先端掉两处窝点，再让剩下的付出代价。", "money": 16000, "items": [["vest_light", 1]], "rep": 20, "ch": 4, "req_rep": 35},
	{"id": "w_elite", "giver": "trader", "name": "黑衣头目", "type": "kill", "targets": ["raider_elite"], "count": 2,
		"desc": "掠夺者里有几个穿黑衣、戴头盔的老手，锯木厂和检查站都有。干掉两个。", "money": 20000, "items": [["a_762x54", 20]], "rep": 15, "ch": 3, "req_rep": 20},
	{"id": "w_tools", "giver": "trader", "name": "扩建营地", "type": "fetch", "item": "tools", "count": 2,
		"desc": "营地要扩建，光靠手可不行。找两套工具来——汽车残骸和农场里常有。", "money": 6000, "items": [["cloth", 4], ["scrap", 4]], "rep": 10, "ch": 2, "req_rep": 0},
	{"id": "w_powder", "giver": "trader", "name": "复装弹药", "type": "fetch", "item": "gunpowder", "count": 3,
		"desc": "子弹越来越贵了。弄三罐火药来，工作台能自己装。", "money": 5000, "items": [["a_762x39", 60]], "rep": 8, "ch": 2, "req_rep": 5},
	{"id": "w_drop", "giver": "trader", "name": "截获空投", "type": "fetch", "item": "drop_manifest", "count": 1,
		"desc": "有人在往林子里空投物资。看到红色信号烟就去，把箱子上的货单带回来——我想知道是谁在投。", "money": 15000, "items": [["mag_kr45", 1]], "rep": 15, "ch": 4, "req_rep": 30},
	{"id": "w_waybills", "giver": "trader", "name": "旧货单", "type": "fetch", "item": "waybill", "count": 3,
		"desc": "林子里的货运站还停着几节车厢。开着门的那几节，货箱上应该夹着运单——我想知道当年都运走了些什么。当心水塔底下的狙击手。", "money": 10000, "items": [["a_762x54", 15]], "rep": 10, "ch": 2, "req_rep": 10},
	{"id": "i_relay", "giver": "scientist", "name": "中继站", "type": "fetch", "item": "relay_module", "count": 1,
		"desc": "林子里那座铁塔是旧中继站。机房里的信号模块如果还完好，研究所就能重新联系外面。", "money": 18000, "items": [["opt_4x", 1]], "rep": 15, "ch": 3, "req_rep": 15},
	{"id": "i_safe", "giver": "scientist", "name": "锯木厂保险柜", "type": "fetch", "item": "documents", "count": 2,
		"desc": "锯木厂办公室的保险柜里应该存着研究所寄放的文件。钥匙？掠夺者身上也许有。", "money": 22000, "items": [["vest_heavy", 1]], "rep": 20, "ch": 5, "req_rep": 30},
	{"id": "i_soil", "giver": "scientist", "name": "热点采样", "type": "fetch", "item": "rad_sample", "count": 2,
		"desc": "林子里有几处辐射热点，盖革计数器一进去就会叫。中心的铅封箱里存着早年的土样，带两罐回来。记得带抗辐射针。", "money": 12000, "items": [["antirad", 2]], "rep": 12, "ch": 2, "req_rep": 10},
	{"id": "i_deserters", "giver": "scientist", "name": "逃兵", "type": "kill", "targets": ["deserter"], "count": 3,
		"region": "forest", "pre": [
			{"do": "use", "at": ["营地", "废墟", "铁皮棚"], "goal": "找到逃兵住过的地方", "mark": "旧宿营地", "label": "翻查铺位", "busy": "翻查", "secs": 5.0, "say": "铺位底下有一张地图，辐射区被人用红笔圈了三遍，旁边写着：“这里听不见。”"}],
		"desc": "研究所有一队人没跟着撤离，戴着防毒面具守在辐射区边上。他们拿走的东西不该留在林子里。", "money": 16000, "items": [["opt_4x", 1]], "rep": 15, "ch": 3, "req_rep": 20},
	{"id": "i_fangs", "giver": "scientist", "name": "牙齿样本", "type": "fetch", "item": "hound_fang", "count": 3,
		"desc": "猎犬的牙齿里有异常的矿化结构。给我三颗样本。", "money": 7000, "items": [["antirad", 1]], "rep": 10, "ch": 1, "req_rep": 0},
	{"id": "i_radio", "giver": "scientist", "name": "监听站", "type": "fetch", "item": "radio_parts", "count": 2,
		"desc": "我想重建一台接收机，听听白塔那边还有没有信号。", "money": 9000, "items": [["battery", 2]], "rep": 12, "ch": 1, "req_rep": 0},
	{"id": "i_docs", "giver": "scientist", "name": "遗失的记录", "type": "fetch", "item": "documents", "count": 1,
		"desc": "研究所撤离时丢下了一批实验记录。如果你在废墟里看到，带回来。", "money": 15000, "items": [["medkit", 1]], "rep": 15, "ch": 2, "req_rep": 15},
	{"id": "i_hunt", "giver": "scientist", "name": "种群调查", "type": "kill", "targets": ["hound"], "count": 5,
		"region": "forest", "pre": [
			{"do": "use", "at": ["废墟", "农场", "营地", "木屋", "哨站"], "n": 3, "goal": "在 3 处地方采集毛发", "mark": "毛发", "label": "采集毛发", "busy": "采集", "secs": 4.0,
				"say": ["毛根是白的，像一夜之间老掉的。", "这一撮里有两种毛。它们会挤在一起睡。", "没有幼崽的毛。一根也没有。"]}],
		"desc": "我需要知道它们的数量有多少。先在它们待过的地方采些毛发，再猎杀五只，记录它们的行为。", "money": 14000, "items": [["bag_large", 1]], "rep": 20, "ch": 5, "req_rep": 40},
	{"id": "w_quiet", "giver": "trader", "name": "不出声", "type": "do", "what": "takedown", "count": 3, "region": "",
		"goal": "趁对方没发现，从背后用刀 (V) 暗杀 3 个",
		"desc": "上回出去六个人，开了一枪，回来两个。枪是最后才用的东西。按住 Ctrl 慢走，摸到背后，用刀。三个，练会了再谈别的。", "money": 12000, "items": [["muz_sup9", 1]], "rep": 10, "ch": 3, "req_rep": 25},
	{"id": "w_hunter_patrol", "giver": "hunter", "name": "林线巡查", "type": "kill", "targets": ["hound"], "count": 4, "region": "forest",
		"desc": "我在营地外沿看见了四只猎犬的脚印。帮我清掉它们，我会把能走的安全路画给你。", "money": 9000, "items": [["signal_flare", 1]], "rep": 8, "ch": 1, "req_rep": 0},
	{"id": "w_mechanic_parts", "giver": "mechanic", "name": "车架上的螺丝", "type": "fetch", "item": "scrap", "count": 8, "region": "forest",
		"desc": "营地外的旧车架还能救。带八份废金属回来，我能把自行车调得更快，也能修你在林子里捡回来的枪。", "money": 7000, "items": [["a_762x39", 30]], "rep": 8, "ch": 1, "req_rep": 0},
	{"id": "i_medic_supplies", "giver": "medic", "name": "干净的药箱", "type": "fetch", "item": "medkit", "count": 2, "region": "forest",
		"desc": "我不想再拆旧急救包了。带两只完整的回来，我会给你留一份能撑过长线行动的药。", "money": 10000, "items": [["antirad", 1]], "rep": 8, "ch": 1, "req_rep": 0},
	{"id": "w_night", "giver": "trader", "name": "夜路", "type": "night", "count": 2, "region": "",
		"goal": "在夜里活着撤离 2 次",
		"desc": "白天的路都有人盯着。往后补给只能夜里走，我得先知道夜里能不能走。走两趟，活着回来。黄昏出发、熬到天黑再撤也算。", "money": 14000, "items": [["opt_rd", 1], ["battery", 1]], "rep": 12, "ch": 6, "req_rep": 45},
	{"id": "w_caches", "giver": "trader", "name": "应急补给点", "type": "do", "what": "w_caches", "count": 3, "region": "forest",
		"spots": ["木屋", "废墟", "铁皮棚", "农场", "加油站", "营地"], "mark": "补给点", "label": "埋下补给", "busy": "埋补给", "secs": 4.0, "model": "cache",
		"use": [["canned_meat", 1], ["bandage", 1]], "goal": "在林子里 3 处地方埋下补给（每处要 肉罐头×1、绷带×1）",
		"desc": "有人受了伤，走不回营地，死在离我们两公里的地方。在三处地方埋下补给，每处一个肉罐头、一卷绷带。东西自己带上，别空着手去。", "money": 17000, "items": [["medkit", 2]], "rep": 14, "ch": 7, "req_rep": 60,
		"done": "好。地方我画在图上了，每个出门的人都背一遍。\n这种事没人会谢你。但你以后也许会用上。"},
	{"id": "w_snipers", "giver": "trader", "name": "高处的人", "type": "kill", "targets": ["raider_sniper"], "count": 2,
		"desc": "水塔底下一个，路口一个。远处有反光一闪，就是他在瞄你——先找掩体，再想办法。干掉两个，车队才敢走大路。", "money": 24000, "items": [["opt_4x", 1], ["a_762x54", 20]], "rep": 14, "ch": 8, "req_rep": 65},
	{"id": "i_probes", "giver": "scientist", "name": "布设探头", "type": "do", "what": "i_probes", "count": 3, "region": "forest",
		"spots": ["锯木厂", "农场", "加油站", "检查站", "货运站", "哨站", "木屋", "废墟", "铁皮棚"], "mark": "探头", "label": "装上探头", "busy": "装探头", "secs": 5.0, "model": "probe",
		"goal": "在林子里 3 处地方装上监听探头",
		"desc": "一个监听点只能听到声音，三个才能算出声音从哪儿来。挑三处地方装上探头，离人近一点——我想知道掠夺者听不听得见塔。", "money": 16000, "items": [["radio_parts", 1], ["antirad", 2]], "rep": 12, "ch": 4, "req_rep": 20,
		"done": "三条线交在同一个点上：白塔。\n掠夺者也听得见。他们说那是耳鸣。"},
	{"id": "i_counter", "giver": "scientist", "name": "半拍", "type": "do", "what": "counter", "count": 3, "region": "",
		"goal": "在猎犬或游荡者扑上来的瞬间用刀 (V) 反击 3 次",
		"desc": "它们扑过来之前会停半拍。那半拍里，是什么在替它们做决定？我需要近距离的描述：用刀，挡三次，回来告诉我你看见了什么。", "money": 13000, "items": [["medkit", 1], ["antirad", 1]], "rep": 12, "ch": 6, "req_rep": 50,
		"done": "它们在听。扑上来之前，先听一下。\n……所以那半拍不是犹豫，是在等命令。"},
	# --- White Tower town (the tunnel has to be open)
	{"id": "t_sweets", "giver": "trader", "name": "老周的生日", "type": "fetch", "item": "chocolate", "count": 4, "needs": "town",
		"desc": "老周今年六十，念叨巧克力念叨了一个冬天。镇上的商店里应该还剩着。别告诉他是给他的。", "money": 8000, "items": [["coffee", 2]], "rep": 8, "ch": 4, "req_rep": 0},
	{"id": "t_silver", "giver": "trader", "name": "嫁妆", "type": "fetch", "item": "silver_fork", "count": 3, "needs": "town",
		"desc": "营地里有户人家是从白塔镇逃出来的，走得急，嫁妆里的银餐具都落在家里了。居民楼里找找，哪家的都行，她不会细看的。", "money": 14000, "items": [["cloth", 5]], "rep": 10, "ch": 5, "req_rep": 35},
	{"id": "t_fuses", "giver": "trader", "name": "备用熔断器", "type": "fetch", "item": "fuse", "count": 3, "needs": "town",
		"desc": "营地的发电机一天烧两回保险。镇上的车库和变电站里有好货，带三个高压熔断器回来。", "money": 13000, "items": [["battery", 2]], "rep": 10, "ch": 6, "req_rep": 50},
	{"id": "t_tags", "giver": "trader", "name": "没回来的人", "type": "fetch", "item": "dog_tag", "count": 4, "needs": "town",
		"region": "town", "pre": [
			{"do": "use", "at": ["警察局"], "inside": true, "goal": "去警察局，翻扣押人员登记", "mark": "登记册", "label": "翻登记册", "busy": "翻登记册", "secs": 5.0, "say": "六个名字，登记日期是同一天。处理意见：“编入守备队。注射后无异议。”"}],
		"desc": "去年冬天，我们有六个人借道白塔镇，再没回来。后来有人看见他们穿着守备队的衣服站岗。带四块身份牌回来，我要看编号。", "money": 18000, "items": [["grenade", 3]], "rep": 14, "ch": 6, "req_rep": 55},
	{"id": "t_police", "giver": "trader", "name": "警察局的弹药", "type": "fetch", "item": "a_545x39", "count": 90, "needs": "town",
		"region": "town", "pre": [
			{"do": "use", "at": ["警察局"], "inside": true, "goal": "撬开警察局的枪械库", "mark": "枪械库", "label": "撬门", "busy": "撬门", "secs": 16.0, "r": 60.0, "loud": true, "waves": [[4.0, {"mutant": 4}], [11.0, {"mutant": 3}]], "say": "门开了。架子上整整齐齐，连封条都没撕。"}],
		"desc": "镇警察局换装没多久人就散了，库里全是 5.45 的新弹。搬九十发回来，我拿一把 KR-5 跟你换。", "money": 6000, "items": [["kr5", 1]], "rep": 14, "ch": 7, "req_rep": 65},
	{"id": "t_guards", "giver": "trader", "name": "旧账", "type": "kill", "targets": ["tower_guard", "tower_officer", "tower_sniper"], "count": 6, "needs": "town",
		"region": "town", "pre": [
			{"do": "clear", "at": ["镇公所", "学校", "公园", "警察局"], "n": 1, "goal": "打掉守备队的前哨", "mark": "前哨", "squad": [["tower_guard", "kr5"], ["tower_guard", "kr5"], ["tower_guard", "kr7"], ["tower_officer", "vk9"]]}],
		"desc": "封北口那天，开枪的是守备队。六个，算是替镇上的人先收一点利息。", "money": 26000, "items": [["dr10", 1]], "rep": 16, "ch": 8, "req_rep": 70},
	{"id": "t_brute", "giver": "trader", "name": "大家伙", "type": "kill", "targets": ["brute"], "count": 1, "needs": "town",
		"region": "town", "pre": [
			{"do": "use", "at": ["学校", "商店街", "公园"], "goal": "看看那堵被撞塌的墙", "mark": "塌墙", "label": "查看缺口", "busy": "查看", "secs": 4.0, "say": "墙是从里往外撞开的。砖头上有手印，很大，五个指头。"}],
		"desc": "有个东西把镇上一堵墙撞塌了。守林人的规矩：要走的路先清干净。那东西冲起来停不住，让它去撞墙。", "money": 28000, "items": [["rl75", 1]], "rep": 18, "ch": 9, "req_rep": 80},
	{"id": "s_walkers", "giver": "scientist", "name": "游荡者", "type": "kill", "targets": ["mutant"], "count": 8, "needs": "town",
		"region": "town", "pre": [
			{"do": "reach", "at": ["公园", "学校", "商店街"], "goal": "找个地方看看它们怎么站着", "mark": "观察点", "r": 90.0, "say": "它们都朝着同一个方向站着：白塔。"}],
		"desc": "我想知道它们死前会不会停下来。先找个地方看着，然后……八个。我知道这不好受，我认识其中一些人。", "money": 17000, "items": [["medkit", 2]], "rep": 10, "ch": 4, "req_rep": 0},
	{"id": "s_tissue", "giver": "scientist", "name": "组织切片", "type": "fetch", "item": "mut_tissue", "count": 5, "needs": "town",
		"desc": "如果信号停了，它们还能不能变回来？我需要五份组织样本才能回答。", "money": 15000, "items": [["antirad", 3]], "rep": 10, "ch": 5, "req_rep": 35},
	{"id": "s_gland", "giver": "scientist", "name": "声源", "type": "fetch", "item": "mut_gland", "count": 2, "needs": "town",
		"region": "town", "pre": [
			{"do": "use", "at": ["公园", "学校", "商店街"], "goal": "录下一段尖啸者的叫声", "mark": "录音点", "label": "架起录音机", "busy": "录音", "secs": 20.0, "r": 110.0, "loud": true, "waves": [[6.0, {"screamer": 1, "mutant": 3}]], "say": "录音机的指针跟着它一起抖。倒回去听，叫声底下还有一个人的声音。"}],
		"desc": "尖啸者的叫声和塔的频率一样。它们喉咙里长出了一个天线。带两个腺体回来，尽量完整。", "money": 22000, "items": [["serum", 1]], "rep": 12, "ch": 7, "req_rep": 50},
	{"id": "s_scope", "giver": "scientist", "name": "重建实验室", "type": "fetch", "item": "microscope", "count": 1, "needs": "town",
		"region": "town", "pre": [
			{"do": "use", "at": ["诊所"], "inside": true, "goal": "去诊所查仪器的去向", "mark": "领用单", "label": "翻领用单", "busy": "翻找", "secs": 4.0, "say": "领用单上写着：显微镜两台，一台留诊所，一台送研究楼。签收人：许岚。"}],
		"desc": "营地里什么仪器都没有，我在用放大镜做病理。诊所或者研究楼里应该还有能用的显微镜。", "money": 20000, "items": [["mag_kr5_45", 1], ["muz_sup545", 1]], "rep": 12, "ch": 7, "req_rep": 55},
	{"id": "s_cells", "giver": "scientist", "name": "备用电源", "type": "fetch", "item": "power_cell", "count": 3, "needs": "town",
		"desc": "研究所的电池组能让我的设备在停电时再撑一个月。三组，沉，分几趟背也行。", "money": 28000, "items": [["opt_6x", 1]], "rep": 14, "ch": 9, "req_rep": 75},
	{"id": "s_serum", "giver": "scientist", "name": "血清配方", "type": "fetch", "item": "serum", "count": 2, "needs": "town",
		"desc": "守备队每天打一针，所以他们站在塔底下还是他们自己。两支样本，我试着反推配方。", "money": 30000, "items": [["vk9", 1], ["a_9x39", 40]], "rep": 16, "ch": 9, "req_rep": 80},
	{"id": "s_heart", "giver": "scientist", "name": "还在跳", "type": "fetch", "item": "brute_heart", "count": 1, "needs": "town",
		"desc": "巨怪是好几个人。我没法写进报告里，但我得确认。带一颗心脏回来。", "money": 34000, "items": [["mag_vk30", 1], ["serum", 2]], "rep": 18, "ch": 9, "req_rep": 85},
	{"id": "t_doors", "giver": "trader", "name": "敲门", "type": "do", "what": "t_doors", "count": 4, "region": "town", "needs": "town",
		"spots": ["民房", "公寓楼"], "again": true, "inside": true, "mark": "人家", "label": "看看屋里", "busy": "查看", "secs": 3.0,
		"goal": "进 4 户人家看一眼",
		"say": ["床铺得整整齐齐。门口放着两只收拾好的箱子，没有带走。", "桌上摆着三副碗筷。汤已经冻住了。", "墙上用铅笔画着身高线，最高的一道写着：小满，七岁。",
			"收音机还开着。没有台，只有沙沙声，和一个很轻的女声。"],
		"desc": "营地里还有十几个人在等镇上的消息。我没法跟他们说“应该没人了”。挑四户人家，进去看一眼，回来告诉我。", "money": 15000, "items": [["cloth", 4], ["vodka", 1]], "rep": 12, "ch": 5, "req_rep": 40,
		"done": "……\n小满在我们这儿。八岁了。\n这事我来跟她说。"},
	{"id": "s_signal", "giver": "scientist", "name": "第二个信号", "type": "do", "what": "s_signal", "count": 3, "region": "town", "needs": "town",
		"spots": ["公园", "学校", "商店街", "警察局", "汽修厂", "镇公所", "变电站"], "mark": "测向点", "label": "架起测向仪", "busy": "测向", "secs": 14.0, "loud": true, "model": "finder",
		"goal": "在镇上 3 处地方架起测向仪，守到测完",
		"desc": "塔发射的不止一个信号。在镇上三处地方架起测向仪，每处十几秒，我就能把第二个分出来。测的时候它会响，它们听得见。", "money": 22000, "items": [["mag_vk30", 1], ["a_9x39", 40]], "rep": 14, "ch": 6, "req_rep": 45,
		"done": "第二个信号很弱，从塔底下的值班台发出来。\n那台机器得有人每天去按一次确认键。\n……许岚的值班台。每天都有人在按。"},
	{"id": "t_haul", "giver": "trader", "name": "过冬", "type": "haul", "count": 60000, "region": "town", "needs": "town",
		"goal": "一次行动带出价值 60000 以上的物资",
		"desc": "营地里多了二十张嘴，光靠林子熬不过这个冬天。镇上值钱的东西多：银器、仪器、电池组。一趟，装满，活着回来。", "money": 20000, "items": [["power_cell", 1]], "rep": 14, "ch": 8, "req_rep": 70},
	{"id": "s_silent", "giver": "scientist", "name": "别吵醒它们", "type": "do", "what": "quiet_town", "count": 1, "region": "town", "needs": "town",
		"goal": "在白塔镇一枪不开，带出价值 15000 以上的物资",
		"desc": "许岚的录音里有一句不是编号的话：“小声一点，它们在睡觉。”去镇上走一趟，一枪都别开，带点有用的东西回来。我想知道它们到底会不会醒。", "money": 30000, "items": [["muz_sup762", 1], ["serum", 1]], "rep": 16, "ch": 8, "req_rep": 60,
		"done": "你从它们中间走过去，它们没有抬头。\n它们不恨我们。它们只是在听。"},
]

const STOCK := {
	"trader": [["a_9x18", 0], ["a_9x19", 0], ["a_762x39", 0], ["a_12ga", 0], ["a_762x54", 20], ["bandage", 0], ["painkiller", 0],
		["medkit", 0], ["splint", 0], ["water", 0], ["canned_meat", 0], ["crackers", 0], ["pm9", 0], ["toz12", 0], ["knife", 0], ["crowbar", 0], ["vsk", 10],
		["kr7", 10], ["mr3", 30], ["key_sawmill", 20], ["vest_light", 10], ["vest_heavy", 30], ["bag_small", 0], ["bag_large", 20],
		["cloth", 0], ["gunpowder", 10], ["tools", 20], ["signal_flare", 0], ["grenade", 10],
		["opt_rd", 0], ["grip_v", 0], ["grip_a", 0], ["muz_brake", 0], ["mag_pm12", 0], ["muz_choke", 0], ["stock_tac", 10],
		["mag_kr45", 10], ["mag_tube", 10], ["mag_vsk50", 20], ["muz_sup9", 20], ["opt_4x", 30], ["muz_sup762", 40], ["mag_mr10", 30],
		["bk41", 0], ["db12", 0], ["rv44", 15], ["a_11mm", 15], ["load_rv", 15], ["mag_bk71", 10], ["kr5", 45], ["a_545x39", 30], ["mag_kr5_45", 50],
		["muz_sup545", 55], ["dr10", 60], ["grip_bi", 60], ["mag_dr20", 70], ["opt_6x", 70], ["rl75", 80], ["vest_plate", 90]],
	"scientist": [["antirad", 0], ["medkit", 0], ["splint", 0], ["bandage", 0], ["gas_filter", 0], ["suit_haz", 25], ["a_9x39", 45], ["vk9", 60],
		["mag_vk30", 65], ["serum", 70]],
}


static func get_def(id: String) -> Dictionary:
	for q in MAIN:
		if q.id == id:
			return q
	for q in LIST:
		if q.id == id:
			return q
	for q in Game.contracts:
		if q.id == id:
			return q
	return {}


## How many parts a quest has (its own goal is one of them).
static func parts(q: Dictionary) -> int:
	return (q.get("pre", []) as Array).size() + 1 + (q.get("post", []) as Array).size()


## Which part is the quest's own goal.
static func core(q: Dictionary) -> int:
	return (q.get("pre", []) as Array).size()


## Part i: {} for the quest's own goal and past the end.
static func part(q: Dictionary, i: int) -> Dictionary:
	var n := core(q)
	if i < n:
		return q.pre[i] if i >= 0 else {}
	var post: Array = q.get("post", [])
	return post[i - n - 1] if i > n and i - n - 1 < post.size() else {}


## Where a quest is worked on: "forest", "town", "" (anywhere).
static func region_of(q: Dictionary) -> String:
	return str(q.get("region", "town" if q.get("needs", "") == "town" else ("forest" if q.has("pre") else "")))


static func is_main(id: String) -> bool:
	return id.begins_with("m_")


static func rep_key(giver: String) -> String:
	return "wardens" if giver in WARDENS else "institute"


## What has to be done, without the progress: "击杀 猎犬", "瓶装水", a story step's own line.
static func goal_text(q: Dictionary) -> String:
	if q.has("goal"):
		return q.goal
	match q.type:
		"kill":
			var names: Array = []
			for k in q.targets:
				var nm := Foes.name_of(k)
				if not nm in names:
					names.append(nm)
			return "击杀 " + " / ".join(names)
		"fetch":
			return "交付 " + Items.name_of(q.item)
	return str(q.get("name", ""))


static func reward_text(q: Dictionary) -> String:
	var parts: Array = []
	if int(q.money) > 0:
		parts.append("%d 资金" % int(q.money))
	for it in q.items:
		parts.append(Items.name_of(it[0]) + (" ×%d" % int(it[1]) if int(it[1]) > 1 else ""))
	if int(q.rep) > 0:
		parts.append(("守林人" if rep_key(q.giver) == "wardens" else "研究所") + "声望 +%d" % int(q.rep))
	return "、".join(parts)
