class_name Decals
extends Node2D
## Static ground decals (scatter, blood, casings). Chunked so redraw stays cheap.

const CHUNK := 256
const MAX_DYNAMIC := 900

var chunks := {}  # Vector2i -> DecalChunk
var dynamic_count := 0
var sink: Node = null  # View3D: receives decals once the 3D view is up


func _ready() -> void:
	z_index = -9


func _chunk(p: Vector2) -> DecalChunk:
	var k := Vector2i(int(floor(p.x / CHUNK)), int(floor(p.y / CHUNK)))
	if not chunks.has(k):
		var c := DecalChunk.new()
		add_child(c)
		chunks[k] = c
	return chunks[k]


func add_tex(tex_name: String, p: Vector2, rot := 0.0, mod := Color.WHITE, dynamic := true) -> void:
	if sink:
		sink.add_decal_tex(Game.tex(tex_name), p.floor(), rot, mod)
		return
	var c := _chunk(p)
	c.items.append([Game.tex(tex_name), p.floor(), rot, mod])
	if dynamic:
		dynamic_count += 1
		c.trim()
	c.queue_redraw()


func add_px(p: Vector2, col: Color, size := 1) -> void:
	if sink:
		sink.add_decal_px(p.floor(), col, size)
		return
	var c := _chunk(p)
	c.items.append([null, p.floor(), float(size), col])
	c.trim()
	c.queue_redraw()


class DecalChunk extends Node2D:
	var items: Array = []

	func trim() -> void:
		if items.size() > 500:
			items = items.slice(items.size() - 400)

	func _draw() -> void:
		for it in items:
			if it[0] == null:
				var s: float = it[2]
				draw_rect(Rect2(it[1], Vector2(s, s)), it[3])
			else:
				var t: Texture2D = it[0]
				if it[2] != 0.0:
					draw_set_transform(it[1], it[2], Vector2.ONE)
					draw_texture(t, -t.get_size() * 0.5, it[3])
					draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
				else:
					draw_texture(t, it[1] - t.get_size() * 0.5, it[3])
