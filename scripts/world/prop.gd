class_name Prop
extends Node2D
## Static sprite prop. Trees fade when the player stands behind the canopy.

var sprite: Sprite2D
var fade_rect := Rect2()
var fade := false
var raid: Node
var sway := 0.0
var _t := 0.0


func setup(tex_name: String, origin_override := Vector2.INF) -> void:
	sprite = Sprite2D.new()
	sprite.texture = Game.tex(tex_name)
	sprite.centered = false
	var o := Game.mv(tex_name, "origin", sprite.texture.get_size() * Vector2(0.5, 1.0))
	if origin_override != Vector2.INF:
		o = origin_override
	sprite.offset = -o
	add_child(sprite)


func _process(delta: float) -> void:
	if not fade or raid == null or raid.player == null or raid.view3d != null:     # the 3D view draws trees of its own
		set_process(false)
		return
	var p: Vector2 = raid.player.global_position
	var r := Rect2(global_position + fade_rect.position, fade_rect.size)
	var target := 0.45 if r.has_point(p) and p.y < global_position.y else 1.0
	if raid.player.global_position.distance_squared_to(global_position) > 200 * 200:
		target = 1.0
	sprite.modulate.a = move_toward(sprite.modulate.a, target, delta * 3.0)
	if sway > 0.0:
		_t += delta
		sprite.skew = sin(_t * 0.9 + global_position.x * 0.01) * sway
