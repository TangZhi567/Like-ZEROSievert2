extends Actor
## Hub training target (straw dummy): never dies, only reports damage.
## Melee swings use Player.melee_target(); bullets reach it through hitbox.
## `target_kind` is "melee" for the wooden dummy by the workshop yard and
## "range" for the three targets in the shooting-range corner.

var target_kind := "melee"
var target_yaw := 0.0
var total_damage := 0.0
var hits := 0
var wobble := 0.0
var wobble_v := 0.0
var wobble_dir := Vector2.RIGHT
# ---- breakable wooden parts: lower support stick, top stick + head, left/right crossbar arms.
const PART_MAX := {"post_low": 44.0, "post_top": 30.0, "arm_l": 26.0, "arm_r": 26.0}
const RESPAWN_TIME := 4.0
var part_hp := {}
var parts_broken := {}
var structure_down := false
var respawn_t := 0.0
var break_count := 0


func setup_target(raid_: Node, kind_: String, yaw_: float) -> void:
	setup(raid_, "training_" + kind_, 2)
	target_kind = kind_
	target_yaw = yaw_
	max_hp = 1000000.0
	hp = max_hp
	tall = 42.0
	part_hp = PART_MAX.duplicate()


## Which wooden part a 3D hit point belongs to, in the dummy's own local frame.
func part_at(h3: Vector3) -> String:
	if h3 == Vector3.INF or not h3.is_finite():
		return "core"
	var k: float = 1.16 if target_kind == "melee" else 1.0
	var dx := h3.x - global_position.x / View3D.PXM
	var dz := h3.z - global_position.y / View3D.PXM
	var cs := cos(target_yaw)
	var sn := sin(target_yaw)
	var lx := dx * cs - dz * sn
	var lz := dx * sn + dz * cs
	var y := h3.y
	# Lower support stick (below the straw sack).
	if y < 0.68 * k and absf(lx) < 0.30 * k and absf(lz) < 0.30 * k:
		return "post_low"
	# Top stick / head above the sack.
	if y > 1.42 * k and absf(lx) < 0.24 * k and absf(lz) < 0.24 * k:
		return "post_top"
	# Left / right crossbar arms sticking out of the sack.
	if y > 1.16 * k and y < 1.40 * k and absf(lz) < 0.14 * k and absf(lx) > 0.22 * k and absf(lx) < 0.52 * k:
		return "arm_l" if lx < 0.0 else "arm_r"
	return "core"


func _ready() -> void:
	collision_layer = 0
	collision_mask = Actor.LAYER_SOLID
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	# Physical blocker so the player cannot walk through the dummy.
	var solid := StaticBody2D.new()
	solid.collision_layer = LAYER_SOLID
	solid.collision_mask = 0
	var sc := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 5.0
	sc.shape = circ
	sc.position = Vector2(0, -2)
	solid.add_child(sc)
	add_child(solid)
	# Bullet / melee hurt volume.
	hitbox = StaticBody2D.new()
	hitbox.collision_layer = LAYER_ACTOR
	hitbox.collision_mask = 0
	hitbox.set_script(preload("res://scripts/entities/hitbox.gd"))
	hitbox.owner_actor = self
	var hs := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 7.0
	cap.height = 32.0
	hs.shape = cap
	hs.position = Vector2(0, -14)
	hitbox.add_child(hs)
	add_child(hitbox)


func take_hit(dmg: float, dir: Vector2, shooter: Node, _pen := 0, pos := Vector2.ZERO, _hit3 := Vector3.INF) -> void:
	_apply_hit(dmg, dir, shooter, pos, Vector3.INF, "core")


## Bullet hits carry the real 3D surface point so the right wooden part can snap off.
func take_hit_at(dmg: float, dir: Vector2, shooter: Node, _pen := 0, pos := Vector2.ZERO, h3 := Vector3.INF) -> void:
	if dead or dmg <= 0.0:
		return
	_apply_hit(dmg, dir, shooter, pos, h3, part_at(h3))


func _apply_hit(dmg: float, dir: Vector2, shooter: Node, pos: Vector2, h3: Vector3, part: String) -> void:
	if dead or dmg <= 0.0:
		return
	var real := dmg
	total_damage += real
	hits += 1
	hit_flash = 0.08
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	wobble_dir = d
	wobble_v += clampf(real * 0.11, 0.7, 5.0)
	var at := pos if pos != Vector2.ZERO else global_position + Vector2(0, -18)
	if raid and raid.fx:
		raid.fx.chips(at, -d, Color(0.78, 0.63, 0.40), 4 if target_kind == "melee" else 3)
		raid.fx.puff(at, -d, Color(0.72, 0.62, 0.46, 0.45))
		raid.fx.number(global_position + Vector2(0, -44), str(int(round(real))),
			Color(1.0, 0.86, 0.42) if target_kind == "melee" else Color(1.0, 0.72, 0.36))
	Sfx.play("hit_wood", global_position, -3.0, 0.08)
	if raid and shooter == raid.player:
		var at3: Vector3 = h3
		if not at3.is_finite():
			at3 = Vector3(global_position.x / View3D.PXM, 1.0, global_position.y / View3D.PXM)
		raid.player.hit_confirm(false, false, at3)
	if structure_down or part == "core" or not h3.is_finite() or parts_broken.has(part):
		return
	part_hp[part] = float(part_hp.get(part, 0.0)) - real
	var v = raid.get("view3d") if raid != null else null
	var away := Vector3(d.x, 0.0, d.y)
	if float(part_hp[part]) <= 0.0:
		parts_broken[part] = true
		break_count += 1
		respawn_t = RESPAWN_TIME
		if part == "post_low":
			structure_down = true
			dead = true
		if v != null:
			v.training_part_break(self, part, d, h3)
			if v.get("fx") != null:
				v.fx.impact3(h3, "wood", 1.9, false, -away, -d)
	else:
		if v != null and v.get("fx") != null:
			v.fx.impact3(h3, "wood", 0.9, false, -away, -d)


func melee_reaction(style: String, dir: Vector2) -> void:
	melee_react_t = 0.26
	melee_react_style = style
	melee_react_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	wobble_dir = melee_react_dir
	wobble_v += 1.4


func die(_killer: Node) -> void:
	pass


## Anchored in the ground: inherited knockback must never slide the dummy out of reach.
func _physics_process(_delta: float) -> void:
	velocity = Vector2.ZERO
	knock = Vector2.ZERO


func _process(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta)
	melee_react_t = maxf(0.0, melee_react_t - delta)
	wobble_v += (-wobble * 110.0 - wobble_v * 8.0) * delta
	wobble += wobble_v * delta
	if absf(wobble) < 0.0005 and absf(wobble_v) < 0.0005:
		wobble = 0.0
		wobble_v = 0.0
	if respawn_t > 0.0:
		respawn_t -= delta
		if respawn_t <= 0.0 and (structure_down or not parts_broken.is_empty()):
			_reset_parts()
	queue_redraw()


## Reassemble every piece after a short wait so the test dummy stays usable.
func _reset_parts() -> void:
	parts_broken.clear()
	part_hp = PART_MAX.duplicate()
	structure_down = false
	dead = false
	respawn_t = 0.0
	wobble = 0.0
	wobble_v = 0.0
	if raid != null and raid.get("view3d") != null:
		raid.view3d.reset_training_target(self)


## 2D fallback look: wooden cross, straw body, red/white bullseye.
func _draw() -> void:
	var lean := clampf(wobble, -0.6, 0.6) * 18.0
	var top := Vector2(lean * 0.45, -34.0)
	var mid := Vector2(lean * 0.28, -22.0)
	draw_circle(Vector2(0, -1), 7.0, Color(0, 0, 0, 0.28))
	draw_line(Vector2(0, 0), top, Color(0.34, 0.25, 0.16), 3.0)
	draw_line(mid + Vector2(-9, 0), mid + Vector2(9, 0), Color(0.34, 0.25, 0.16), 2.5)
	draw_circle(mid + Vector2(lean * 0.08, 0), 6.5, Color(0.64, 0.55, 0.38))
	draw_circle(top + Vector2(0, 2), 3.8, Color(0.64, 0.55, 0.38))
	var ring_on := Color(0.9, 0.86, 0.75)
	var ring_red := Color(0.72, 0.18, 0.14)
	draw_circle(mid + Vector2(lean * 0.08, 0), 4.2, ring_on)
	draw_circle(mid + Vector2(lean * 0.08, 0), 2.8, ring_red)
	draw_circle(mid + Vector2(lean * 0.08, 0), 1.3, ring_on)
	if hit_flash > 0.0:
		draw_circle(mid, 9.0, Color(1.0, 0.95, 0.65, hit_flash * 7.0))
	if target_kind == "melee":
		draw_arc(Vector2(0, -1), 8.0, 0, TAU, 18, Color(0.85, 0.68, 0.36, 0.35), 1.2)