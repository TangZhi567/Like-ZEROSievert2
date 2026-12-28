class_name WallRow
extends Node2D
## Draws one row of wall cells (pseudo-3D: raised top face + front face). Positioned at the row's
## bottom edge so y-sorting occludes actors correctly.

const C := 16
const HGT := 12  # wall height in px

var map: MapData
var row := 0
var cells: Array = []  # x indices
var atlas: Texture2D
var seed_ := 0


func _draw() -> void:
	var dark := Color(0.06, 0.07, 0.08)
	for cx in cells:
		var mat: int = map.wall_at(Vector2i(cx, row))
		var x: float = cx * C
		var y_top: float = -C - HGT       # relative to node (row bottom)
		var v := int(abs(hash(Vector2i(cx, row + seed_)))) % 4
		var below := map.wall_at(Vector2i(cx, row + 1)) >= 0
		var above := map.wall_at(Vector2i(cx, row - 1)) >= 0
		var left := map.wall_at(Vector2i(cx - 1, row)) >= 0
		var right := map.wall_at(Vector2i(cx + 1, row)) >= 0
		# front face (only if nothing below)
		if not below:
			var fv := 4 + (int(abs(hash(Vector2i(row, cx)))) % 4)
			draw_texture_rect_region(atlas, Rect2(x, -HGT, C, HGT), Rect2(fv * C, mat * C, C, HGT))
			# outline bottom & sides of the front face
			draw_rect(Rect2(x, -1, C, 1), dark)
			if not left:
				draw_rect(Rect2(x, -HGT, 1, HGT), dark)
			if not right:
				draw_rect(Rect2(x + C - 1, -HGT, 1, HGT), dark)
		# top face
		draw_texture_rect_region(atlas, Rect2(x, y_top, C, C), Rect2(v * C, mat * C, C, C))
		var hl := Color(1, 1, 1, 0.12)
		if not above:
			draw_rect(Rect2(x, y_top, C, 1), dark)
			draw_rect(Rect2(x, y_top + 1, C, 1), hl)
		if not left:
			draw_rect(Rect2(x, y_top, 1, C), dark)
			draw_rect(Rect2(x + 1, y_top + 1, 1, C - 1), hl)
		if not right:
			draw_rect(Rect2(x + C - 1, y_top, 1, C), dark)
		if not below:
			draw_rect(Rect2(x, y_top + C - 1, C, 1), Color(0, 0, 0, 0.25))
