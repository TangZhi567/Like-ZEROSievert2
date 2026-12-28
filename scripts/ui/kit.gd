class_name Kit
extends RefCounted
## What all screens have in common: sizes of type, colours, panels, buttons, key caps, bars. The UI is laid out on
## 640 x 360 units and drawn at the resolution of the window, so a unit is 3 px at 1080p.

const S := 8            # counts, hints
const M := 9            # text
const L := 11           # headings
const XL := 16
const LH := 13.0        # from line to line in body text

const TXT := Color8(224, 220, 206)
const DIM := Color8(150, 149, 138)
const OFF := Color8(100, 101, 94)
const ACC := Color8(234, 144, 68)
const GREEN := Color8(130, 208, 146)
const RED := Color8(218, 88, 68)
const GOLD := Color8(240, 204, 112)
const BLUE := Color8(126, 180, 222)
const EDGE := Color(0.66, 0.68, 0.6, 0.32)
const LINE := Color(0.8, 0.82, 0.74, 0.12)

static var _soft: StyleBoxFlat
static var _wraps := {}
static var _marks: Texture2D
static var _grads := [{}, {}]


## One thin line of the screen, in units.
static func hair(n := 1.0) -> float:
	return maxf(1.0, roundf(Game.ui_scale * 0.4 * n)) / Game.ui_scale


static func snap(p: Vector2) -> Vector2:
	return (p * Game.ui_scale).round() / Game.ui_scale


# ------------------------------------------------------------------ text
static func width(s: String, sz := M, bold := false) -> float:
	return (Game.font_big if bold else Game.font).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x


## p lies on the base line. al: 0 starts there, 0.5 is centred on it, 1 ends there.
static func text(ci: CanvasItem, p: Vector2, s: String, col := TXT, sz := M, al := 0.0, bold := false) -> void:
	if al > 0.0:
		p.x -= width(s, sz, bold) * al
	ci.draw_string(Game.font_big if bold else Game.font, snap(p), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## Text in the open picture: with a dark rim.
static func rim(ci: CanvasItem, p: Vector2, s: String, col := TXT, sz := M, al := 0.0, bold := false) -> void:
	if al > 0.0:
		p.x -= width(s, sz, bold) * al
	var f: Font = Game.font_big if bold else Game.font
	p = snap(p)
	ci.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 2 if sz < XL else 3, Color(0.02, 0.02, 0.025, col.a * 0.85))
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## Lines that fit into the width; closing punctuation never starts a line.
static func wrap(s: String, w: float, sz := M) -> Array:
	var key := "%s|%d|%d" % [s, int(w * 4.0), sz]
	if _wraps.has(key):
		return _wraps[key]
	var out := []
	for para in s.split("\n"):
		var line := ""
		for ch in para:
			if width(line + ch, sz) > w and not ch in "，。、；：！？）」』…%”":
				out.append(line)
				line = ""
			line += ch
		out.append(line)
	if _wraps.size() > 400:
		_wraps.clear()
	_wraps[key] = out
	return out


# ------------------------------------------------------------------ small shapes
# Pieces of assets/ui/marks.png (tools/gen_marks.py). draw_circle, draw_arc and draw_polygon make new buffers on the graphics
# card at every call; drawn anew every frame they were the most expensive part of the HUD.

## The piece src, so that its point org (px from its corner) lies on c. k: units per px of the picture.
static func _piece(ci: CanvasItem, src: Rect2, org: Vector2, c: Vector2, k: float, col: Color, ang := 0.0) -> void:
	if _marks == null:
		_marks = load("res://assets/ui/marks.png")
	if ang == 0.0:
		ci.draw_texture_rect_region(_marks, Rect2(c - org * k, src.size * k), src, col)
	else:
		ci.draw_set_transform(c, ang, Vector2(k, k))
		ci.draw_texture_rect_region(_marks, Rect2(-org, src.size), src, col)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r * Game.ui_scale < 7.0:
		_piece(ci, Rect2(944, 80, 32, 32), Vector2(16, 16), c, r / 12.0, col)
	else:
		_piece(ci, Rect2(0, 0, 128, 128), Vector2(64, 64), c, r / 56.0, col)


static func arrow(ci: CanvasItem, c: Vector2, d: Vector2, r: float, col: Color) -> void:
	_piece(ci, Rect2(128, 0, 128, 128), Vector2(64, 64), c, r / 56.0, col, d.angle())


static func diamond(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	_piece(ci, Rect2(256, 0, 128, 128), Vector2(64, 64), c, r / 56.0, col)


## Over a friend's head: the point of it is 1 unit below c.
static func chevron(ci: CanvasItem, c: Vector2, col: Color) -> void:
	_piece(ci, Rect2(384, 0, 128, 128), Vector2(64, 64), c, 1.0 / 16.0, col)


## Broad ring, r: the middle of the band.
static func ring(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	_piece(ci, Rect2(512, 0, 128, 128), Vector2(64, 64), c, r / 48.0, col)


## Ring that fills up clockwise from the top (f: 0..1).
static func ring_part(ci: CanvasItem, c: Vector2, r: float, f: float, col: Color) -> void:
	var i := clampi(int(f * 24.0), 0, 23)
	_piece(ci, Rect2(i % 8 * 128, 128 + i / 8 * 128, 128, 128), Vector2(64, 64), c, r / 48.0, col)


## Arc about c in the direction ang, where a hit came from.
static func hit_arc(ci: CanvasItem, c: Vector2, ang: float, a: float) -> void:
	_piece(ci, Rect2(640, 0, 256, 72), Vector2(128, 306), c, 1.0 / 6.0, Color(1, 1, 1, a), ang + PI * 0.5)


## Thin arc on the radius r about c.
static func arc(ci: CanvasItem, c: Vector2, r: float, ang: float, col: Color) -> void:
	_piece(ci, Rect2(640, 80, 256, 48), Vector2(128, 395.0 + (r - 38.0) * 10.0), c, 0.1, col, ang + PI * 0.5)


# ------------------------------------------------------------------ surfaces
## From colour a to colour b, down or to the right: a little picture for every pair of colours.
static func grad(ci: CanvasItem, r: Rect2, a: Color, b: Color, down := true) -> void:
	var m := maxf(a.a, b.a)
	if m < 0.003 or r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	a.a /= m
	b.a /= m
	var d: Dictionary = _grads[0 if down else 1]
	var key := (a.to_rgba32() << 32) | b.to_rgba32()
	var t: Texture2D = d.get(key)
	if t == null:
		if d.size() > 300:
			d.clear()
		var img := Image.create(1 if down else 32, 32 if down else 1, false, Image.FORMAT_RGBA8)
		for i in 32:
			img.set_pixel(0 if down else i, i if down else 0, a.lerp(b, (i + 0.5) / 32.0))
		t = ImageTexture.create_from_image(img)
		d[key] = t
	ci.draw_texture_rect(t, r, false, Color(1, 1, 1, m))


static func frame(ci: CanvasItem, r: Rect2, col := EDGE, n := 1.0) -> void:
	var h := hair(n)
	var a := snap(r.position)
	var z := snap(r.end)
	ci.draw_rect(Rect2(a.x, a.y, z.x - a.x, h), col)
	ci.draw_rect(Rect2(a.x, z.y - h, z.x - a.x, h), col)
	ci.draw_rect(Rect2(a.x, a.y + h, h, z.y - a.y - h * 2.0), col)
	ci.draw_rect(Rect2(z.x - h, a.y + h, h, z.y - a.y - h * 2.0), col)


static func hline(ci: CanvasItem, x0: float, x1: float, y: float, col := LINE) -> void:
	ci.draw_rect(Rect2(snap(Vector2(x0, y)), Vector2(x1 - x0, hair())), col)


static func shadow(ci: CanvasItem, r: Rect2, a := 0.5) -> void:
	if _soft == null:
		_soft = StyleBoxFlat.new()
		_soft.draw_center = false
		_soft.shadow_size = 7
		_soft.shadow_offset = Vector2(0, 2)
	_soft.shadow_color = Color(0, 0, 0, a)
	ci.draw_style_box(_soft, r)


## Window of a screen.
static func panel(ci: CanvasItem, r: Rect2, a := 0.94) -> void:
	shadow(ci, r, 0.45 * a)
	grad(ci, r, Color(0.082, 0.088, 0.088, a), Color(0.043, 0.047, 0.049, a))
	frame(ci, r)
	var c := Color(0.86, 0.84, 0.74, 0.55 * a)        # corners
	var h := hair(1.6)
	var p := snap(r.position)
	var q := snap(r.end)
	for x: float in [0.0, 1.0]:
		for y: float in [0.0, 1.0]:
			ci.draw_rect(Rect2(p.x if x == 0.0 else q.x - 5.0, p.y if y == 0.0 else q.y - h, 5.0, h), c)
			ci.draw_rect(Rect2(p.x if x == 0.0 else q.x - h, p.y if y == 0.0 else q.y - 5.0, h, 5.0), c)


## Part of a window: darker, sunk in.
static func well(ci: CanvasItem, r: Rect2, col := EDGE) -> void:
	grad(ci, r, Color(0.018, 0.02, 0.021, 0.75), Color(0.05, 0.054, 0.054, 0.6))
	frame(ci, r, Color(col, col.a * 0.8))


## Title bar at the top of a window; returns the y below it.
static func head(ci: CanvasItem, r: Rect2, title: String, note := "", col := TXT, note_col := DIM) -> float:
	grad(ci, Rect2(r.position + Vector2(0.4, 0.4), Vector2(r.size.x - 0.8, 17)), Color(ACC, 0.11), Color(ACC, 0.0), false)
	ci.draw_rect(Rect2(r.position + Vector2(0, 4), Vector2(1.6, 9)), ACC)
	text(ci, r.position + Vector2(7, 12.6), title, col, L, 0.0, true)
	if note != "":
		text(ci, Vector2(r.end.x - 7, r.position.y + 12.2), note, note_col, M, 1.0)
	hline(ci, r.position.x, r.end.x, r.position.y + 17.4)
	return r.position.y + 18.0


## Dark plate behind something in the open picture.
static func plate(ci: CanvasItem, r: Rect2, a := 1.0, col := EDGE) -> void:
	grad(ci, r, Color(0.07, 0.075, 0.075, 0.74 * a), Color(0.035, 0.038, 0.04, 0.74 * a))
	frame(ci, r, Color(col, col.a * 0.85 * a))


static func row(ci: CanvasItem, r: Rect2, sel: bool, hov: bool) -> void:
	if sel:
		grad(ci, r, Color(ACC, 0.26), Color(ACC, 0.05), false)
		ci.draw_rect(Rect2(r.position, Vector2(1.4, r.size.y)), ACC)
	elif hov:
		grad(ci, r, Color(1, 1, 1, 0.085), Color(1, 1, 1, 0.02), false)


static func bar(ci: CanvasItem, r: Rect2, k: float, col: Color, a := 1.0) -> void:
	ci.draw_rect(r.grow(hair()), Color(0, 0, 0, 0.62 * a))
	ci.draw_rect(r, Color(col.darkened(0.8), 0.8 * a))
	if k > 0.0:
		var c := Color(col, col.a * a)
		grad(ci, Rect2(r.position, Vector2(r.size.x * minf(k, 1.0), r.size.y)), c.lightened(0.16), c.darkened(0.22))


static func scroll(ci: CanvasItem, x: float, y: float, h: float, first: int, shown: int, total: int) -> void:
	if total <= shown:
		return
	ci.draw_rect(Rect2(x, y, 1.6, h), Color(1, 1, 1, 0.06))
	ci.draw_rect(Rect2(x, y + h * first / total, 1.6, h * shown / total), Color(0.86, 0.8, 0.66, 0.5))


# ------------------------------------------------------------------ keys and buttons
## Left end, stretched middle and right end of a key cap (x: where it is in the picture).
static func _cap3(ci: CanvasItem, r: Rect2, x: float, col: Color) -> void:
	if _marks == null:
		_marks = load("res://assets/ui/marks.png")
	var e := r.size.y * 20.0 / 62.0
	ci.draw_texture_rect_region(_marks, Rect2(r.position, Vector2(e, r.size.y)), Rect2(x, 0, 20, 62), col)
	ci.draw_texture_rect_region(_marks, Rect2(r.position + Vector2(e, 0), Vector2(r.size.x - e * 2.0, r.size.y)), Rect2(x + 20, 0, 24, 62), col)
	ci.draw_texture_rect_region(_marks, Rect2(Vector2(r.end.x - e, r.position.y), Vector2(e, r.size.y)), Rect2(x + 44, 0, 20, 62), col)


static func cap(ci: CanvasItem, p: Vector2, key: String, col := TXT) -> float:
	var w := maxf(width(key, S) + 5.0, 10.0)
	var r := Rect2(snap(Vector2(p.x, p.y - 8.2)), Vector2(w, 10.4))
	_cap3(ci, r, 896, Color(0.09, 0.095, 0.095, 0.94 * col.a))
	_cap3(ci, r, 960, Color(col.darkened(0.3), 0.55 * col.a))
	text(ci, Vector2(r.get_center().x, p.y - 0.3), key, col, S, 0.5)
	return w


## "key what it does, key ..." in one line; returns its width.
static func keys(ci: CanvasItem, p: Vector2, list: Array, al := 0.0, col := DIM) -> float:
	var total := -9.0
	for q: Array in list:
		total += maxf(width(q[0], S) + 5.0, 10.0) + 3.0 + width(q[1], S) + 9.0
	var x := p.x - total * al
	for q: Array in list:
		x += cap(ci, Vector2(x, p.y), q[0], Color(TXT, 0.85 * col.a)) + 3.0
		text(ci, Vector2(x, p.y), q[1], col, S)
		x += width(q[1], S) + 9.0
	return total


## Key and label on a plate, centred over something in the world.
static func prompt(ci: CanvasItem, at: Vector2, key: String, label: String, col := TXT, a := 1.0) -> void:
	var kw := maxf(width(key, S) + 5.0, 10.0)
	var w := kw + 4.0 + width(label)
	var r := Rect2(at.x - w * 0.5 - 4.0, at.y - 11.5, w + 8.0, 15.0)
	plate(ci, r, a)
	cap(ci, Vector2(r.position.x + 4.0, at.y - 0.6), key, Color(ACC, a))
	text(ci, Vector2(r.position.x + 8.0 + kw, at.y - 0.6), label, Color(col, a))


static func button(ci: CanvasItem, r: Rect2, label: String, key: String, col: Color, hov: bool, on := true) -> void:
	var c := col if on else OFF
	grad(ci, r, Color(c, 0.3 if hov and on else 0.16), Color(c, 0.12 if hov and on else 0.05))
	frame(ci, r, Color(c, 0.9 if hov and on else 0.5), 1.2)
	var kw := maxf(width(key, S) + 5.0, 10.0) if key != "" else 0.0
	var w := width(label) + (kw + 4.0 if key != "" else 0.0)
	var x := r.get_center().x - w * 0.5
	var y := r.get_center().y + 3.3
	if key != "":
		cap(ci, Vector2(x, y), key, c)
		x += kw + 4.0
	text(ci, Vector2(x, y), label, TXT if on else OFF)
