extends Control
## The end of the story: the camp in the evening, a few lines that come one after the other, then what the player did.

const TEXTS := {
	"truth": ["凌晨三点，所有频率上同时响起一个女人的声音。",
		"她念了四千一百一十三个编号。然后是名字。",
		"第四天，隧道那头传来了发动机的声音。外面的人来了。",
		"第六天，他们关掉了白塔。镇上的人倒在雪里，像是终于睡着了。",
		"林博士去了镇上，带着那份名单，一个一个地对。",
		"你还留在第四林场。总得有人带路。"],
	"silence": ["开关落下去的时候，镇上所有的脚步声都停了。",
		"没有人再叫它们的名字。雪盖住了街道，也盖住了它们。",
		"外面的人只知道，第四林场北边有一座塔，某天夜里熄了灯。",
		"林博士把硬盘放进篝火，看着它烧完，一句话也没有说。",
		"凌晨三点，收音机里只剩下风声。",
		"那是你很久以来睡得最好的一夜。"],
}
const TITLES := {"truth": "四 千 一 百 一 十 三 个 名 字", "silence": "风 声"}
const LINE_T := 4.2

var t := 0.0
var kind := "truth"
var lines: Array = []
var page := 0        # 0 text, 1 figures


func _ready() -> void:
	size = Game.VIEW
	theme = Game.theme
	mouse_filter = Control.MOUSE_FILTER_STOP
	kind = Story.ending() if TEXTS.has(Story.ending()) else "truth"
	lines = TEXTS[kind].duplicate()
	if Game.last_result.has("success") and not Game.last_result.success:
		lines.push_front("你没能赶上卡车，随身装备全丢了。塔上的选择已经生效。")
	Sfx.ambience("amb_forest", -12.0)
	Sfx.ui("radio", -8.0)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_pressed() and not event.is_echo() and not event.is_action("fullscreen"):
		advance()
		get_viewport().set_input_as_handled()


func advance() -> void:
	if t < 0.8:
		return
	if page == 0:
		var all := 1.5 + lines.size() * LINE_T
		if t < all:
			t = all          # first key: show everything at once
		else:
			page = 1
			t = 0.0
			Sfx.ui("ui_open")
	elif t > 1.2:
		Game.flags["ending_seen"] = true
		Game.save_game()
		Main.next = "hub"
		Game.change_scene("res://scenes/main.tscn")


func _tc(y: float, s: String, col: Color, sz := Kit.L) -> void:
	Kit.rim(self, Vector2(320, y), s, col, sz, 0.5, sz > Kit.L)


func _draw() -> void:
	var dark := 1.0 - 0.45 * clampf(t / 3.0, 0.0, 1.0) if page == 0 else 0.62
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.015, 0.018, 0.024, dark))
	Kit.grad(self, Rect2(0, 0, 640, 60), Color(0, 0, 0, 0.95), Color(0, 0, 0, 0))
	Kit.grad(self, Rect2(0, 300, 640, 60), Color(0, 0, 0, 0), Color(0, 0, 0, 0.95))
	if page == 0:
		for i in lines.size():
			var a := clampf((t - 1.5 - i * LINE_T) / 1.4, 0.0, 1.0)
			if a > 0.0:
				_tc(108.0 + i * 27.0, lines[i], Color(0.88, 0.85, 0.76, a))
		if t > 1.5 + lines.size() * LINE_T and int(t * 1.6) % 2 == 0:
			_tc(318.0, "按任意键继续", Color(0.6, 0.58, 0.52))
		return
	var k := clampf(t / 0.8, 0.0, 1.0)
	_tc(96.0, TITLES[kind], Color(0.94, 0.78, 0.38, k), 24)
	_tc(120.0, "结局 · " + ("广播真相" if kind == "truth" else "关闭白塔"), Color(0.75, 0.72, 0.64, k))
	var s: Dictionary = Game.stats
	var h := int(Game.play_time / 3600.0)
	var m := int(fmod(Game.play_time, 3600.0) / 60.0)
	var rows := ["第 %d 天 · 行动 %d 次 · 撤离 %d 次 · 阵亡 %d 次" % [Game.day, Game.raids, int(s.extracts), int(s.deaths)],
		"击倒 %d 人 · 变异体与猎犬 %d 只" % [int(s.kills), int(s.hounds)],
		"完成委托 %d 个 · 悬赏 %d 个 · 等级 %d" % [Game.quests_done.filter(func(q): return not Quests.is_main(q)).size(), int(s.get("contracts", 0)), Game.level],
		"游戏时间 %d 小时 %d 分" % [h, m]]
	for i in rows.size():
		var a := clampf((t - 0.6 - i * 0.35) / 0.6, 0.0, 1.0)
		_tc(160.0 + i * 20.0, rows[i], Color(0.86, 0.84, 0.76, a))
	_tc(262.0, "灰 松 林", Color(0.88, 0.84, 0.7, clampf((t - 2.0) / 1.0, 0.0, 1.0)))
	_tc(280.0, "营地的日子还在继续。委托、悬赏和两张地图都还开着。", Color(0.6, 0.58, 0.52, clampf((t - 2.4) / 1.0, 0.0, 1.0)))
	if t > 3.0 and int(t * 1.6) % 2 == 0:
		_tc(318.0, "按任意键回到营地", Color(0.6, 0.58, 0.52))
