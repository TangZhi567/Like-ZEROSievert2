class_name Actor
extends CharacterBody2D
## Base for humans (player, raiders). Handles visuals (body/arms/gun), weapon firing, damage.

signal died(actor: Actor, killer: Node)

const LAYER_SOLID := 1
const LAYER_ACTOR := 2
const LAYER_BULLET := 4
const LAYER_VISION := 8
const NEAR := 430.0        # px from the middle of the picture (its corners are 300 away): whoever is nearer is drawn and moves step by step
const FAR := 900.0
const SNOWY := 0.02          # m of snow from which on steps crunch

var raid: Node  # Raid
var kind := "player"
var team := 0
var max_hp := 100.0
var hp := 100.0
var move_speed := 72.0
var accel := 900.0
var aim_dir := Vector2.RIGHT
var aim_point := Vector2.ZERO
var facing := 1
var desired_move := Vector2.ZERO
var errand := false        # he is on his way somewhere that matters: no slower when nobody is near to see it
var dead := false
var coat_col := Color(0.33, 0.38, 0.25)
var armor := {}  # {id, durability}
var bleed := 0.0  # hp per second

var weapon: WeaponState
var body: Sprite2D
var arms: Node2D
var gun: Sprite2D
var gun_lpos := Vector2.ZERO  # logic-space gun pos/rot (muzzle math)
var gun_lrot := 0.0
var hitbox: StaticBody2D
var _meta := {}
var _pivot := Vector2.ZERO
var _walk_n := 1
var stride := 1.0         # how many physics steps this one stands for (raiders far off)
var _skip := randi() % 6   # physics steps he still sits out
var _lazy_dt := 0.0
var _lazy_n := randi() % 4
var _gun_meta := {}
var anim_t := 0.0
var step_t := 0.0
var step_side := 1.0     # left / right boot for footprints
var last_print := Vector2(-99999, -99999)   # where this one last left a print (hounds: one per stride)
var died_ms := 0
var breath_t := randf() * 3.0
var heat := 0.0                 # recent shots: after a long burst the barrel smokes for a moment
var since_shot := 9.0
var barrel_t := 0.0   # cold mornings / nights: breath puffs          # Game.ms() at death (flies gather on old corpses)
var gun_kick := 0.0
var rot_kick := 0.0
var hit_flash := 0.0
var melee_react_t := 0.0       # short 3D-only recoil pose after a hand-tool hit
var melee_react_dir := Vector2.ZERO
var melee_react_style := ""
var knock := Vector2.ZERO
var aiming := false
var muzzle_pos := Vector2.ZERO
var last_step_frame := -1
var feet_ms := -9999      # when the view last saw a foot come down
var death_snd := ""
var tall := 36.0         # height of labels over the head (screen px)
var title := ""          # bosses: name over the health bar (HUD)


func setup(raid_: Node, kind_: String, team_: int) -> void:
	raid = raid_
	kind = kind_
	team = team_


func _ready() -> void:
	collision_layer = 0
	collision_mask = LAYER_SOLID
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var cs := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 4.5
	cs.shape = circ
	cs.position = Vector2(0, -2)
	add_child(cs)
	hitbox = StaticBody2D.new()
	hitbox.collision_layer = LAYER_ACTOR
	hitbox.collision_mask = 0
	hitbox.set_script(preload("res://scripts/entities/hitbox.gd"))
	hitbox.owner_actor = self
	var hs := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 6.0
	cap.height = 26.0
	hs.shape = cap
	hs.position = Vector2(0, -11)
	hitbox.add_child(hs)
	add_child(hitbox)
	_meta = Game.meta(sprite_name())
	_pivot = Game.mv(sprite_name(), "gun_pivot")
	_walk_n = maxi(1, (_meta.get("anims", {}).get("walk", [0]) as Array).size())
	body = Sprite2D.new()
	body.texture = Game.tex(sprite_name())
	body.hframes = int(_meta.get("frames", 1))
	body.centered = false
	var o := Game.mv(sprite_name(), "origin")
	body.offset = -o
	add_child(body)
	arms = Node2D.new()
	arms.set_script(preload("res://scripts/entities/arms.gd"))
	arms.actor = self
	add_child(arms)
	gun = Sprite2D.new()
	gun.centered = false
	add_child(gun)


func sprite_name() -> String:
	return "body_" + kind


## Factions: 0 = player + wardens, 1 = raiders, 2 = hounds. Everyone else is fair game.
func hostile_to(o: Object) -> bool:
	return o is Actor and o != self and not o.dead and o.team != team


func equip(id: String, loaded := true, mods := {}) -> void:
	if id == "":
		weapon = null
		gun.visible = false
		return
	weapon = WeaponState.new(id, loaded, mods, team == 0 and kind == "player")
	var spr: String = weapon.def.get("sprite", "gun_kr7")
	_gun_meta = Game.meta(spr)
	gun.texture = Game.tex(spr)
	gun.offset = -Game.mv(spr, "pivot")
	gun.visible = true


## Direction used for drawing (screen space when the 3D view is active).
func vis_dir() -> Vector2:
	if raid and raid.view3d:
		return raid.view3d.screen_dir(global_position, aim_dir)
	return aim_dir


func gun_pivot_local() -> Vector2:
	return Vector2(_pivot.x * facing, _pivot.y)


func shoulder(front: bool) -> Vector2:
	var s := Game.mv(sprite_name(), "shoulder_front" if front else "shoulder_back")
	return Vector2(s.x * facing, s.y)


func hand_local(front: bool) -> Vector2:
	if weapon == null:
		return shoulder(front) + Vector2(4 * facing, 6)
	var spr: String = weapon.def.get("sprite", "")
	var h := Game.mv(spr, "hand_front" if front else "hand_back")
	if facing < 0:
		h.y = -h.y
	var pump_off := 0.0
	if front and weapon.pump > 0.0:
		pump_off = -sin(weapon.pump / 0.35 * PI) * 3.0
	return gun.position + (h + Vector2(pump_off, 0)).rotated(gun.rotation)


func muzzle_world() -> Vector2:
	if weapon == null:
		return global_position
	var spr: String = weapon.def.get("sprite", "")
	var mz := Game.mv(spr, "muzzle")
	return global_position + gun_lpos + mz.rotated(gun_lrot)


func eye_world() -> Vector2:
	return global_position + Vector2(0, -12)


func _physics_process(delta: float) -> void:
	if dead:
		return
	var target := desired_move * current_speed()
	velocity = velocity.move_toward(target, accel * delta)
	velocity += knock
	knock = knock.move_toward(Vector2.ZERO, 600 * delta)
	if velocity == Vector2.ZERO:
		return          # most of them stand about most of the time
	if stride != 1.0:
		velocity *= stride
		move_and_slide()
		velocity /= stride
	else:
		move_and_slide()
	velocity -= knock


func current_speed() -> float:
	return move_speed


func _process(delta: float) -> void:
	if dead:
		return
	var v3: bool = raid != null and raid.view3d != null
	if v3:
		delta = lazy(delta)
		if delta <= 0.0:
			return
	_weapon_tick(delta)
	if v3:
		_tick3d(delta)
		_breathe(delta)
		_barrel_smoke(delta)
		_bleed_tick(delta)
		return
	var vd := vis_dir()
	if abs(vd.x) > 0.08:
		facing = 1 if vd.x > 0 else -1
	_animate(delta)
	_breathe(delta)
	_barrel_smoke(delta)
	arms.queue_redraw()
	queue_redraw()
	_bleed_tick(delta)


func _weapon_tick(delta: float) -> void:
	if weapon:
		weapon.tick(delta)


## How many physics steps one step of his stands for. In and around the picture he goes step by step; farther away, where
## nobody looks, fewer and longer ones do (see stride).
func reach() -> int:
	var d2 := global_position.distance_squared_to(raid.camera.global_position)
	return 1 if d2 < NEAR * NEAR else (2 if d2 < FAR * FAR else 4)


## Outside the picture the frame work of men and beasts (steps, breath, kick) is done every fourth or eighth frame: the
## time to count now, 0 to skip.
func lazy(delta: float) -> float:
	_lazy_dt += delta
	if _lazy_n > 0:
		_lazy_n -= 1
		return 0.0
	var d2 := global_position.distance_squared_to(raid.camera.global_position)
	_lazy_n = 0 if d2 < NEAR * NEAR else (3 if d2 < FAR * FAR else 7)
	delta = _lazy_dt
	_lazy_dt = 0.0
	return delta


## The 3D view draws its own figure. Of the 2D one only what the rest of the game reads is kept up: the side the gun is
## on, its place and kick (the muzzle), the steps.
func _tick3d(delta: float) -> void:
	melee_react_t = maxf(0.0, melee_react_t - delta)
	var side := aim_dir.x - aim_dir.y        # right or left in the picture
	if absf(side) > 0.11:
		facing = 1 if side > 0.0 else -1
	var spd := velocity.length()
	var bob := 0.0
	if spd > 8.0:
		anim_t += delta * spd / 7.0
		var idx := int(anim_t) % _walk_n
		if idx % 3 == 0 and idx != last_step_frame:
			_on_step()
		last_step_frame = idx
		bob = float(int(anim_t) % 2)
	else:
		last_step_frame = -1
	gun_kick = move_toward(gun_kick, 0.0, delta * 40.0)
	rot_kick = move_toward(rot_kick, 0.0, delta * 2.2)
	gun_lpos = gun_pivot_local() + Vector2(0, bob) - aim_dir * gun_kick
	gun_lrot = aim_dir.angle() - rot_kick * facing
	if hit_flash > 0.0:
		hit_flash -= delta


func _bleed_tick(delta: float) -> void:
	if bleed > 0.0:
		hp -= bleed * delta * bleed_rate_mul()
		if randf() < delta * 3.0 and raid:
			raid.fx.blood(global_position + Vector2(randf_range(-3, 3), -6), Vector2.DOWN, 1, 6.0)
		if hp <= 0.0:
			die(null)


func _animate(delta: float) -> void:
	var spd := velocity.length()
	var anims: Dictionary = _meta.get("anims", {})
	if spd > 8.0:
		anim_t += delta * spd / 7.0
		var fr: Array = anims.get("walk", [0])
		var idx := int(anim_t) % fr.size()
		body.frame = fr[idx]
		if idx % 3 == 0 and idx != last_step_frame:
			_on_step()
		last_step_frame = idx
	else:
		anim_t += delta * 1.6
		var fr: Array = anims.get("idle", [0])
		body.frame = fr[int(anim_t) % fr.size()]
		last_step_frame = -1
	body.flip_h = facing < 0
	# gun
	gun_kick = move_toward(gun_kick, 0.0, delta * 40.0)
	rot_kick = move_toward(rot_kick, 0.0, delta * 2.2)
	var bob := 1.0 if (spd > 8.0 and int(anim_t) % 2 == 1) else 0.0
	gun_lpos = gun_pivot_local() + Vector2(0, bob) - aim_dir * gun_kick
	gun_lrot = aim_dir.angle() - rot_kick * facing
	var vd := vis_dir()
	gun.position = gun_pivot_local() + Vector2(0, bob) - vd * gun_kick
	gun.rotation = vd.angle() - rot_kick * facing
	gun.flip_v = facing < 0
	_hit_flash_tick(delta)


func _hit_flash_tick(delta: float) -> void:
	if hit_flash > 0.0:
		hit_flash -= delta
		var k := 2.6 if hit_flash > 0.0 else 1.0
		body.modulate = Color(k, k, k)


## Wisps of smoke curling off the muzzle once a long burst stops.
func _barrel_smoke(delta: float) -> void:
	since_shot += delta
	if heat <= 0.0:
		return
	heat = maxf(0.0, heat - delta * 1.5)
	if heat < 4.0 or since_shot < 0.25 or weapon == null:
		return
	barrel_t -= delta
	if barrel_t > 0.0:
		return
	barrel_t = 0.09
	if raid == null or raid.player == null or global_position.distance_squared_to(raid.player.global_position) > 260.0 * 260.0:
		return
	raid.fx._add(muzzle_world(), Vector2(randf_range(-3, 3), randf_range(-2, 1)), 2.0, randf_range(9.0, 15.0), randf_range(0.8, 1.3),
		Color(0.8, 0.8, 0.77, 0.14 + 0.02 * minf(heat, 8.0)), 1.0, Fx.F_FADE | Fx.F_GROW | Fx.F_RISE)


const BREATH_Z := 22.0          # mouth height in screen px (23 px = 1 m)
## Cold air (morning / night, outdoors): a faint breath puff now and then, quicker when winded.
func _breathe(delta: float) -> void:
	breath_t -= delta
	if breath_t > 0.0:
		return
	breath_t = randf_range(2.2, 3.2) * (0.55 if velocity.length() > 70.0 else 1.0)
	if raid == null or raid.is_hub() or Game.raid_rain or not (Game.raid_tod == "morning" or raid.night_level() > 0.5):
		return
	if raid.player and global_position.distance_squared_to(raid.player.global_position) > 300.0 * 300.0:
		return
	var fdir: Vector2 = aim_dir if aim_dir.length() > 0.1 else Vector2.RIGHT
	var ba := 0.22 if Game.raid_tod == "morning" else 0.13   # unshaded: keep it faint in the dark
	raid.fx.cur_h = 0.0
	for i in 2:
		raid.fx._add(global_position + fdir * 4.0, fdir * randf_range(6.0, 12.0), (36.0 if raid.view3d else BREATH_Z) + i * 2.0, 3.0, randf_range(0.8, 1.1),
			Color(0.86, 0.89, 0.93, ba), 1.0, Fx.F_FADE | Fx.F_GROW | Fx.F_RISE)
	raid.fx.cur_h = 10.0


func paws() -> bool:
	return false


func _print(paw: bool) -> void:
	if not paw or global_position.distance_squared_to(last_print) > 40.0 * 40.0:
		raid.add_footprint(global_position, velocity if velocity.length() > 5.0 else aim_dir, step_side, paw)
		last_print = global_position
		step_side = -step_side


## The view has seen one of the feet come down (Snow3D), v: how fast he goes, m/s. In snow this makes the sound, so that
## feet, prints and crunching agree; who is not drawn is heard from _on_step().
func foot_down(v: float) -> void:
	feet_ms = Game.ms()
	var deep := snow_depth()
	if deep > SNOWY:
		_crunch(deep, v)


func _crunch(deep: float, v := 4.0) -> void:
	var snd := "step_snow"
	if paws():
		snd = "step_snow_paw"
	elif v > 5.6:
		snd = "step_snow_run"
	elif v < 2.8:
		snd = "step_snow_soft"
	Sfx.play(snd, global_position, (-15.0 if team != 0 else -11.0) - 4.0 * (1.0 - smoothstep(SNOWY, 0.09, deep)), 0.1)


## Is somebody watching the feet (foot_down) while they go through snow?
func _feet_seen(deep: float) -> bool:
	return deep > SNOWY and Game.ms() - feet_ms < 900


## How thick the snow lies here, m.
func snow_depth() -> float:
	var v: View3D = raid.view3d
	if v and v.scenery and v.scenery.trail and not v.scenery.land.hgt.is_empty():
		return v.scenery.land.height(global_position / 16.0)
	return 0.2 if raid.map.t_at_px(global_position) == MapData.T.SNOW else 0.0


func _on_step() -> void:
	if raid and raid.player and global_position.distance_squared_to(raid.player.global_position) < 500.0 * 500.0:
		var t: int = raid.map.t_at_px(global_position)
		var deep := snow_depth()
		var seen := _feet_seen(deep)
		var col := Color(0.5, 0.46, 0.36, 0.45) if t == MapData.T.DIRT else Color(0.45, 0.5, 0.4, 0.3)
		if t == MapData.T.SNOW:
			col = Color(0.8, 0.84, 0.9, 0.5)
		if not seen:
			raid.fx.dust(global_position + Vector2(0, 2), 1, col)
		var snd := "step_grass"
		if t == MapData.T.CONCRETE or t == MapData.T.ASPHALT:
			snd = "step_hard"
		elif t == MapData.T.WOOD:
			snd = "step_wood"
		elif t == MapData.T.DIRT:
			snd = "step_dirt"
		elif t == MapData.T.SNOW:
			snd = "step_snow"
			_print(paws())
		elif t == MapData.T.TILE:
			snd = "step_tile"
		if raid.rain_on() and snd in ["step_grass", "step_dirt"]:
			snd = "step_wet"
			raid.fx.dust(global_position + Vector2(0, 2), 1, Color(0.3, 0.26, 0.2, 0.55))
			# prints in the mud (boots; small paws for hounds): they fade after a minute - fresh ones show
			# where someone just went. Grass / dirt only (not the walkable rim of a pond).
			# Hounds take ~7 steps a second, so a paw print only every 40 px, or a pack would flood the list.
			if t == MapData.T.GRASS or t == MapData.T.DIRT:
				_print(paws())
		if deep <= SNOWY:
			Sfx.play(snd, global_position, -16.0 if team != 0 else -12.0, 0.12)
		elif not seen:
			_crunch(deep)
		# pushing through a bush: rustle + a few leaves; the player's rustle carries a little
		var bpos: Vector2 = raid.bush_near(global_position)
		if bpos != Vector2.INF:
			Sfx.play("rustle", global_position, -12.0 if team != 0 else -8.0, 0.15)
			raid.fx.leaves(bpos, 3)
			if self == raid.player and not Input.is_action_pressed("walk"):
				raid.make_noise(global_position, 75.0 * Skills.noise_mul(), self)


func _draw() -> void:
	if dead:
		return
	# soft contact shadow
	draw_set_transform(Vector2(0, 3), 0, Vector2(1, 0.38))
	draw_circle(Vector2.ZERO, 7.5, Color(0, 0, 0, 0.32))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Where a bullet should start. Usually the muzzle; but when the barrel pokes into a wall or
## prop while hugging it, start just in front of that blocker on our side so a point-blank
## shot still hits the wall instead of spawning inside the collider and passing through it.
func shot_origin(mz: Vector2, dir: Vector2) -> Vector2:
	if not is_inside_tree():
		return mz
	var space := get_world_2d().direct_space_state
	if space == null:
		return mz
	var from := global_position + Vector2(0, -6)
	if mz.distance_squared_to(from) < 4.0:
		return mz
	var q := PhysicsRayQueryParameters2D.create(from, mz + dir * 2.0, Actor.LAYER_BULLET)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return mz
	var hp: Vector2 = hit.position
	var to_hit := hp - from
	if to_hit.length() <= 2.0:
		return from
	return hp - to_hit.normalized() * 1.5


## Attempt to fire. Returns true if a shot happened.
func try_fire(trigger: bool, accuracy_mul := 1.0) -> bool:
	if weapon == null or dead:
		return false
	# Camp test range: infinite ammunition, no reload, no jams. The reserve in the bag is untouched.
	var hub_inf: bool = raid != null and self == raid.player and raid.is_hub() and not weapon.def.get("melee", false)
	if hub_inf:
		weapon.ammo = int(weapon.def.get("mag", 1))
		weapon.jammed = false
		weapon.reloading = 0.0
		weapon.clearing = false
	if weapon.dry_fire(trigger):
		Sfx.play("dry_fire", global_position, -6.0)
		return false
	if not weapon.want_fire(trigger):
		return false
	weapon.on_fired()
	if hub_inf:
		weapon.ammo = int(weapon.def.get("mag", 1))
	var d: Dictionary = weapon.def
	var mz := muzzle_world()
	var moving: float = clamp(velocity.length() / 80.0, 0.0, 1.0)
	var is_player: bool = raid != null and self == raid.player
	var spread := deg_to_rad(weapon.spread_deg(moving, aiming)) * accuracy_mul
	var pellets: int = d.get("pellets", 1)
	# The player's ADS shots go exactly where the reticle points (zero random
	# drift). Hip fire keeps the weapon's spread around the pointer so the wide
	# hip ring and the tighter iron-sight ring describe real accuracy. AI shots
	# keep their spread so fights stay fair.
	var exact := false
	if is_player:
		exact = aiming
	# The real pointer may sit on the ground or a face, not on the flat gun-height plane.
	var surf: Dictionary = {}
	if is_player and has_method("shot_surface"):
		surf = call("shot_surface")
	var aim_at := aim_point
	if not surf.is_empty():
		var raw: Vector2 = surf.get("raw", Vector2.INF)
		if raw != Vector2.INF:
			aim_at = raw - Vector2(0, View3D.GUN_H)
	var base_dir := (aim_at - mz).normalized() if aim_at.distance_to(mz) > 20.0 else aim_dir
	var spawn := shot_origin(mz, base_dir)
	# One call per shot: Bullets lays out the pellets (shotgun ring around the cursor,
	# exact single shots, AI random cone) and resolves the whole shot at once.
	var spread_deg: float = 0.0
	if not (exact and pellets <= 1):
		spread_deg = rad_to_deg(spread)
	raid.bullets.spawn(spawn, base_dir, d, self, team, 1.0, surf, spread_deg, exact)
	var big: float = clamp(d.get("kick", 2.0) / 2.5, 0.6, 1.8)
	var flash_k: float = float(d.get("flash", 1.0))
	if flash_k > 0.0:
		raid.fx.muzzle(mz, aim_dir, big * flash_k, self)
		if raid.get("view3d") != null and raid.view3d.get("fx") != null:
			raid.view3d.fx.muzzle_burst(self, base_dir, str(d.get("fx", "rifle")), big * flash_k, team, mz)
		heat = minf(heat + 1.0, 14.0)
		since_shot = 0.0
	if self == raid.player and raid.get("view3d") != null:
		raid.view3d.add_shot_kick(clampf(float(d.get("kick", 2.0)) * 0.32, 0.18, 1.0))
	if d.get("no_casing", false):
		pass    # revolver / break-open gun: the empties stay in until he reloads
	elif d.get("caliber", "") == "12ga":
		get_tree().create_timer(0.35, false).timeout.connect(func():
			if is_instance_valid(self) and not dead:
				raid.fx.casing(global_position + gun_lpos, aim_dir, true))
	elif d.get("interval", 0.1) < 0.5:
		raid.fx.casing(global_position + gun_lpos, aim_dir)
	gun_kick = min(gun_kick + d.get("kick", 2.0) * 0.9, 6.0)
	rot_kick = min(rot_kick + d.get("recoil", 0.1) * randf_range(0.6, 1.2), 0.5)
	var dp := mz.distance_to(raid.player.global_position) if raid.player else 0.0
	var quiet: bool = d.get("noise", 1.0) < 0.6 and pellets == 1
	if dp < 900.0:
		Sfx.play("shot_sub" if quiet else d.get("snd", "shot_rifle"), mz, 0.0 if team == 0 else -3.0, 0.06)
		if self == raid.player and not quiet:
			Sfx.tail(mz)
	if dp > 700.0 and not quiet:
		Sfx.play_far("shot_far", mz, -5.0 - (dp - 700.0) / 150.0)
	raid.make_noise(global_position, (520.0 if pellets == 1 else 480.0) * d.get("noise", 1.0) * noise_mul(), self)
	_on_fired()
	return true


func _on_fired() -> void:
	pass


## Skill hooks (Player overrides).
func noise_mul() -> float:
	return 1.0


func bleed_rate_mul() -> float:
	return 1.0


func start_reload(reserve: int) -> bool:
	if weapon == null or weapon.is_reloading() or reserve <= 0:
		return false
	if weapon.ammo >= weapon.def.get("mag", 0):
		return false
	weapon.reloading = weapon.def.get("reload", 2.0)
	weapon.reload_total = weapon.reloading
	Sfx.play("reload_out", global_position, -4.0)
	return true


func take_hit(dmg: float, dir: Vector2, shooter: Node, pen: int, pos: Vector2, hit3 := Vector3.INF) -> void:
	if dead:
		return
	var real := dmg
	var armored := false
	if not armor.is_empty() and armor.get("durability", 0.0) > 0.0:
		armored = true
		var ad := Items.get_def(armor.id)
		var red: float = ad.get("reduce", 0.3)
		if pen <= ad.get("armor", 2):
			red += 0.25
		real = dmg * (1.0 - red)
		armor.durability = max(0.0, armor.durability - dmg * 0.25)
		raid.fx.sparks(pos, -dir, 3)
	hp -= real
	hit_flash = 0.07
	knock += dir * 40.0
	raid.fx.blood(pos, dir, 6 + int(minf(real, 120.0) / 6.0))   # capped: a 9999 takedown is not 1600 drops
	Sfx.play("hit_flesh", pos, -2.0)
	if shooter == raid.player:
		raid.fx.number(global_position + Vector2(0, -30), str(int(round(real))) if real < 1000.0 else "暗杀")
	if randf() < real / 140.0:
		bleed = max(bleed, 1.2)
	_on_hurt(real, dir, shooter)
	if hp <= 0.0:
		die(shooter)
	if shooter == raid.player and self != raid.player and is_instance_valid(shooter):
		var at3: Vector3 = hit3
		if not at3.is_finite():
			# Melee / explosions do not pass a 3D impact point: mark the body centre.
			at3 = Vector3(global_position.x / View3D.PXM, 1.1, global_position.y / View3D.PXM)
		raid.player.hit_confirm(dead, armored, at3)


## A visible reaction for close-range tool hits. Damage and knockback remain
## governed by take_hit(), this only gives the 3D body a matching recoil pose.
func melee_reaction(style: String, dir: Vector2) -> void:
	melee_react_t = 0.26
	melee_react_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	melee_react_style = style


func _on_hurt(_dmg: float, _dir: Vector2, _shooter: Node) -> void:
	pass


func die(killer: Node) -> void:
	if dead:
		return
	dead = true
	died_ms = Game.ms()
	hp = 0.0
	hitbox.collision_layer = 0
	gun.visible = false
	arms.visible = false
	body.modulate = Color(0.62, 0.6, 0.58)
	body.rotation = -PI / 2 * facing
	body.position = Vector2(0, -4)
	velocity = Vector2.ZERO
	raid.fx.blood(global_position + Vector2(0, -4), knock.normalized() if knock.length() > 1 else Vector2.DOWN, 18, 6.0)
	raid.decals.add_tex("blood_%d" % (randi() % 4), global_position + Vector2(-4 * facing, -2), randf() * TAU)
	Sfx.play(death_snd if death_snd != "" else "death_human", global_position, -2.0)
	queue_redraw()
	died.emit(self, killer)
