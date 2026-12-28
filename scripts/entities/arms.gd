extends Node2D
## Draws the two arms (shoulder -> hand on weapon) with pixel outline.

var actor: Node


func _draw() -> void:
	if actor == null or actor.weapon == null:
		return
	var c: Color = actor.coat_col
	var dark := Color(0.06, 0.07, 0.08)
	var shade := c.darkened(0.3)
	for front in [false, true]:
		var s: Vector2 = actor.shoulder(front)
		var h: Vector2 = actor.hand_local(front)
		var s_ := s.floor()
		var h_ := h.floor()
		draw_line(s_, h_, dark, 6.0)
		draw_circle(s_, 3.0, dark)
	for front in [false, true]:
		var s: Vector2 = actor.shoulder(front)
		var h: Vector2 = actor.hand_local(front)
		var s_ := s.floor()
		var h_ := h.floor()
		var col := c if front else shade
		draw_line(s_, h_, col, 4.0)
		draw_circle(s_, 2.0, col)
