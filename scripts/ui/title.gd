extends Dialog
## Title screen: continue / new game / quit. Drawn over the camp at night.

var t := 0.0
var backdrop := false   # the 3D camp is rendered behind the menu
var asking := false     # "there is a save already, really?" instead of the menu


func _ready() -> void:
	super._ready()
	Game.quality_changed.connect(_menu)   # the saved quality is only read after this (Game._load_video)
	rect = Rect2(250, 206, 140, 92)
	_menu()
	Sfx.ambience("amb_forest", -14.0)


func _menu() -> void:
	asking = false
	var opts := []
	if Game.has_save():
		opts.append(["继续", func(): _start(true), true])
	opts.append(["新的开始", func(): _ask() if Game.has_save() else _start(false), true])
	opts.append(["画质：%s" % Game.quality_name(), func():
		Game.cycle_quality()
		Sfx.ui("ui_pick"), true])
	opts.append(["退出", Game.quit_game, true])
	set_content("", "", opts)


## The way back lies where "new game" was, so a double click or the key pressed twice does no harm.
func _ask() -> void:
	asking = true
	set_content("", "", [["重新开始", func(): _start(false), true], ["返回", _menu, true]])
	cursor = 1


## Esc, E and Tab go one step back. There is nothing behind this menu, so it never closes.
func close() -> void:
	if asking:
		_menu()


func _start(cont: bool) -> void:
	if cont:
		if not Game.load_game():          # it went bad since the title came up: say so, do not start anew
			_menu()
			return
	else:
		Game.put_save_aside()
		Game.new_game()
		Game.save_game()
	Game.save_note = ""
	Main.next = "hub"
	Game.change_scene("res://scenes/main.tscn")


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		choose(event.physical_keycode - KEY_1)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	var full := Game.screen_rect(self)
	if backdrop:
		_draw_backdrop_overlay()
	else:
		Kit.grad(self, full, Color8(38, 46, 52), Color8(8, 10, 11))
	_draw_menu()


func _draw_backdrop_overlay() -> void:
	var full := Game.screen_rect(self)
	var fade: float = clamp(1.0 - t / 1.5, 0.0, 1.0)
	draw_rect(full, Color(0.02, 0.025, 0.03, max(fade, 0.2)))
	_grad(Rect2(full.position.x, full.position.y, full.size.x, 150), 0.72, 0.0, true)
	_grad(Rect2(full.position.x, full.end.y - 98, full.size.x, 98), 0.0, 0.88, true)
	var ew := clampf(full.size.x * 0.26, 150.0, 320.0)
	_grad(Rect2(full.position.x, full.position.y, ew, full.size.y), 0.5, 0.0, false)
	_grad(Rect2(full.end.x - ew, full.position.y, ew, full.size.y), 0.0, 0.5, false)


## Dark veil that fades smoothly from a to b (down the rect or across it).
func _grad(r: Rect2, a: float, b: float, down: bool) -> void:
	var ca := Color(0.02, 0.025, 0.03, a)
	var cb := Color(0.02, 0.025, 0.03, b)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([ca, ca, cb, cb] if down else [ca, cb, cb, ca]))


func _draw_menu() -> void:
	var a := clampf((t - 0.3) / 1.2, 0.0, 1.0)
	var dim := Color(0.01, 0.012, 0.014)          # calm behind the words
	Kit.grad(self, Rect2(150, 0, 170, 360), Color(dim, 0.0), Color(dim, 0.62 * a), false)
	Kit.grad(self, Rect2(320, 0, 170, 360), Color(dim, 0.62 * a), Color(dim, 0.0), false)
	Kit.rim(self, Vector2(320, 122), "灰 松 林", Color(0.93, 0.89, 0.78, a), 50, 0.5, true)
	Kit.rim(self, Vector2(320, 143), "G R E Y P I N E", Color(ACC, a), Kit.L, 0.5)
	for i in options.size():
		var r := _option_rect(i)
		var on := i == hover or i == cursor
		if on:
			Kit.grad(self, Rect2(r.position, Vector2(r.size.x * 0.5, r.size.y)), Color(ACC, 0.0), Color(ACC, 0.3), false)
			Kit.grad(self, Rect2(r.position + Vector2(r.size.x * 0.5, 0), Vector2(r.size.x * 0.5, r.size.y)), Color(ACC, 0.3), Color(ACC, 0.0), false)
		Kit.rim(self, Vector2(320, r.position.y + 14.4), options[i][0], Color(TXT if on else Color8(196, 192, 178), a), Kit.L, 0.5, on)
	var c := Color(0.72, 0.71, 0.65, a)
	if asking:
		Kit.rim(self, Vector2(320, 176), "已经有一份存档：第 %d 天，%d 级，资金 %d" % [Game.day, Game.level, Game.money], Color(TXT, a), Kit.M, 0.5)
		Kit.rim(self, Vector2(320, 191), "重新开始的话，旧存档会改名为 save_old.json，留在存档文件夹里。", c, Kit.M, 0.5)
	elif Game.save_note != "":
		Kit.rim(self, Vector2(320, 316), Game.save_note, Color(Kit.GOLD, a), Kit.M, 0.5)
	Kit.keys(self, Vector2(320, 333), [["WASD", "移动"], ["左键", "射击"], ["右键", "机瞄"], ["Shift", "冲刺"], ["Ctrl", "慢走"], ["R", "换弹"], ["G", "手雷"], ["V", "近战/枪托"], ["F", "手电"]], 0.5, c)
	Kit.keys(self, Vector2(320, 347), [["E", "互动"], ["Tab", "背包"], ["K", "技能"], ["J", "任务"], ["M", "地图"], ["Z/C", "转镜头"], ["Esc", "暂停"], ["F11", "全屏"]], 0.5, c)


func _option_rect(i: int) -> Rect2:
	return Rect2(rect.position.x, rect.position.y + i * 24.0, rect.size.x, 20.0)
