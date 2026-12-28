extends CanvasLayer
## Lives on the autoload, spanning both sides of the scene swap.
var panel := Control.new()
var started := 0
var stage := 0
var target := ""
var welcome := ""
var hint := ""
var draw_count := 0


func _ready() -> void:
	started = Time.get_ticks_msec()
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel.size = Game.VIEW
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.draw.connect(_paint)
	add_child(panel)
	Game.fit_full(panel)


func begin(which: String) -> void:
	target = which
	match target:
		"raid":
			welcome = Regions.info(Game.raid_region).name
			hint = "金色菱形指向主线，绿色标记指向撤离点。"
		"outskirts":
			welcome = "安全外环"
			hint = "骑车时按住 W 朝鼠标方向前进，按 S 用脚撑地后退。"
		"title":
			welcome = "守林人营地"
			hint = "按 F1 可以随时查看生存指南。"
		"ending":
			welcome = "最后的广播"
			hint = "电台的指示灯还亮着。"
		_:
			welcome = "守林人营地"
			hint = "打开地图，点选地点名称就能在脚下看到方向。"
	panel.queue_redraw()


func mark(i: int) -> void:
	stage = i
	panel.queue_redraw()


func _input(_event: InputEvent) -> void:
	if Game.entering:
		get_viewport().set_input_as_handled()


func _paint() -> void:
	draw_count += 1
	var bg := Color8(16, 21, 21)
	var ink := Color8(39, 50, 47)
	var vs := Game.view_size()
	panel.draw_rect(Rect2(Vector2.ZERO, vs), bg)
	for i in range(8, int(vs.x) + 1, 24):
		panel.draw_line(Vector2(i, 0), Vector2(i, vs.y), Color(ink, 0.27), 0.5)
	for i in range(12, int(vs.y) + 1, 24):
		panel.draw_line(Vector2(0, i), Vector2(vs.x, i), Color(ink, 0.27), 0.5)
	panel.draw_set_transform(((vs - Game.VIEW) * 0.5).floor())
	var center := Vector2(482, 151)
	for i in 13:
		var points := PackedVector2Array()
		for j in 121:
			var a := j * TAU / 120.0
			var radial := (22.0 + i * 12.0) * (1.0 + 0.13 * sin(a * 3.0 + i * 0.09) + 0.11 * cos(a * 5.0))
			var pt := center + Vector2.from_angle(a) * radial * Vector2(1.0, 0.74)
			points.append(pt)
		panel.draw_polyline(points, ink, 0.55, true)
	panel.draw_line(center - Vector2(12, 0), center + Vector2(12, 0), Kit.GOLD, 0.6)
	panel.draw_line(center - Vector2(0, 12), center + Vector2(0, 12), Kit.GOLD, 0.6)
	Kit.diamond(panel, center, 5.0, Kit.GOLD)
	Kit.text(panel, Vector2(46, 77), "GREYPINE    /    第 %d 天" % Game.day, Kit.GOLD, Kit.M, 0, true)
	Kit.text(panel, Vector2(44, 148), welcome, Kit.TXT, 24, 0, true)
	Kit.text(panel, Vector2(46, 178), hint, Kit.DIM, Kit.M)
	panel.draw_rect(Rect2(0, 265, 640, 95), bg)
	for i in 3:
		var x := 46.0 + i * 184.0
		var col := Kit.GOLD if stage == i else (Kit.GREEN if stage > i else Kit.DIM)
		panel.draw_rect(Rect2(x, 278, 177, 1), col if stage >= i else ink)
		Kit.text(panel, Vector2(x, 301), ["01    整备物资", "02    构建区域", "03    准备画面"][i], col, Kit.M, 0, true)
