class_name View3D
extends Node3D
## The picture: a real 3D scene that mirrors a Raid. The rules stay in 2D "logic" space (px, 16 px = 1 m); every frame
## this node moves bodies, lights, effects and the camera to where the game says they are.
##   Scenery3D  what stands still          Rig3D / Beast3D  people, mutants, hounds
##   Fx3D       what flies and glows       Town3D           furniture, doors, signs, lamps of the town
##
## Heights: 2D points that carry a baked "up" offset of h px (muzzle, bullets, aim points: 10 px) lie above the spot
## (x, y + h) of the map; lp3() turns them into 3D, with guns at GUN_Y metres.

const PXM := 16.0            # logic px per metre
const GUN_H := 10.0          # logic px baked into muzzles, bullets and aim points
const GUN_Y := 1.25          # m: the height that stands for
const WALL_H := 2.4
const FOV := 27.0            # a long lens from far away: little perspective, but things do have depth
const PITCH := 47.0          # degrees the camera looks down
const DIST := 33.0           # m from the camera to the spot it looks at
const HOLE := 0.105          # radius of the see-through hole, part of the picture's height
const SIL_ME := Color(0.3, 0.5, 0.66, 0.5)     # silhouettes behind walls: the player,
const SIL_FRIEND := Color(0.62, 0.46, 0.2, 0.42) # his side,
const SIL_FOE := Color(0.62, 0.12, 0.08, 0.46)     # everyone else (only while he can see them)

var raid: Node
var cam: Camera3D
var day: Daylight3D
var sun: DirectionalLight3D
var env: Environment
var scenery: Scenery3D
var fx: Fx3D
var town: Town3D = null          # models, doors, signs (maps that have any)
var yard: Yard3D = null          # the camp's lights and people
var lamps: Lamps3D               # posts, lanterns, candles, beacons (LampPlan)
var post_mat: ShaderMaterial
var veil_mat: ShaderMaterial
var overlay: Control
var tod := "dusk"
var mid := Vector3.ZERO          # the spot of the ground in the middle of the picture
var _walk_offset := Vector2.ZERO
var actors: Array = []           # {a: Actor, rig: Rig3D | Beast3D, ...}
var near: Array = []             # those of them close enough to the picture to be moved and drawn
var shown: Array = []            # those of them whose figures are drawn (in the picture or just outside it)
var by_id := {}                  # instance id of an actor -> entry
var on_screen := 0               # actors moved in the last frame
var light_pairs: Array = []      # [PointLight2D, OmniLight3D, k, height]
var blinkers: Array = []         # [Node3D, period, duty]
var beams: Array = []            # [position, strength]: lenses that shine this frame (Fx3D draws them)
var flares: Array = []           # burning signal flares
var flock: Beast3D.Flock = null
var p_torch: SpotLight3D
var rad_fx := 0.0
var hurt_k := 0.0                # low-health effect (0..1)
var beat_t := 0.0
var beat := 0.0
var wall_hole := 0.0             # 0..1: the hole in walls grows and shrinks instead of popping
var player_hidden := false       # a wall stands between the camera and the player
var see_through := true          # false: no holes (tests; the silhouette then shows the player)
var step_back := 1.0             # > 1: the camera stands further away (pictures of whole places)
var power := 0.0                 # mains of the town
var wind := 1.0
var night_k := 0.0
var gear_t := 0.0
var mist := 0.0                  # morning mist on the ground; lifts over the first twelve minutes
var mist0 := 0.0                 # how thick it was at the start
var rain_k := 0.0:
	set(v):
		rain_k = v
		_weather()
var ms := 0.0                    # what the last _process took
var lightning_k := 0.0:
	set(v):
		lightning_k = v
		_weather()
var melee_swings: Array = []          # short close-range slash arcs drawn over the 3D scene
# what tests ask for
var flies_n: int:
	get: return fx.flies_n
var prints_n: int:
	get: return fx.prints_n
var blown: Array:
	get: return fx.blown
var motes: Array:
	get: return fx.motes
var mote_kind: String:
	get: return fx.mote_kind


static func to3(p: Vector2, h := 0.0) -> Vector3:
	return Vector3(p.x / PXM, h, p.y / PXM)


static func lp3(p: Vector2, hpx: float) -> Vector3:
	return Vector3(p.x / PXM, GUN_Y * hpx / GUN_H, (p.y + hpx) / PXM)


func setup(r: Node) -> void:
	raid = r


func _ready() -> void:
	tod = "dusk" if raid.is_hub() else Game.raid_tod
	day = Daylight3D.new()
	add_child(day)
	day.setup(tod, raid.map.snowy(), raid.is_hub())
	sun = day.sun
	env = day.env
	_camera()
	scenery = Scenery3D.new()
	scenery.setup(self)
	add_child(scenery)
	fx = Fx3D.new()
	fx.setup(self)
	scenery.build()
	add_child(fx)
	scenery.litter(fx)
	day.bank_mat.set_shader_parameter("cover_tex", scenery.cover_tex)
	day.bank_mat.set_shader_parameter("map_size", scenery.size)
	lamps = Lamps3D.new()
	lamps.setup(self)
	add_child(lamps)
	lamps.build()
	_collect_lights(raid)
	_post()
	if tod == "morning" and not raid.is_hub():
		mist0 = 1.0 if Game.raid_fog else 0.22      # more would turn the shade under the trees grey
		mist = mist0
	rain_k = 1.0 if Game.raid_rain and not raid.is_hub() else 0.0
	# Mesh generation used to run when an opponent first became visible or
	# when the player drew the secondary weapon. Build these during map load.
	for i in raid.player.slots.size():
		var id: String = raid.player.slots[i]
		if Items.is_firearm(id):
			Guns3D.make(id, raid.player.slot_mods[i])
	for a in [raid.player] + raid.enemies + raid.npcs:
		if a and a.weapon and Items.is_firearm(a.weapon.id):
			Guns3D.make(a.weapon.id, a.weapon.def.get("mods", {}))
		add_actor(a)
	if raid.crows:
		flock = Beast3D.Flock.new()
		flock.lamps = light_pairs.map(func(q): return q[1]).filter(func(l): return l.shadow_enabled)
		add_child(flock)
	raid.fx.lift = 23.0 * GUN_Y / GUN_H
	overlay = Control.new()
	overlay.size = Game.VIEW
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	raid.ui_layer.add_child(overlay)
	raid.ui_layer.move_child(overlay, 0)
	raid.decals.sink = self
	Game.quality_changed.connect(_on_quality)
	_on_quality()
	_process(0.0)


# ================================================================== projection
func screen_of(p: Vector2, hpx := 0.0) -> Vector2:
	return cam.unproject_position(lp3(p, hpx))


func screen_dir(p: Vector2, d: Vector2) -> Vector2:
	var v := screen_of(p + d * 16.0, GUN_H) - screen_of(p, GUN_H)
	return v.normalized() if v.length() > 0.001 else d


## A readable close-range cue. The actual hit still comes from Player.melee(),
## this only makes the hand-tool swing unmistakable in the 3D view.
func melee_swing(p: Vector2, d: Vector2, reach := 42.0, style := "push") -> void:
	melee_swings.append({"p": p, "d": d.normalized(), "reach": reach, "style": style, "t": 0.0})


## The cursor as a logic point at gun height (the plane bullets fly in). Over a body it means that body, whichever part
## of it: a hound's back and a man's boots are not at gun height.
func mouse_world() -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	if d.y > -0.0001:
		return raid.player.global_position
	if raid.player.riding():
		# Steering targets the actual road. Never snap the handlebar to
		# a nearby actor or project the pointer onto the gun sight plane.
		var ground := o + d * (-o.y / d.y)
		return Vector2(ground.x, ground.z) * PXM
	var w := o + d * ((GUN_Y - o.y) / d.y)
	var r := cam.global_basis.x
	var n := Vector3(cam.global_basis.z.x, 0, cam.global_basis.z.z).normalized()
	var best := 1e9
	for e in shown:
		if e.rig == null or not is_instance_valid(e.a):
			continue
		var a: Actor = e.a
		if a.dead or a == raid.player or a.modulate.a < 0.5:
			continue
		var p := to3(a.global_position)
		if p.distance_squared_to(w) > 12.0:
			continue
		var k := (p - o).dot(n) / d.dot(n)       # where the ray passes his axis
		var q := o + d * k
		var side := (q - p).dot(r)
		if k < best and absf(side) < e.wide and q.y > -0.1 and q.y < e.tall:
			best = k
			w = p + r * side
	return Vector2(w.x * PXM, w.z * PXM - GUN_H)


# ================================================================== light and weather
func _weather() -> void:
	if day == null:
		return
	day.rain = rain_k
	day.mist = mist
	day.bolt = lightning_k
	day.apply()


## Dusk -> night for long raids (k 0..1).
func set_night(k: float) -> void:
	night_k = k
	day.blend("dusk", "night", k)


## Lightning: two quick flashes, then it fades (the dark outside the field of view lifts for a moment).
func lightning(power_: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "lightning_k", power_, 0.03)
	tw.tween_property(self, "lightning_k", power_ * 0.12, 0.07)
	tw.tween_property(self, "lightning_k", power_ * 0.85, 0.04)
	tw.tween_property(self, "lightning_k", 0.0, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func set_rain(on: bool) -> void:
	create_tween().tween_property(self, "rain_k", 1.0 if on else 0.0, 6.0)


func gust() -> void:
	fx.gust()
	var tw := create_tween()
	tw.tween_property(self, "wind", 2.6, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "wind", 1.0, 5.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _collect_lights(n: Node) -> void:
	for c in n.get_children():
		if c is View3D:
			continue
		if c is PointLight2D:
			var rg := maxf(2.0, c.texture_scale * 64.0 / PXM * 1.2)
			var l: Light3D
			var e := 2.2
			if c.has_meta("cone"):           # a street lamp looks down
				var s := SpotLight3D.new()
				s.spot_range = 11.0
				s.spot_angle = 60.0
				s.spot_attenuation = 0.9
				s.spot_angle_attenuation = 0.8
				s.rotation.x = -PI * 0.5
				l = s
				e = 10.0
			else:
				var o := OmniLight3D.new()
				o.omni_range = rg
				o.omni_attenuation = 1.1
				l = o
			l.light_color = c.color
			l.light_energy = c.energy * e
			l.light_size = 0.06
			l.light_volumetric_fog_energy = 2.0
			l.shadow_enabled = c.energy >= 0.65 and not (n is Fx)
			add_child(l)
			light_pairs.append([c, l, e, scenery.lamp_h.get(Vector2i(c.position), 1.5), rg])
		else:
			_collect_lights(c)


## What the chosen picture quality means here (the rest is in Game.set_quality). Low: no shadows from lamps, only the sun,
## the moon and the player's torch throw some.
func _on_quality() -> void:
	var q := Game.quality
	env.ssao_enabled = q > 0
	day.apply()
	scenery.set_quality(q)
	for l: Light3D in find_children("*", "Light3D", true, false):
		if l == sun or l == p_torch:
			continue
		if not l.has_meta("shadow"):
			l.set_meta("shadow", l.shadow_enabled)
		l.shadow_enabled = l.get_meta("shadow") and q > 0


var lamps_near: Array = []
var lamps_f := 0


func _sync_lights() -> void:
	# lamps that stand far off are looked at four times a second
	var f := Engine.get_process_frames()
	var all := f >= lamps_f
	if all:
		lamps_f = f + 15
		lamps_near.clear()
	for lp in (light_pairs if all else lamps_near):
		var l3: Light3D = lp[1]
		if not is_instance_valid(lp[0]):
			l3.visible = false
			continue
		var l2: PointLight2D = lp[0]
		l3.visible = l2.enabled
		if not l3.visible:
			if all:
				lamps_near.append(lp)        # (it may be switched on any moment)
			continue
		if lp.size() < 7:                       # whose lamp it is: lamps that stand still are placed once
			var par := l2.get_parent()
			lp.append(1 if par is Fx else (2 if par is Actor else 0))
			lp.append(par)
			l3.position = to3(l2.global_position, lp[3])
		if lp[5] == 1:
			l3.position = lp3(l2.global_position, GUN_H) + Vector3(0, 0.25, 0)
		elif lp[5] == 2:
			l3.position = to3((lp[6] as Actor).global_position, 1.5)
		elif l3.position.distance_to(mid) > 24.0 + lp[4]:        # (the corners of the picture are 19 m away)
			continue
		if all:
			lamps_near.append(lp)
		l3.light_energy = l2.energy * lp[2]
		l3.light_color = l2.color
	var now := Game.ms() / 1000.0
	for b in blinkers:
		if is_instance_valid(b[0]):
			b[0].visible = fmod(now, b[1]) < b[1] * b[2]


func _spot(rg: float, ang: float, atten: float, col: Color) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.light_color = col
	s.spot_range = rg
	s.spot_angle = ang
	s.spot_attenuation = atten
	s.spot_angle_attenuation = 0.7
	s.light_size = 0.03
	s.shadow_enabled = true
	add_child(s)
	return s


## Torch of a raider after dark. The lens shows only while he can be seen; the beam on the ground always does. A dead
## man's torch lies on the ground and burns on.
func _sync_torch(e: Dictionary, a: Actor) -> void:
	if not (a is Raider and a.torch and raid.night_level() > 0.45):
		if e.has("fl"):
			e.fl.visible = false
		return
	if not e.has("fl"):
		e.fl = _spot(12.0, 21.0, 0.8, Color(1.0, 0.92, 0.76))
	var fl: SpotLight3D = e.fl
	var p := to3(a.global_position)
	var off := p.distance_squared_to(mid)
	fl.visible = off < 34.0 * 34.0            # its light reaches 12 m, the corners of the picture are 19 m away
	if not fl.visible:
		return
	fl.shadow_enabled = off < 27.0 * 27.0 and Game.quality > 0
	var k := smoothstep(0.45, 0.7, raid.night_level())
	if a.dead:
		if not e.has("fl_drop"):
			var ang := randf() * TAU
			e.fl_drop = [p + Vector3(randf_range(-0.5, 0.5), 0.1 + scenery.top(Vector2(p.x, p.z)), randf_range(-0.5, 0.5)), Vector3(cos(ang), -0.06, sin(ang))]
		fl.position = e.fl_drop[0]
		fl.look_at(fl.position + e.fl_drop[1], Vector3.UP)
		fl.light_energy = 7.0 * k
		beams.append([fl.position, 0.7 * k * _glare(e.fl_drop[1])])
		return
	var d := a.aim_dir.normalized() if a.aim_dir.length() > 0.1 else Vector2.RIGHT
	var d3 := Vector3(d.x, 0.0, d.y)
	var at := p + d3 * 0.45 + Vector3(0, 1.2, 0)
	if e.rig and e.rig.muzzle != Vector3.ZERO:
		at = e.rig.muzzle
	fl.position = at
	fl.look_at(at + d3 + Vector3(0, -0.2, 0), Vector3.UP)
	fl.light_energy = 8.0 * k
	if a.modulate.a > 0.3:
		beams.append([at, k * _glare(d3)])


## The player's own torch: follows the aim, purely visual.
func _sync_player_torch() -> void:
	var p: Player = raid.player
	var nl: float = raid.night_level()
	if nl < 0.3 or p == null or p.dead or not p.torch:
		if p_torch:
			p_torch.visible = false
		return
	if p_torch == null:
		p_torch = _spot(14.0, 25.0, 0.75, Color(1.0, 0.95, 0.85))
	p_torch.visible = true
	var d := p.aim_dir.normalized() if p.aim_dir.length() > 0.1 else Vector2.RIGHT
	var d3 := Vector3(d.x, 0.0, d.y)
	var r = rig_of(p)
	var at := to3(p.global_position + _walk_offset, 1.25) + d3 * 0.5
	if r and r.muzzle != Vector3.ZERO:
		at = r.muzzle
	p_torch.position = at
	p_torch.look_at(at + d3 + Vector3(0, -0.16, 0), Vector3.UP)
	p_torch.light_energy = 6.0 * smoothstep(0.3, 0.7, nl)
	beams.append([at, 0.6 * smoothstep(0.3, 0.7, nl) * _glare(d3)])


## How much of a lens that shines along d the camera sees (it looks down from +x +z).
func _glare(d: Vector3) -> float:
	return lerpf(0.15, 1.0, smoothstep(-0.35, 0.8, (d.x + d.z) * 0.7071))


# ================================================================== camera
func _camera() -> void:
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 1.0
	cam.far = 95.0
	cam.rotation_degrees = Vector3(-PITCH, 45, 0)
	var at := CameraAttributesPractical.new()      # sharp where the player is, soft toward the top and bottom edge
	at.dof_blur_far_enabled = true
	at.dof_blur_far_distance = DIST + 6.5
	at.dof_blur_far_transition = 14.0
	at.dof_blur_near_enabled = true
	at.dof_blur_near_distance = DIST - 5.5
	at.dof_blur_near_transition = 12.0
	at.dof_blur_amount = 0.025
	cam.attributes = at
	add_child(cam)
	cam.make_current()
	_update_camera()


func _update_camera() -> void:
	var c2: Camera2D = raid.camera
	var player: Player = raid.player
	_walk_offset = player.walk_render_offset() if player and not raid.title_mode else Vector2.ZERO
	if player and player.riding():
		raid.transport.render(_walk_offset)
	mid = to3(c2.global_position + Vector2(0, 10) + _walk_offset)
	cam.position = mid + cam.basis.z * DIST * step_back
	day.follow(mid, (player.global_position + _walk_offset) / PXM)


# ================================================================== actors
func add_actor(a: Actor) -> void:
	if a == null:
		return
	var e := {"a": a, "wide": 0.36, "tall": 1.85}
	if a is Hound and not (a is Mutant):
		var b := Beast3D.new()
		add_child(b)
		b.setup()
		e.rig = b
		e.wide = 0.5
		e.tall = 0.85
	else:
		var r := Rig3D.new()
		add_child(r)
		r.setup(a.sprite_name().trim_prefix("body_"), _wear(a))
		e.rig = r
		if a is Mutant:
			e.tall = 2.2
			e.wide = 0.6 if a.kind == "brute" else 0.4
	var rig: Node3D = e.rig
	rig.solid = func(p: Vector2) -> bool: return raid.map.wall_at(Vector2i(floori(p.x), floori(p.y))) >= 0
	rig.position = to3(a.global_position)
	var col := SIL_FOE
	if a == raid.player:
		col = SIL_ME
	elif raid.player and a.team == raid.player.team:
		col = SIL_FRIEND
	if not raid.title_mode:
		rig.mi.material_overlay = Mats.xray(col)
	actors.append(e)
	by_id[a.get_instance_id()] = e


func rig_of(a: Variant) -> Node3D:
	if a == null or not is_instance_valid(a):
		return null
	var e = by_id.get(a.get_instance_id())
	# one that is not drawn is not moved either: its muzzle is somewhere else
	return e.rig if e != null and e.rig and e.rig.visible else null


## Clothes that follow from what somebody carries.
func _wear(a: Actor) -> Dictionary:
	return wear_of(Game.gear) if a == raid.player else {}


static func wear_of(gear: Dictionary) -> Dictionary:
	var o := {"armor": str(gear.armor.get("id", ""))}
	match str(gear.armor.get("id", "")):
		"vest_light":
			o.vest = "plate"
			o.rig = Color(0.31, 0.33, 0.25)
		"vest_heavy":
			o.vest = "plate"
			o.rig = Color(0.2, 0.22, 0.2)
		"vest_plate":
			o.vest = "plate"
			o.rig = Color(0.42, 0.37, 0.27)
		"suit_haz":
			o.coat = Color(0.72, 0.64, 0.3)
			o.pants = Color(0.66, 0.58, 0.28)
			o.hat = "gasmask"
			o.hatc = Color(0.68, 0.6, 0.3)
	match str(gear.bag.get("id", "")):
		"bag_small":
			o.pack = "small"
		"bag_large":
			o.pack = "big"
		_:
			o.pack = ""
	return o


## Who is anywhere near the picture. The others are not looked at for the next few frames.
func _sort_actors(c: Vector2) -> void:
	near.clear()
	for e in actors:
		if e.rig == null:
			continue
		if not is_instance_valid(e.a):           # he has left the map
			e.rig.queue_free()
			e.rig = null
			if e.has("fl"):
				e.fl.queue_free()
				e.erase("fl")
		elif (e.a as Actor).global_position.distance_squared_to(c) < 800.0 * 800.0:
			near.append(e)
		elif e.rig.visible or e.has("fl"):
			e.rig.visible = false
			if e.has("fl"):
				e.fl.visible = false


func _sync_actors(dt: float) -> void:
	var crowd := on_screen > 7         # then everybody but the player moves his limbs every other frame
	var turn := Engine.get_process_frames() % 2
	var i := 0
	var c := Vector2(mid.x, mid.z) * PXM
	on_screen = 0
	if near.is_empty() or Engine.get_process_frames() % 4 == 0:
		_sort_actors(c)
	shown.clear()
	var dark: bool = raid.night_level() > 0.45
	for e in near:
		if e.rig == null or not is_instance_valid(e.a):
			continue
		var a: Actor = e.a
		var r: Node3D = e.rig
		if a.global_position.distance_squared_to(c) > Actor.NEAR * Actor.NEAR:       # outside the picture; but his torch may shine into it
			if r.visible:
				r.visible = false
			e.skip = 0.0
			if dark or e.has("fl"):
				_sync_torch(e, a)
			continue
		shown.append(e)
		i += 1
		var al := a.modulate.a
		var p := to3(a.global_position + _walk_offset if a == raid.player else a.global_position)
		var sp := cam.unproject_position(p)
		var on := al > 0.02 and sp.x > -70.0 and sp.y > -40.0 and sp.x < Game.VIEW.x + 70.0 and sp.y < Game.VIEW.y + 130.0
		if not r.dead and (on or a.dead):
			var gy := scenery.stand(Vector2(p.x, p.z))         # in the snow, in a rut
			e.gy = lerpf(e.get("gy", gy), gy, minf(1.0, dt * 14.0)) if r.visible else gy
			r.position = p if a.dead else p + Vector3(0, e.gy, 0)
			if a.dead:
				_fall(e, on)
		_sync_torch(e, a)
		r.visible = on
		if not on and not (r.dead and not r.still):
			e.skip = 0.0
			continue
		on_screen += 1
		var step: float = dt + e.get("skip", 0.0)
		if crowd and i % 2 == turn and a != raid.player and not r.dead:
			e.skip = dt
			continue
		e.skip = 0.0
		if not r.dead:
			r.feed(a)
		elif a.hit_flash > 0.0:
			a.hit_flash -= step          # nobody else counts it down for the dead
		r.seen = al
		var falls: bool = r.dead and not r.still
		if falls:                  # the fall is worked out over a flat floor
			r.position.y = 0.0
		r.update(step)
		if falls:
			r.position.y = e.get("gy", 0.0)
		r.paint(0.17 if a.hit_flash > 0.0 else 0.0, 0.5 if a.dead else 0.0, clampf(1.15 - a.hp / maxf(a.max_hp, 1.0), 0.0, 1.0) * 0.9 if a.hp < a.max_hp * 0.85 else 0.0)
		if e.has("gun"):
			_lying_gun(e, dt)


## Somebody dies: the body falls the way the shot pushed it, the gun drops beside it.
func _fall(e: Dictionary, seen: bool) -> void:
	var a: Actor = e.a
	var push := a.knock / 16.0
	if push.length() < 0.5:
		push = -a.aim_dir * 0.8
	push = push.limit_length(4.5)
	var r: Node3D = e.rig
	r.mi.material_overlay = null
	if r is Rig3D and r.g != null:
		var root := Node3D.new()
		add_child(root)
		for m in r.gun_mi:
			Mats.put(root, m.mesh, m.material_override, m.position).rotation = m.rotation
		root.global_transform = r.gun_root.global_transform
		var at := to3(a.global_position) + Vector3(push.x, 0, push.y) * randf_range(0.12, 0.3) + Vector3(randf_range(-0.45, 0.45), 0.045, randf_range(-0.45, 0.45))
		at.y += scenery.rest(Vector2(at.x, at.z))
		var yw := randf() * TAU
		# lying on its side
		var bs := Basis(Vector3.UP, yw) * Basis(Vector3(0, 0, 1), PI * 0.5 * (1 if randf() < 0.5 else -1))
		e.gun = root
		e.gun_from = root.global_transform
		e.gun_to = Transform3D(bs, at)
		e.gun_t = 0.0 if seen else 1.0
		e.gun_id = a.weapon.id if a.weapon else ""
		e.gun_look = 0.0
	r.die(push, not seen)


func _lying_gun(e: Dictionary, dt: float) -> void:
	var g: Node3D = e.gun
	if e.gun_t < 1.0:
		e.gun_t = minf(1.0, e.gun_t + dt * 2.3)
		var k: float = e.gun_t
		var tr: Transform3D = e.gun_from.interpolate_with(e.gun_to, k)
		tr.origin.y = lerpf(e.gun_from.origin.y, e.gun_to.origin.y, k * k)
		g.global_transform = tr
	elif e.gun_t < 2.0:
		e.gun_t = 2.0
		g.global_transform = e.gun_to
	e.gun_look -= dt
	if e.gun_look <= 0.0:
		e.gun_look = 0.5
		# taken out of the pockets: it lies there no longer
		for b in raid.boxes:
			if is_instance_valid(b) and b.actor == e.a:
				g.visible = b.inv == null or b.inv.count(e.gun_id) > 0


# ================================================================== lights and models of events
func _glow(col: Color, e := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _model(nm: String, p: Vector2, yaw := 0.0, tall := false) -> Node3D:
	var root := Node3D.new()
	root.position = to3(p, scenery.rest(p / PXM))
	root.rotation.y = yaw
	add_child(root)
	Mats.put(root, Props3D.mesh(nm), scenery.tall_mat if tall else scenery.low_mat)
	return root


## Burning signal flare stuck in the ground with a flickering red light.
func flare_model(p: Vector2) -> Node3D:
	var root := _model("flare", p)
	var l := OmniLight3D.new()
	l.name = "light"
	l.light_color = Color(1.0, 0.32, 0.22)
	l.light_energy = 5.0
	l.omni_range = 9.0
	l.shadow_enabled = true
	l.position = Vector3(0.05, 0.6, 0)
	root.add_child(l)
	flares.append(root)
	return root


func flare_flicker(root: Node3D, t: float) -> void:
	var l: OmniLight3D = root.get_node_or_null("light")
	if l:
		l.light_energy = 4.6 + 1.2 * sin(t * 23.0) + 0.8 * sin(t * 37.0 + 1.0) + randf_range(-0.5, 0.5)


func flare_out(root: Node3D) -> void:
	var l: OmniLight3D = root.get_node_or_null("light")
	if l:
		l.queue_free()
	flares.erase(root)


## Pickup truck of the wardens, front along ang, headlights on.
func truck_model(p: Vector2, ang: float) -> Node3D:
	var root := _model("truck", p, -ang, true)
	(root.get_child(0) as MeshInstance3D).material_overlay = Mats.xray(Color(SIL_FRIEND, 0.045))      # it may park behind trees
	for z in [-0.65, 0.65]:
		var hl := SpotLight3D.new()
		hl.light_color = Color(1.0, 0.93, 0.78)
		hl.light_energy = 5.0
		hl.spot_range = 16.0
		hl.spot_angle = 28.0
		hl.shadow_enabled = z > 0.0
		hl.position = Vector3(2.55, 0.85, z)
		hl.rotation = Vector3(-0.1, -PI / 2, 0)
		root.add_child(hl)
	return root


## Things the player sets up for side work: a listening probe, a direction finder, a buried cache.
func spot_model(kind: String, at: Vector2) -> void:
	_model(kind if kind in ["probe", "finder", "cache"] else "probe", at + Vector2(14, -11), 0.3)      # beside him, not behind him


## Shadow of the transport plane sweeping over the ground (the plane itself is far above the camera).
func plane_shadow(from: Vector2, to: Vector2, dur: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q := func(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
		for v in [a, b, c, a, c, d]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(v.x, 0, v.y))
	q.call(Vector2(-5.2, -0.35), Vector2(4.6, -0.75), Vector2(4.6, 0.75), Vector2(-5.2, 0.35))
	q.call(Vector2(4.6, -0.75), Vector2(5.6, -0.3), Vector2(5.6, 0.3), Vector2(4.6, 0.75))
	for s in [-1.0, 1.0]:
		q.call(Vector2(0.3, 0.7 * s), Vector2(1.9, 0.7 * s), Vector2(1.5, 7.2 * s), Vector2(0.6, 7.2 * s))
		q.call(Vector2(-5.0, 0.36 * s), Vector2(-4.0, 0.42 * s), Vector2(-4.3, 2.5 * s), Vector2(-4.9, 2.5 * s))
		for z in [2.2, 4.3]:
			q.call(Vector2(1.75, (z - 0.28) * s), Vector2(2.7, (z - 0.2) * s), Vector2(2.7, (z + 0.2) * s), Vector2(1.75, (z + 0.28) * s))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.0, 0.0, 0.02, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = -20
	var mi := Mats.put(self, st.commit(), m, to3(from, 0.1), -(to - from).angle(), false)
	var tw := create_tween()
	tw.tween_property(mi, "position", to3(to, 0.1), dur)
	tw.tween_callback(mi.queue_free)


## Supply drop: crate under a parachute. airdrop_update() moves it.
func airdrop_model(pos: Vector2, h: float) -> Node3D:
	var root := _model("airdrop", pos)
	root.position.y = h
	var ch := Node3D.new()
	ch.name = "chute"
	root.add_child(ch)
	Mats.put(ch, Props3D.mesh("chute"), Mats.prop({"out": 0.0, "wear": 0.0}))
	return root


func airdrop_update(root: Node3D, h: float, t: float) -> void:
	root.position.y = h
	root.rotation.z = sin(t * 1.3) * 0.08 * minf(1.0, h)
	root.rotation.x = cos(t * 1.1) * 0.06 * minf(1.0, h)
	if h <= 0.0:
		root.rotation = Vector3.ZERO
		var ch := root.get_node_or_null("chute")
		if ch:            # the canopy collapses beside the crate
			var tw := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(ch, "scale", Vector3(0.95, 0.07, 0.75), 1.1)
			tw.parallel().tween_property(ch, "position", Vector3(2.75, 0.02, 0.75), 1.1)
			tw.tween_callback(func():
				ch.scale = Vector3.ONE
				ch.position = Vector3.ZERO
				(ch.get_child(0) as MeshInstance3D).mesh = Props3D.mesh("chute_down")
				scenery.pressed.append(Vector4(root.position.x + 2.75, root.position.z + 0.75, 2.9, 1.0)))


func refresh_facility(fid: String) -> void:
	for pr in raid.map.props:
		if pr.kind == "facility" and (pr.fac == fid or fid == "generator"):
			scenery.facility(pr)


# ================================================================== marks on the ground (Decals.sink)
func add_decal_tex(t: Texture2D, p: Vector2, rot: float, mod: Color) -> void:
	var nm := t.resource_path.get_file().get_basename()
	if nm.begins_with("blood"):
		fx.blood(int(nm.right(1)) % 4, p, rot, mod.a)
	elif nm == "casing":
		fx.casing(p, rot)


func add_decal_px(p: Vector2, col: Color, s: int) -> void:
	fx.drop(p, col, s)


## A bullet hit a wall / a tree, a crate, a car (pos: logic px, baked at gun height).
func hit_wall(pos: Vector2, nrm: Vector2) -> void:
	fx.hole(pos, nrm)


func hit_thing(_pos: Vector2, _nrm: Vector2) -> void:
	pass


# ================================================================== post
func _quad(shader: String, prio: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hd/%s.gdshader" % shader)
	m.render_priority = prio
	m.set_shader_parameter("noise_tex", Mats.tex("noise"))
	var mi := MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	mi.material_override = m
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 0, -2.0)
	cam.add_child(mi)
	return m


func _post() -> void:
	post_mat = _quad("post", -10)
	post_mat.set_shader_parameter("rays", raid.ray_tex)
	veil_mat = _quad("veil", -9)


func _update_post(dt: float) -> void:
	var p: Player = raid.player
	var hub: bool = raid.is_hub()
	var eye := p.global_position + _walk_offset
	post_mat.set_shader_parameter("eye", eye + Vector2(0, -8))
	post_mat.set_shader_parameter("aim", p.aim_dir.angle())
	post_mat.set_shader_parameter("cone_half", raid.cone_half)
	var rg: float = raid.player_cone()
	if p.aiming and p.weapon and p.weapon.def.get("scope", false):
		rg = 420.0
	post_mat.set_shader_parameter("cone_range", rg)
	post_mat.set_shader_parameter("near_r", raid.near_r)
	post_mat.set_shader_parameter("max_dist", raid.MAX_DIST)
	post_mat.set_shader_parameter("fog_enabled", 1.0 if (raid.fog_enabled and not p.dead) else 0.0)
	var dark: Color = (day.look.dark as Color).lerp(Color.WHITE, clampf(0.8 * lightning_k, 0.0, 1.0))
	post_mat.set_shader_parameter("dark", Vector3(dark.r, dark.g, dark.b))
	post_mat.set_shader_parameter("cloud_k", float(day.look.cloud) * (1.0 - rain_k) * (1.0 - clampf(lightning_k, 0.0, 1.0)))
	post_mat.set_shader_parameter("vig", day.look.vig)
	var lies := day.mist_now()
	post_mat.set_shader_parameter("mist", lies)
	veil_mat.set_shader_parameter("lie", lies if Game.quality == 0 else 0.0)
	veil_mat.set_shader_parameter("lie_col", day.mist_flat())
	var fogw := 1.0 if Game.raid_fog and not hub else 0.0
	veil_mat.set_shader_parameter("mist", fogw)
	veil_mat.set_shader_parameter("eye", eye / PXM)
	var hz: Color = day.look.hor
	veil_mat.set_shader_parameter("mist_col", Vector3(hz.r, hz.g, hz.b) * 0.3 + Vector3(0.015, 0.02, 0.026))
	var fl: float = raid.damage_flash
	if lightning_k * 0.6 > fl:
		veil_mat.set_shader_parameter("flash", Vector4(0.82, 0.88, 1.0, lightning_k * 0.012))
		veil_mat.set_shader_parameter("flash_rim", 0.0)
	else:
		veil_mat.set_shader_parameter("flash", Vector4(0.2, 0.003, 0.003, minf(fl, 1.0) * 0.42))
		veil_mat.set_shader_parameter("flash_rim", 1.0)
	rad_fx = lerpf(rad_fx, clampf(raid.rad_dose / 4.5, 0.0, 1.0), 0.08)
	veil_mat.set_shader_parameter("rad_fx", rad_fx)
	# badly hurt: heartbeat, and the rims turn red with it
	var hr: float = p.hp / maxf(1.0, p.max_hp)
	var want := 0.0 if (p.dead or hub or raid.state != "play") else clampf((0.35 - hr) / 0.25, 0.0, 1.0)
	if p.dead and not hub:
		want = 1.0
	hurt_k = move_toward(hurt_k, want, dt * (0.8 if p.dead else 1.5))
	beat = maxf(0.0, beat - dt * 2.4)
	beat_t -= dt
	if hurt_k > 0.05 and beat_t <= 0.0 and not p.dead:
		beat_t = lerpf(1.15, 0.6, hurt_k)
		beat = 1.0
		Sfx.ui("heartbeat", lerpf(-15.0, -3.0, hurt_k))
	veil_mat.set_shader_parameter("hurt", hurt_k * (0.6 + 0.4 * beat))


## What every shader of the scene wants to know: where the player is, whether he is indoors, hidden, how wet it is.
func _globals(dt: float) -> void:
	var p: Player = raid.player
	var map: MapData = raid.map
	var others: Array = []
	if not raid.is_hub() and not scenery.walls.here.is_empty():
		for e in shown:
			if is_instance_valid(e.a) and e.a != p and not e.a.dead and e.a.modulate.a > 0.5 and e.a.global_position.distance_squared_to(p.global_position) < 240.0 * 240.0:
				others.append(map.cell_of(e.a.global_position))
	scenery.walls.follow(map.cell_of(p.global_position), others, dt)
	RenderingServer.global_shader_parameter_set("gp_time", fmod(Game.ms() / 1000.0 if Game._film else Time.get_ticks_usec() / 1e6, 3600.0))
	var c := to3(p.global_position + _walk_offset, 0.95)
	var uv := cam.unproject_position(c) / Vector2(get_viewport().get_visible_rect().size)
	var z := -(cam.global_transform.affine_inverse() * c).z
	player_hidden = _behind_wall(p.global_position)
	wall_hole = move_toward(wall_hole, 1.0 if player_hidden else 0.0, dt * 6.0)
	var r := HOLE if see_through and not raid.title_mode else 0.0
	RenderingServer.global_shader_parameter_set("gp_hole", Vector4(uv.x, uv.y, z, r))
	var wet := 0.0 if raid.is_hub() else rain_k
	RenderingServer.global_shader_parameter_set("gp_env", Vector4(wet, power, r * smoothstep(0.0, 1.0, wall_hole), wind * lerpf(1.0, 1.5, rain_k)))


## How high a wall at p (px) stands right now.
func cut_height(p: Vector2) -> float:
	return scenery.walls.height(raid.map.cell_of(p))


## Does a wall stand between the camera and somebody at p? From a few points of his body the way to the camera is
## followed only as far as the lens. A low or level camera ray may
## never rise above the walls.
func _behind_wall(p: Vector2) -> bool:
	var map: MapData = raid.map
	var g := to3(p)
	var side := cam.global_basis.x
	var eye := cam.get_camera_transform().origin
	for y: float in [0.25, 0.85, 1.45]:
		for x: float in [-0.2, 0.2]:
			var q := g + side * x + Vector3(0, y, 0)
			var ray := eye - q
			var length := ray.length()
			var d := ray.normalized()
			var t := 0.3
			while t < length and q.y + d.y * t < WALL_H:
				var r := q + d * t
				var wc := Vector2i(floori(r.x), floori(r.z))
				if map.wall_at(wc) >= 0 and r.y < scenery.walls.stands(wc):
					return true
				t += 0.25
	return false


func _draw_overlay() -> void:
	for q: Dictionary in melee_swings:
		var k := clampf(float(q.t) / 0.28, 0.0, 1.0)
		var c := screen_of(q.p, GUN_H * 0.72)
		var dir := screen_dir(q.p, q.d)
		var rad := maxf(34.0, screen_of(q.p + q.d * float(q.reach), GUN_H * 0.72).distance_to(c))
		var a := dir.angle()
		var alpha := (1.0 - k) * 0.95
		var style: String = str(q.get("style", "push"))
		if style == "stab":
			var start := c + dir * rad * 0.12
			var tip := c + dir * rad * (0.82 + 0.18 * k)
			overlay.draw_line(start, tip, Color(1.0, 0.88, 0.4, alpha), 3.0, true)
			overlay.draw_line(start + Vector2(-dir.y, dir.x) * 3.0, tip + Vector2(-dir.y, dir.x) * 3.0, Color(1.0, 0.98, 0.74, alpha * 0.7), 1.5, true)
		else:
			var sweep := 1.25 if style == "chop" else (1.05 if style == "swing" else 0.7)
			var end_angle := a + (0.22 if style == "chop" else 0.12)
			overlay.draw_arc(c, rad, a - sweep, end_angle, 22, Color(1.0, 0.78, 0.3, alpha), 3.0, true)
			overlay.draw_arc(c, rad * 0.82, a - sweep * 0.88, end_angle - 0.05, 18, Color(1.0, 0.96, 0.72, alpha * 0.8), 1.5, true)
	for n in raid.fx.numbers:
		var a := clampf(n.t / 0.3, 0.0, 1.0)
		var col: Color = n.col
		col.a = a
		var t0: float = 0.9
		var drift: float = 18.0 * (t0 * t0 - n.t * n.t) / (2.0 * t0)        # what Fx has moved it already
		var w := to3(n.pos + Vector2(0, 30.0 + drift), 1.95 + 0.7 * (1.0 - (n.t / t0) * (n.t / t0)))
		if cam.is_position_behind(w):
			continue
		var pos := cam.unproject_position(w) - Vector2(Game.font.get_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5, 0)
		overlay.draw_string_outline(Game.font, pos, n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0.06, 0.03, 0.02, a * 0.9))
		overlay.draw_string(Game.font, pos, n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)


# ================================================================== frame
func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	if mist > 0.0:
		var mt := mist0 * (1.0 - smoothstep(240.0, 720.0, raid.raid_time))
		if absf(mt - mist) > 0.01 or mt == 0.0:
			mist = mt
			_weather()
	_update_camera()
	beams.clear()
	gear_t -= dt
	if gear_t <= 0.0 and not actors.is_empty():      # a vest or a pack put on or taken off
		gear_t = 0.4
		var e: Dictionary = actors[0]
		if e.rig is Rig3D and not e.rig.dead:
			e.rig.wear(_wear(raid.player))
	_globals(dt)
	_sync_actors(dt)
	_sync_player_torch()
	_sync_lights()
	lamps.update(dt)
	for q in scenery.box_nodes:
		var lit: bool = is_instance_valid(q[0]) and q[0].highlight > 0.0
		if lit or q.size() > 2:
			var k := 0.55 + 0.35 * sin(Game.ms() * 0.008) if lit else 0.0
			q[1].set_instance_shader_parameter("glow_add", Vector4(1.0, 0.78, 0.34, k))
			q.resize(3 if lit else 2)
	if town:
		town.update(dt)
	if yard:
		yard.update(dt)
	if flock and raid.crows:
		flock.update(raid.crows.birds, Vector2(mid.x, mid.z) * PXM)
	# grass bends under feet
	var feet: Array = []
	for e in shown:
		if e.rig and e.rig.visible and is_instance_valid(e.a):
			var q: Vector3 = e.rig.chest_w if e.rig.dead else e.rig.position
			feet.append(Vector4(q.x, q.z, 0.9 if e.rig.dead else 0.6, 1.0))
	scenery.follow(mid, feet)
	_update_post(dt)
	fx.update(dt)
	for i in range(melee_swings.size() - 1, -1, -1):
		melee_swings[i].t += dt
		if melee_swings[i].t >= 0.28:
			melee_swings.remove_at(i)
	overlay.queue_redraw()
	ms = (Time.get_ticks_usec() - t0) / 1000.0
