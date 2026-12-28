class_name LootBox
extends Node2D
## A lootable container (crate, cabinet, corpse). Holds an Inventory.

var inv: Inventory
var kind := "crate"
var title := "箱子"
var searched := false
# A shallow snapshot keeps the same undiscovered items when earlier ones
# are taken or the player closes the box to deal with danger.
var search_started := false
var unseen: Array = []
var search_elapsed := 0.0
var search_time := 0.8
var sprite: Sprite2D
var highlight := 0.0:
	set(v):
		highlight = v
		set_process(v > 0.0)
var actor: Node = null  # for corpses
var tex_name := ""
var key_id := ""  # required key item (locked until opened once)
var foot := Vector2.ZERO   # furniture, cars: footprint in px, can be opened from every side


func setup(tex_name_: String, kind_: String, inv_: Inventory) -> void:
	kind = kind_
	inv = inv_
	tex_name = tex_name_
	if tex_name != "":
		sprite = Sprite2D.new()
		sprite.texture = Game.tex(tex_name)
		sprite.centered = false
		sprite.offset = -Game.mv(tex_name, "origin", sprite.texture.get_size() * Vector2(0.5, 1.0))
		add_child(sprite)


func interact_pos() -> Vector2:
	return global_position + Vector2(0, -4)


## How far p is from it: for big things the distance to the nearest side, as if they were a crate.
func reach_dist(p: Vector2) -> float:
	var q := interact_pos()
	if foot == Vector2.ZERO:
		return q.distance_to(p)
	var mid := global_position - Vector2(0, 6)
	var d := ((p - mid).abs() - foot * 0.5).max(Vector2.ZERO)
	return d.length() + 10.0 + mid.distance_to(p) * 0.02


func _process(delta: float) -> void:
	highlight -= delta
	queue_redraw()


func _draw() -> void:
	if highlight > 0.0:
		var c := Color(1.0, 0.9, 0.5, 0.6 + 0.3 * sin(Game.ms() * 0.01))
		draw_rect(Rect2(-9, -22, 18, 1), c)
		draw_rect(Rect2(-9, 4, 18, 1), c)
