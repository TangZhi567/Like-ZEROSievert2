extends RefCounted
## The same person can have a good memory and still have a job to do.
## All calendar rules use the save's day, never the computer's clock.
const WEEK := {
	"trader": [1, "今天开集，桌上最好的货我还没摆出来。帮我挑挑？"],
	"scientist": [2, "今天校台。你来得正好，听听这段杂音里有没有人声。"],
	"guard": [3, "又轮到我值长夜了。有人在门边说两句话，眼皮就没那么沉。"],
	"mechanic": [4, "今天给全营的车上油。替我扶一下车头？好，就这样。"],
	"medic": [5, "今天盘药箱。你陪我数到这儿，倒是一盒都没漏。"],
	"hunter": [6, "今天收套子。回来能有个人听我念叨两句，挺好。"],
}
const EXTRA := {
	"trader": "账已经结清了。柜台边上那包也拿走，算我的。",
	"scientist": "这是我自己那份。下次出去，记得带上。",
	"guard": "巡逻队多领了一份。我替你留着呢。",
	"hunter": "袖口又划破了？这个塞进兜里，路上用。",
	"mechanic": "剩下这几块是好料，拿去修你的车。",
	"medic": "这是我单独给你包的。别等伤重了才舍得用。",
}
const LINES := {
	"trader": {
		"cold": ["先说清楚，这回又要我替你赔什么？", "你那张欠条我还留着。说吧，什么事？"],
		"bitter": ["你说话倒是比我的秤准。回回都缺斤少两。", "拿现钱说话。你许的诺，连烟都点不着。"],
		"plain": ["守林人的买卖不赊账。要什么？", "油布底下那排是刚到的，慢慢挑。"],
		"warm": "别跟后面的人说。你常用的货，给你留在柜子下头了。",
		"close": "账本合上了。先陪我喝口热的，东西晚点再算。",
		"gift": "这味儿我认得。等收了摊，咱俩去后头坐坐。",
		"done": "货验过了，分量足。下回有这种买卖我还找你。",
	},
	"scientist": {
		"cold": ["我得重新核对你的记录。先放桌上吧。", "这次请把每一步都记下来。别又凭印象。"],
		"bitter": ["你回来了。我还以为连借口也丢在林子里了。", "实验室最稳定的数据，倒是你失约的次数。"],
		"plain": ["研究所的人不多了。你愿意帮忙吗？", "把门带上，风一吹，记录纸又要乱了。"],
		"warm": "你上次带回来的东西帮了大忙。来，看看我的新发现。",
		"close": "有一盘录音，我一直没敢给别人听。你坐近些。",
		"gift": "正缺这块零件。今晚这台老机器兴许真能开口了。",
		"done": "我会把你的名字记在报告里。这是你应得的。",
	},
	"guard": {
		"cold": ["别忙着打包票。站完这班岗，我还得去替你收尾。", "要接活就看板子，空话留给外头听。"],
		"bitter": ["门轴吱一声我都信。你开口，我得再想想。", "又来领活？这回我先把找你的人也排上。"],
		"plain": ["出门记得看一眼告示板。", "先站到灯下来，让我看清楚。"],
		"warm": "回来得正好。你不在，我换岗都不踏实。",
		"close": "远远听见脚步就知道是你。炉子上还有半壶热茶。",
		"gift": "水来得及时，喊了一早上，嗓子都冒烟了。",
		"done": "我把那张纸揭下来了。今晚能少派两个人出去。",
	},
	"hunter": {
		"cold": ["下次记得按约定走。你的脚印可不好追。", "我还在等你的回音。先说正事。"],
		"bitter": ["林子里的套索都没你会放人鸽子。", "你说走哪条路？好，那我走另一条。"],
		"plain": ["外面的脚印每天都在变。想知道哪条路能走？", "轻点儿。猎棚后头还有只没睡醒的狗。"],
		"warm": "新踩出一条小路，只在你这张地图上画过。",
		"close": "你要进林子就叫我。我习惯把后背交给你了。",
		"gift": "肉罐头！今晚能给汤里添点荤腥了。",
		"done": "林线干净多了。下趟我也能走近路了。",
	},
	"mechanic": {
		"cold": ["先别碰工具。上回的烂摊子还没收拾完。", "有事直说，我这边等不起了。"],
		"bitter": ["你那句包在我身上，比我那条断链子还松。", "这回要修什么？你的信用我可没零件修。"],
		"plain": ["这台自行车还能跑，别把它骑进水里。", "后退用脚撑，链条经不起你倒着蹬。"],
		"warm": "你那辆车我顺手调了调。来，听听这链条。",
		"close": "工具箱最底下那套是我师傅的。你要用就来拿。",
		"gift": "好钢！锉几下就能当垫片。你眼光还挺准。",
		"done": "够我把这几辆车都修好。回头来试车。",
	},
	"medic": {
		"cold": ["先坐下包扎。失约的事，等你止了血再说。", "伤会给你治，别的事我得再考虑。"],
		"bitter": ["你要是兑现承诺和受伤一样勤快，我能省不少事。", "药箱有底，你的借口倒是取不完。手伸出来。"],
		"plain": ["先把手伸出来。我不想在你的背包里找绷带。", "伤口别沾水。还缺什么药？"],
		"warm": "手给我看看。上回那道伤口，我一直惦记着。",
		"close": "外头一响枪我就往门口看。回来就好。",
		"gift": "这包东西够救个人。我帮你留一卷干净绷带。",
		"done": "空柜子总算装满了。今晚上我能睡个安稳觉。",
	},
}


static func occasion(id: String, day: int) -> bool:
	return WEEK.has(id) and posmod(day - 1, 7) + 1 == WEEK[id][0]


static func greeting(id: String, a: int, day: int, record: Dictionary, first_today: bool) -> String:
	var lines: Dictionary = LINES[id]
	var pick := posmod(day + id.length(), 2)
	var recent := (day - int(record.get("when", -10))) in [0, 1]
	var words: String
	if a <= -18:
		words = lines.bitter[pick]
	elif a < 0:
		words = lines.cold[pick]
	elif a >= 60:
		words = lines.close
	elif a >= 20:
		words = lines.warm
	else:
		words = lines.plain[pick]
	if recent:
		var job := str(record.get("job", ""))
		match str(record.get("event", "")):
			"fail":
				words += "\n「%s」那趟出了岔子。下次出发前，想想还有谁在等。" % job
			"cancel":
				words += "\n「%s」我先另找人了。下回想好了再接。" % job
			"done":
				words += "\n「%s」的事，谢了。" % job
	if first_today:
		words += "\n" + ("今天倒还记得来看我。" if a < 0 else str(WEEK[id][1]))
	return words


static func reply(id: String, kind: String, a: int) -> String:
	if a < 0 and kind == "gift":
		return "东西我收下了。别以为这样就能一笔勾销。"
	if a < 0 and kind == "done":
		return "这回总算办到了。往后也这样做给我看。"
	return LINES[id][kind]
