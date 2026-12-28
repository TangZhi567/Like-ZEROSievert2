class_name Rain
extends Node2D
## Screen-wrapped rain streaks + tiny splashes, drawn in world space around the camera.

const N := 260
const VEL := Vector2(-55, 430)
var cam: Camera2D
var drops := PackedVector2Array()
var depth := PackedFloat32Array()
var splashes: Array = []  # [pos, t]
var area := Vector2(700, 420)
var snow := false          # the town: slow flakes instead of streaks, no splashes
var t := 0.0


func _ready() -> void:
	z_index = 60
	for i in N:
		drops.append(Vector2(randf() * area.x, randf() * area.y))
		depth.append(randf_range(0.6, 1.0))


func _process(delta: float) -> void:
	if snow:
		t += delta
		for i in N:
			drops[i] += Vector2(-20.0 + 16.0 * sin(t * 0.9 + i * 1.7), 46.0) * depth[i] * delta
			if drops[i].y > area.y:
				drops[i] = Vector2(randf() * area.x, drops[i].y - area.y)
			drops[i].x = fposmod(drops[i].x, area.x)
		queue_redraw()
		return
	for i in N:
		drops[i] += VEL * depth[i] * delta
		if drops[i].y > area.y:
			drops[i].y -= area.y
			drops[i].x = randf() * area.x
		if drops[i].x < 0:
			drops[i].x += area.x
	var tl := _tl()
	for k in 3:
		if randf() < 0.9:
			splashes.append([tl + Vector2(randf() * 640, randf() * 360).floor(), 0.16])
	for s in splashes:
		s[1] -= delta
	splashes = splashes.filter(func(s): return s[1] > 0.0)
	queue_redraw()


func _tl() -> Vector2:
	return (cam.get_screen_center_position() - Vector2(320, 180)).floor() if cam else Vector2.ZERO


func _draw() -> void:
	var tl := _tl() - Vector2(30, 30)
	if snow:
		for i in N:
			var q := (tl + drops[i]).floor()
			var s := 2.0 if depth[i] > 0.9 else 1.0
			draw_rect(Rect2(q, Vector2(s, s)), Color(0.9, 0.93, 0.98, 0.85 * depth[i]))
		return
	var col := Color(0.74, 0.8, 0.92, 0.5)
	for i in N:
		var p := (tl + drops[i]).floor()
		var l := 6.0 * depth[i]
		draw_line(p, p + VEL.normalized() * l, Color(col, col.a * depth[i]), 1.0)
	for s in splashes:
		var p: Vector2 = s[0]
		var a: float = s[1] / 0.16
		var c := Color(0.8, 0.85, 0.95, 0.45 * a)
		draw_rect(Rect2(p + Vector2(-2, 0), Vector2(1, 1)), c)
		draw_rect(Rect2(p + Vector2(2, 0), Vector2(1, 1)), c)
		draw_rect(Rect2(p + Vector2(0, -1), Vector2(1, 1)), c)
