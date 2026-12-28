class_name Dialog
extends Control
## A window with a title, perhaps somebody who speaks, text and a list of answers [label, callable, enabled, colour]. It
## is as high as the text needs; `rect` gives its width and where the middle of it lies.

signal closed

const TXT := Kit.TXT
const DIM := Kit.DIM
const ACC := Kit.ACC
const GREEN := Kit.GREEN

var title := ""
var body := ""
var options: Array = []  # [label, Callable, enabled(bool), color(optional)]
var rect := Rect2(150, 60, 340, 240)
var hover := -1
var cursor := -1
var first_line := 0
var line_count := 0
var shown := 0
var mouse := Vector2.ZERO
var portrait := ""                 # who speaks (a kind of People3D)
var locked := false  # cannot be closed, only answered
const OPT := 17.0    # height of an answer


func _ready() -> void:
	size = Game.VIEW
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Game.theme
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.ui("ui_open")


func set_content(t: String, b: String, opts: Array) -> void:
	title = t
	body = b
	options = opts
	hover = -1
	cursor = -1
	first_line = 0
	shown = 0
	line_count = 0
	if title != "" or body != "":
		var mid := rect.get_center()
		var fixed := 59.0 + options.size() * OPT
		line_count = _lines().size()
		shown = mini(line_count, maxi(1, floori((Game.VIEW.y - 16.0 - fixed) / Kit.LH)))
		rect.size.y = fixed + maxf(shown * Kit.LH, 68.0 if portrait != "" else 0.0)
		rect.position.y = clampf(mid.y - rect.size.y * 0.5, 8.0, maxf(8.0, Game.VIEW.y - 8.0 - rect.size.y))
	queue_redraw()


## Text left of the frame of whoever speaks.
func _text_x() -> float:
	return rect.position.x + (72.0 if portrait != "" else 12.0)


## [text, colour]; a line may start with ~ + ! * for dim, good, bad, important.
func _lines() -> Array:
	var out := []
	for para in body.split("\n"):
		var col := TXT
		if para != "" and para[0] in "~+!*":
			col = {"~": DIM, "+": GREEN, "!": Color8(222, 98, 76), "*": Kit.GOLD}[para[0]]
			para = para.substr(1)
		for l in Kit.wrap(para, rect.end.x - 12.0 - _text_x()):
			out.append([l, col])
	return out


func close() -> void:
	closed.emit()
	queue_free()


func _option_rect(i: int) -> Rect2:
	return Rect2(rect.position.x + 8, rect.end.y - 24 - (options.size() - i) * OPT, rect.size.x - 16, OPT - 1.0)


func _option_at(p: Vector2) -> int:
	for i in options.size():
		if _option_rect(i).has_point(p):
			return i
	return -1


func _move_cursor(step: int) -> void:
	var from := hover if hover >= 0 else cursor
	if from < 0 and step < 0:
		from = 0
	for j in options.size():
		var i := posmod(from + (j + 1) * step, options.size())
		if options[i].size() <= 2 or options[i][2]:
			cursor = i
			hover = -1
			Sfx.ui("ui_pick", -8.0)
			queue_redraw()
			break


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = event.position
		hover = _option_at(mouse)
		if hover >= 0:
			cursor = -1
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			choose(_option_at(event.position))
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			first_line = clampi(first_line + (2 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -2), 0, line_count - shown)
			queue_redraw()
	if not (event is InputEventKey):
		accept_event()   # keys stay free for _input and global keys (F11)


## Keys are read in _input, before the GUI, so a control that happens to hold focus can never swallow
## Esc / E / Tab / 1-9 (Tab is also Godot's own "focus next" key).
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if not event.is_pressed() or event.is_echo() or is_queued_for_deletion():
		return
	if event.is_action("pause") or event.is_action("interact") or event.is_action("inventory"):
		if not locked:
			close()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		first_line = clampi(first_line + (shown if event.physical_keycode == KEY_PAGEDOWN else -shown), 0, line_count - shown)
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode in [KEY_UP, KEY_DOWN]:
		_move_cursor(1 if event.physical_keycode == KEY_DOWN else -1)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if hover >= 0 or cursor >= 0:
			choose(hover if hover >= 0 else cursor)
		else:
			_move_cursor(1)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		choose(event.physical_keycode - KEY_1)
		get_viewport().set_input_as_handled()


func choose(i: int) -> void:
	if i < 0 or i >= options.size():
		return
	var o: Array = options[i]
	if o.size() > 2 and not o[2]:
		Sfx.ui("ui_error")
		return
	Sfx.ui("click")
	var cb: Callable = o[1]
	cb.call()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Game.VIEW), Color(0.01, 0.012, 0.014, 0.5))
	Kit.panel(self, rect)
	Kit.head(self, rect, title, "滚轮 / PgUp PgDn    %d–%d / %d" % [first_line + 1, first_line + shown, line_count] if line_count > shown else "")
	if portrait != "":
		Icons.portrait(self, portrait, Rect2(rect.position + Vector2(10, 25), Vector2(52, 66)))
	var lines := _lines().slice(first_line, first_line + shown)
	if shown < line_count:
		Kit.scroll(self, rect.end.x - 6, rect.position.y + 23, shown * Kit.LH, first_line, shown, line_count)
	for i in lines.size():
		Kit.text(self, Vector2(_text_x(), rect.position.y + 33 + i * Kit.LH), lines[i][0], lines[i][1])
	if not options.is_empty():
		Kit.hline(self, rect.position.x + 8, rect.end.x - 8, _option_rect(0).position.y - 3.5)
	for i in options.size():
		var r := _option_rect(i)
		var o: Array = options[i]
		var en: bool = o[2] if o.size() > 2 else true
		var col: Color = (o[3] if o.size() > 3 else TXT) if en else Kit.OFF
		Kit.row(self, r, (i == hover or i == cursor) and en, false)
		var kw := Kit.cap(self, r.position + Vector2(6, 11.6), str(i + 1), col)
		Kit.text(self, r.position + Vector2(11 + kw, 11.6), o[0], col)
	Kit.hline(self, rect.position.x + 10, rect.end.x - 10, rect.end.y - 21)
	var tips := [["↑↓", "选择"], ["Enter", "确认"]]
	if not locked:
		tips.append(["Esc", "返回"])
	Kit.keys(self, Vector2(rect.end.x - 12, rect.end.y - 7), tips, 1.0)
