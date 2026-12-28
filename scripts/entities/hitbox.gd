extends StaticBody2D
## Forwards bullet hits to the owning actor.

var owner_actor: Node


func take_hit(dmg: float, dir: Vector2, shooter: Node, pen: int, pos: Vector2) -> void:
	if is_instance_valid(owner_actor):
		owner_actor.take_hit(dmg, dir, shooter, pen, pos)
