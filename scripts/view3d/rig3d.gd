class_name Rig3D
extends Node3D
## Everything that walks on two legs, moved by code: steps that match the speed (feet stay where they were set down),
## hips that turn into the movement while chest and gun stay on the target, two-bone arms that hold the gun, reload,
## pump, strike, throw, and a body that really falls when it dies. The mesh comes from People3D, the guns from Guns3D.
## feed() reads a game actor; the lab sets the same fields by hand.

const P := preload("res://scripts/view3d/people3d.gd")
const TransportModel := preload("res://scripts/view3d/transport.gd")

enum { RELAX, READY, AIM, SPRINT }

# ---- what the body is told
const SEAT := 0.36                 # m: height of logs and benches
const FILL := 0.4                  # light of their own (prop shader), so that people stand out in rain and shade

var vel := Vector2.ZERO            # m/s on the map (x, z)
var face := 0.0                    # where it aims or looks (yaw, 0 = +z)
var stance := RELAX
var aim_k := 0.0                   # 0 hip / ready, 1 shouldered iron-sight aim
var aim_pitch := 0.0               # radians: + raises muzzle to an eave, - lowers it at the feet
var crouch := 0.0
var ride_kind := ""
var ride_phase := 0.0
var push_steps := 0.0
var foot_push := 0.0
var pushing := false
var sit := 0.0                     # 1: on a log or a bench (the seat is SEAT high)
var warm := 0.0                    # 1: hands held out to a fire
var reload := -1.0                 # 0..1
var reload_kind := 0               # 0 magazine, 1 shell by shell, 2 clearing a jam
var pump := 0.0                    # 1..0 after a shot
var use := -1.0                    # 0..1 bandaging, eating
var use_item := ""
var strike := -1.0                 # 0..1 melee swing
var strike_kind := ""              # gun: butt, empty hand: punch, tool: held_melee
var strike_charged := false        # swing starts from the held wind-up (no second pull-back)
var strike_left := false           # bare-hand swing uses the left fist
var charge := 0.0                  # 0..1 charge held on a melee wind-up
var charge_left := false           # bare-hand wind-up is for the left fist
var throwing := -1.0
var react_t := 0.0                 # 3D recoil after a close-range hit
var react_dir := Vector2.RIGHT
var react_style := ""
var kick := 0.0
var kick_up := 0.0
var seen := 1.0                    # how visible (fog of war)
var act := ""                      # beasts: windup, lunge, roar, charge, dazed, chase, listen
var act_t := 0.0
var talk := 0.0

# ---- parts
var kind := ""
var d: Dictionary
var rest := PackedVector3Array()
var sk := Skeleton3D.new()
var mi := MeshInstance3D.new()
var gun_root := Node3D.new()
var gun_mi: Array = []             # main, mag, slide
var g: Guns3D.Gun
var gun_key := ""
var item_mi := MeshInstance3D.new()
var item_name := ""
var held_melee := ""               # actual tool in the weapon slot, separate from a firearm
var beast := false
var big := 1.0                     # size of the strides
var hero: Hero3D                   # the player: a figure of his own, with cloth that moves
var wind := true                   # a breeze in his clothes

# ---- memory of the motion
var yaw := 0.0                     # smoothed facing
var leg_yaw := 0.0
var ph := 0.0
var spd := 0.0
var back := false
var turning := false
var turn_t := 0.0
var g_pos := Vector3(-0.13, -0.1, 0.2)
var g_rot := Quaternion.IDENTITY
var lean := Vector2.ZERO
var lean_v := Vector2.ZERO
var last_vel := Vector2.ZERO
var t := 0.0
var fresh := true
var off_k := 0.0                   # left hand off the gun
var muzzle := Vector3.ZERO         # world
var head_w := Vector3.ZERO
var hand_l := Vector3.ZERO
var chest_w := Vector3.ZERO
var stepped := false               # a foot came down in this update
var foot_w := Vector3.ZERO
var _flash := -1.0
var _pose: Array = []

# ---- falling
var dead := false
var still := false
var hurry := 0           # steps of an unseen fall still to be worked out
var rp := PackedVector3Array()
var ro := PackedVector3Array()
var links: Array = []
var fall_t := 0.0
var solid := Callable()            # (Vector2 m) -> bool


func setup(kind_: String, opt := {}) -> void:
	kind = kind_
	d = P.dims(kind)
	rest = P.rest(d)
	beast = d != P.MAN
	big = d.hip_h / 0.93
	for i in P.BONES:
		sk.add_bone("b%d" % i)
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, rest[i]))
		sk.set_bone_pose(i, Transform3D(Basis.IDENTITY, rest[i]))
	if kind == "player":
		Hero3D.add_bones(sk)
		hero = Hero3D.new(self)
	add_child(sk)
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	mi.material_override = Hero3D.material() if hero else Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.5, "line": 0.014, "fill": FILL})
	var r := 1.5 * big
	mi.custom_aabb = AABB(Vector3(-r, -0.3, -r), Vector3(r * 2.0, 2.7 * big, r * 2.0))
	wear(opt)
	add_child(gun_root)
	for i in 3:
		var m := MeshInstance3D.new()
		m.material_override = Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.22, "line": 0.011, "fill": FILL})
		gun_root.add_child(m)
		gun_mi.append(m)
	# Hand tools get their own brighter outline so they stay legible against the
	# forest floor and cannot be mistaken for a muzzle flash or tracer.
	item_mi.material_override = Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.05, "line": 0.02, "fill": 0.55})
	add_child(item_mi)
	_pose.resize(P.BONES)


var _hero_outfit := {}


## Clothes: vest, pack and so on override what the kind wears.
func wear(opt: Dictionary) -> void:
	if hero:
		if mi.mesh and _hero_outfit == opt:
			return
		_hero_outfit = opt.duplicate()
		mi.mesh = Hero3D.mesh(opt)
		hero.dress(opt)
		return
	mi.mesh = P.mesh(kind, opt)


func set_gun(id: String, mods := {}) -> void:
	var key := id + str(mods)
	if key == gun_key:
		return
	gun_key = key
	g = null
	gun_root.visible = id != ""
	if id == "":
		return
	g = Guns3D.make(id, mods)
	gun_mi[0].mesh = g.mesh
	gun_mi[1].mesh = g.mag_mesh
	gun_mi[2].mesh = g.slide_mesh


func hold(name_: String) -> void:
	if name_ == item_name:
		return
	item_name = name_
	item_mi.mesh = Guns3D.item(name_) if name_ != "" else null


# ------------------------------------------------------------------ from the game
func feed(a: Actor) -> void:
	react_t = a.melee_react_t
	react_dir = a.melee_react_dir
	react_style = a.melee_react_style
	vel = a.velocity / 16.0
	face = atan2(a.aim_dir.x, a.aim_dir.y)
	aim_pitch = 0.0
	kick = a.gun_kick
	kick_up = a.rot_kick
	charge = 0.0
	charge_left = false
	strike_charged = false
	strike_left = false
	if a is Mutant:
		_feed_mutant(a)
		return
	if a is Player:
		ride_kind = ""
		pushing = false
		sit = 0.0
		if a.riding():
			var vehicle: Dictionary = a.raid.transport.active
			ride_kind = vehicle.kind
			ride_phase = a.raid.transport.draw_phase
			push_steps = a.raid.transport.draw_steps
			pushing = a.raid.transport.backing
			vel = Vector2.ZERO
			var heading: Vector2 = a.raid.transport.draw_heading
			face = atan2(heading.x, heading.y)
			yaw = face
			leg_yaw = face
			sit = 1.0 if ride_kind == "boat" else 0.0
			stance = RELAX
			crouch = 0.0
			set_gun("")
			held_melee = ""
			return
		foot_push = 0.0
	var w := a.weapon
	if w and w.def.get("melee", false):
		# A hand tool is not a gun. Hiding gun_root prevents the 3D view from
		# looking like a ranged weapon while the tool is equipped.
		set_gun("")
		held_melee = w.id
		pump = 0.0
		reload = -1.0
	elif w:
		held_melee = ""
		set_gun(w.id, w.def.get("mods", {}))
		pump = clampf(w.pump / 0.35, 0.0, 1.0)
		reload = clampf(1.0 - w.reloading / maxf(w.reload_total, 0.01), 0.0, 1.0) if w.is_reloading() else -1.0
		reload_kind = 2 if w.clearing else (1 if w.id in ["toz12", "mr3", "db12", "rv44"] else 0)
	else:
		held_melee = ""
		set_gun("")
		reload = -1.0
	gun_root.visible = g != null and react_t <= 0.0
	var sp := vel.length()
	crouch = 0.0
	if a is Player:
		var p: Player = a
		var now := Game.ms() / 1000.0
		# Firearms tilt with the picked surface: muzzle up at the roof lip, down at the
		# ground by the feet; the body faces the actual impact spot, not the gun plane.
		if g != null:
			aim_pitch = clampf(p.aim_pitch, -1.2, 1.2)
			if p.aim_visual_dir.length_squared() > 0.01:
				face = atan2(p.aim_visual_dir.x, p.aim_visual_dir.y)
		stance = SPRINT if p.sprinting and sp > 4.8 else (AIM if p.aiming else READY)
		if p.raid and p.raid.is_hub():
			# In camp a held firearm stays at hip-ready (never meters away in the
			# relaxed empty-hand pose), so right-click can raise it into iron sights.
			if p.sprinting and sp > 4.8:
				stance = SPRINT
			elif g != null:
				stance = AIM if p.aiming else READY
			else:
				stance = RELAX
		strike_kind = "butt" if g != null else ("tool" if held_melee != "" else "punch")
		charge = p.melee_charge_k if p.melee_charging else 0.0
		charge_left = p.melee_charge_left if p.melee_charging else false
		strike_charged = p.melee_swing_charged
		strike_left = p.melee_swing_left
		if Input.is_action_pressed("walk") and not AutoTest.active:
			crouch = 0.75
		use = clampf(1.0 - p.use_timer / maxf(p.use_total, 0.01), 0.0, 1.0) if p.use_timer > 0.0 else -1.0
		use_item = p.use_item
		# Use the same cooldown the melee actually started with (fist 0.70s,
		# elbow 0.62s, butt 0.66s, tool from its def) so the swing animation starts at once.
		var melee_total := float(p._active_melee_stats().get("melee_cd", 0.55))
		strike = 1.0 - (p.melee_cd - now) / melee_total if p.melee_cd > now else -1.0
		throwing = 1.0 - (p.throw_cd - now) / 0.9 if p.throw_cd > now else -1.0
	elif a is Raider:
		var r: Raider = a
		match r.state:
			Raider.S.COMBAT, Raider.S.COVER:
				stance = AIM if sp < 4.4 or r.can_see else SPRINT
				crouch = 0.8 if r.state == Raider.S.COVER and sp < 0.6 else 0.0
			Raider.S.INVESTIGATE, Raider.S.SEARCH:
				stance = READY
			_:
				stance = RELAX
		if r.sniper and r.glint > 0.02:
			stance = AIM
			crouch = 0.55
	else:
		stance = RELAX


func _feed_mutant(m: Mutant) -> void:
	act_t = m.state_t
	match m.state:
		Hound.S.WINDUP:
			act = "windup"
		Hound.S.LUNGE:
			act = "lunge"
		Hound.S.RECOVER:
			act = "recover"
		Hound.S.CHASE:
			act = "chase"
		Mutant.LISTEN:
			act = "listen"
		Mutant.ROAR:
			act = "roar"
		Mutant.CHARGE:
			act = "charge"
		Mutant.DAZED:
			act = "dazed"
		_:
			act = ""


# ------------------------------------------------------------------ helpers
static func _rot2(v: Vector2, a: float) -> Vector2:      # into a frame turned by yaw a
	var c := cos(a)
	var s := sin(a)
	return Vector2(v.x * c - v.y * s, v.x * s + v.y * c)


static func _k(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)


func _bone(bone: int, bs: Basis, at: Vector3) -> void:
	_pose[bone] = at
	sk.set_bone_pose(bone, Transform3D(bs, at))


static func _seg(dir: Vector3, n: Vector3) -> Basis:
	return Basis(n, -dir, n.cross(-dir))


## Charge wind-up fist offset from the shoulder (side: +1 left, -1 right).
## The hand stays near the front of the chest while the elbow bends back, then
## arcs out and back to the held position beside the shoulder. The final point
## matches the charged swing's starting wind so release has no snap.
static func _charge_hand_offset(side: float, u: float) -> Vector3:
	var p0 := Vector3(side * 0.06, -0.50, 0.03)
	var p1 := Vector3(side * 0.09, -0.22, 0.14)
	var p2 := Vector3(side * 0.15, -0.03, 0.08)
	var p3 := Vector3(side * 0.21, 0.05, -0.06)
	var p4 := Vector3(side * 0.11, 0.08, -0.17)
	if u <= 0.35:
		return p0.lerp(p1, smoothstep(0.0, 0.35, u))
	if u <= 0.60:
		return p1.lerp(p2, smoothstep(0.35, 0.60, u))
	if u <= 0.82:
		return p2.lerp(p3, smoothstep(0.60, 0.82, u))
	return p3.lerp(p4, smoothstep(0.82, 1.0, u))


## Pole blended from the relaxed arm to the charged one so the elbow/upper-arm
## roll never jumps and stays well off the shoulder-to-hand axis.
static func _charge_pole(side: float, u: float) -> Vector3:
	return Vector3(side * 0.30, -0.10, -1.0).lerp(
		Vector3(side * 0.55, -0.25, -0.65), smoothstep(0.0, 1.0, u))


## Two bones from s toward h; the joint leans to pole. Returns where the end really is.
func _limb(b0: int, s: Vector3, h: Vector3, la: float, lb: float, pole: Vector3, sgn: float, foot: Variant = null) -> Vector3:
	var v := h - s
	var ln := clampf(v.length(), absf(la - lb) + 0.02, (la + lb) * 0.998)
	var dir := v.normalized() if v.length() > 0.001 else Vector3.DOWN
	var perp := pole - dir * pole.dot(dir)
	perp = perp.normalized() if perp.length_squared() > 1e-6 else dir.cross(Vector3.RIGHT).normalized()
	var ca := clampf((la * la + ln * ln - lb * lb) / (2.0 * la * ln), -1.0, 1.0)
	var e := s + dir * la * ca + perp * la * sqrt(1.0 - ca * ca)
	var end := s + dir * ln
	var n := dir.cross(perp).normalized() * sgn
	var d1 := (e - s).normalized()
	var d2 := (end - e).normalized()
	_bone(b0, _seg(d1, n), s)
	var b2 := _seg(d2, n)
	_bone(b0 + 1, b2, e)
	_bone(b0 + 2, foot if foot != null else b2, end)
	return end


# ------------------------------------------------------------------ one step of the animation
func update(dt: float) -> void:
	if dead:
		if not still:
			_fall(dt)
			if hero:
				hero.step(dt)
		return
	t += dt
	stepped = false
	if fresh:
		fresh = false
		yaw = face
		leg_yaw = face
		ph = randf()
		t = randf() * 10.0
	var sp := vel.length()
	spd = lerpf(spd, sp, _k(14.0, dt))
	yaw = lerp_angle(yaw, face, _k(22.0 if not beast else 9.0, dt))
	rotation.y = yaw
	if beast:
		_beast(dt)
	else:
		_person(dt)
	if hero:
		hero.step(dt)


func _gait(dt: float, half: float, idle_l: Vector3, idle_r: Vector3) -> Array:
	# returns [left foot, right foot, pitch l, pitch r, hip bob, w] in the frame of the legs
	var v := spd / big
	var w := smoothstep(0.12, 0.8, v)
	var cad := 0.0
	var pts := [[0.0, 0.62], [0.5, 0.7], [1.5, 0.95], [3.0, 1.35], [4.6, 1.62], [7.2, 1.9], [14.0, 2.6]]
	for i in pts.size() - 1:
		if v <= pts[i + 1][0] or i == pts.size() - 2:
			cad = lerpf(pts[i][1], pts[i + 1][1], clampf((v - pts[i][0]) / (pts[i + 1][0] - pts[i][0]), 0.0, 1.0))
			break
	var duty := clampf(0.64 - 0.05 * v, 0.3, 0.64)
	var ln := minf(v * duty / cad, 1.05)
	var rise := 0.07 + 0.052 * v
	var last := ph
	ph = fposmod(ph + cad * dt, 1.0)
	var m := _rot2(vel.normalized() if vel.length() > 0.05 else Vector2(sin(leg_yaw), cos(leg_yaw)), leg_yaw)
	var out: Array = []
	var pit: Array = []
	for i in 2:
		var p := fposmod(ph + 0.5 * i, 1.0)
		var q := fposmod(last + 0.5 * i, 1.0)
		if q > p and w > 0.3:
			stepped = true
		var along := 0.0
		var up := 0.0
		var pi_ := 0.0
		if p < duty:
			var s := p / duty
			along = lerpf(0.5, -0.5, s) * ln
			pi_ = smoothstep(0.62, 1.0, s) * 0.75 - smoothstep(0.12, 0.0, s) * 0.22
			up = smoothstep(0.62, 1.0, s) * 0.07
		else:
			var s := (p - duty) / (1.0 - duty)
			along = lerpf(-0.5, 0.5, s * s * (3.0 - 2.0 * s)) * ln
			up = 0.07 * (1.0 - s) + sin(PI * pow(s, 0.75)) * rise
			pi_ = lerpf(0.75 + 0.08 * v, -0.22, smoothstep(0.0, 0.85, s))
		var sx := half * (1.0 if i == 0 else -1.0) * lerpf(1.0, 0.62, smoothstep(2.0, 6.0, v))
		# a foot that crosses over steps in front
		var f := Vector3(sx + m.x * along, 0.08 + up, m.y * along)
		var idle: Vector3 = idle_l if i == 0 else idle_r
		if turning:
			var tp := sin(turn_t * TAU + PI * i)
			idle.y += maxf(tp, 0.0) * 0.07
		out.append((idle.lerp(f, w)) * Vector3(1, 1, 1))
		pit.append(pi_ * w * (signf(m.y) if absf(m.y) > 0.3 else 0.4))
	var bob := -0.016 * cos(ph * TAU * 2.0) * smoothstep(0.3, 1.5, v) * (1.0 - smoothstep(2.6, 4.0, v)) \
		- 0.032 * cos((ph - duty * 0.5) * TAU * 2.0) * smoothstep(2.6, 4.0, v)
	if stepped:
		var i := 0 if fposmod(ph, 1.0) < 0.5 else 1
		var o: Vector3 = out[i]
		foot_w = global_transform * (Basis(Vector3.UP, leg_yaw - yaw) * Vector3(o.x, 0, o.z))
	return [out[0], out[1], pit[0], pit[1], bob, w]


func _turn_legs(dt: float, off: float) -> void:
	var sp := vel.length()
	if sp > 0.3:
		turning = false
		var mv := atan2(vel.x, vel.y)
		var diff := wrapf(mv - yaw, -PI, PI)
		back = absf(diff) > (1.65 if back else 2.0)
		var fwd := mv + (PI if back else 0.0)
		leg_yaw = lerp_angle(leg_yaw, yaw + clampf(wrapf(fwd - yaw, -PI, PI), -1.15, 1.15), _k(11.0, dt))
	else:
		var diff := wrapf(yaw + off - leg_yaw, -PI, PI)
		if absf(diff) > 0.85:
			turning = true
		if turning:
			turn_t += dt * 2.4
			leg_yaw += clampf(diff, -7.0 * dt, 7.0 * dt)
			if absf(diff) < 0.05:
				turning = false
	# the waist only turns so far
	var rel := wrapf(leg_yaw - yaw, -PI, PI)
	leg_yaw = yaw + clampf(rel, -1.3, 1.3)


static func _lean_basis(l: Vector2) -> Basis:       # l: how far to lean toward (x, z), radians
	var a := l.length()
	if a < 0.0005:
		return Basis.IDENTITY
	return Basis(Vector3(l.y, 0, -l.x) / a, a)


func _person(dt: float) -> void:
	var armed := g != null or held_melee != ""
	var long := g != null and g.style == "long"
	# Smooth raise/lower between hip-ready and iron sights; any butt strike
	# drops the sight picture so the stock swings freely.
	var want_aim := 1.0 if stance == AIM and g != null and reload < 0.0 and not (strike >= 0.0 and strike_kind == "butt") else 0.0
	aim_k = lerpf(aim_k, want_aim, _k(14.0, dt))
	_turn_legs(dt, -0.45 if long and stance != RELAX else -0.12)
	var ly := wrapf(leg_yaw - yaw, -PI, PI)
	var cr := crouch
	var wide := 0.1
	var ga := _gait(dt, wide, Vector3(0.125, 0.08, 0.1 + 0.05 * cr), Vector3(-0.125, 0.08, -0.1 - 0.12 * cr))
	var w: float = ga[5]
	# the body leans into speed and against braking
	var acc := (vel - last_vel) / maxf(dt, 0.001)
	last_vel = vel
	var lv := _rot2(vel, yaw)
	var la := _rot2(acc, yaw)
	var want := lv * (0.026 if stance != SPRINT else 0.04) + la.limit_length(30.0) * 0.005
	lean_v += (want - lean) * 130.0 * dt
	lean_v *= exp(-15.0 * dt)
	lean += lean_v * minf(dt, 0.05)
	lean = lean.limit_length(0.5)
	var breath := sin(t * 1.7) * (1.0 - w)
	# trunk
	var lb := Basis(Vector3.UP, ly)
	var swing := sin(ph * TAU) * w
	var hb := _lean_basis(lean * 0.45) * lb * Basis(Vector3.UP, -swing * 0.12) * Basis(Vector3(0, 0, 1), cos(ph * TAU) * 0.04 * w)
	var side := lb * Vector3(cos(ph * TAU) * 0.022 * w, 0, 0)
	var drop := 0.02 + 0.035 * w + cr * 0.2 + 0.02 * smoothstep(3.0, 7.0, spd)
	var pp := Vector3(side.x + lean.x * 0.1, d.pelvis - drop + ga[4], side.z + lean.y * 0.1 - cr * 0.06)
	var cyaw := 0.0
	var cpitch := 0.06 + cr * 0.32
	if sit > 0.0:
		pp = pp.lerp(Vector3(0, SEAT + 0.13, -0.04), sit)
		ga[0] = (ga[0] as Vector3).lerp(Vector3(0.15, 0.08, 0.44), sit)
		ga[1] = (ga[1] as Vector3).lerp(Vector3(-0.14, 0.08, 0.36), sit)
		cpitch += (0.2 + 0.1 * warm + 0.03 * sin(t * 0.37)) * sit
	if ride_kind == "bike":
		foot_push = move_toward(foot_push, 1.0 if pushing else 0.0, dt * 8.0)
		pp = Vector3(sin(push_steps * TAU) * 0.026 * foot_push, 1.0 - 0.082 * foot_push, -0.08 + 0.11 * foot_push)
		cpitch = 0.32 - 0.15 * foot_push
		for i in 2:
			var side_sign := 1.0 if i == 0 else -1.0
			var pedal := TransportModel.pedal(ride_phase, side_sign) + Vector3.UP * 0.08
			# Half a cycle planted: as the bike rolls back the planted foot
			# travels the same distance forward in the bike's local frame.
			var u := fposmod(push_steps + i * 0.5, 1.0)
			var lift := maxf(0.0, -sin(u * TAU))
			var ground := Vector3(0.235 * side_sign, 0.08 + 0.085 * lift, 0.035 + (0.25 - absf(u - 0.5)) * 0.96)
			ga[i] = pedal.lerp(ground, foot_push)
			ga[i + 2] = -lift * 0.21 * foot_push
	elif ride_kind == "cart":
		pp.y += 0.6 - 0.045 * (1.0 - sin(ride_phase))
		cpitch += 0.19 - 0.10 * sin(ride_phase)
		for i in 2:
			ga[i] += Vector3.UP * 0.6
	var twist := swing * 0.16 * (1.0 if stance in [RELAX, SPRINT] or not armed else 0.35)
	if armed and g != null and stance in [READY, AIM] and reload < 0.0:
		var ak := smoothstep(0.0, 1.0, clampf(aim_k, 0.0, 1.0))
		cyaw = lerpf(-0.3 if long else -0.1, -0.42 if long else -0.12, ak)
		cpitch += 0.07 * ak
	elif armed and stance == READY:
		cyaw = -0.3 if long else -0.1
	elif stance == SPRINT:
		cyaw = 0.12
		cpitch += 0.1
	if reload >= 0.0 or use >= 0.0:
		cyaw *= 0.4
		cpitch += 0.06
	if armed and g != null and stance in [READY, AIM] and reload < 0.0 and use < 0.0 and strike < 0.0:
		cpitch -= aim_pitch * 0.30       # lean back for a high shot, bend into a low one
	if strike >= 0.0:
		var ss := clampf(strike, 0.0, 1.0)
		if strike_charged and strike_kind == "punch":
			# A charged punch starts from the already-held wind-up: keep the torso
			# aligned with the charge pose and swing straight forward.
			ss = 0.20 + 0.80 * ss
		var sk := sin(clampf(ss * 1.6, 0.0, 1.0) * PI)
		var yaw_dir := -1.0 if (strike_kind == "punch" and strike_left) else 1.0
		cyaw += (sk * -0.75 + 0.2) * yaw_dir
		if strike_kind in ["punch", "elbow", "butt"]:
			cpitch += sk * 0.16
	elif charge > 0.0:
		var ck := smoothstep(0.0, 1.0, clampf(charge, 0.0, 1.0))
		# Match the pose the strike begins from, so releasing the held charge has
		# no torso snap or second wind-up.
		var cs := 0.20 if strike_kind == "punch" else 0.0
		var csk := sin(clampf(cs * 1.6, 0.0, 1.0) * PI)
		var cyaw_dir := -1.0 if (strike_kind == "punch" and charge_left) else 1.0
		cyaw += ck * (csk * -0.75 + 0.2) * cyaw_dir
		if strike_kind in ["punch", "elbow"]:
			cpitch += ck * csk * 0.16
	if throwing >= 0.0:
		cyaw += lerpf(0.5, -0.6, smoothstep(0.15, 0.4, throwing)) * (1.0 - smoothstep(0.55, 0.95, throwing))
	cyaw += twist
	cpitch -= kick * 0.008
	var cb := _lean_basis(lean) * Basis.from_euler(Vector3(cpitch, cyaw, 0))
	if react_t > 0.0:
		# A close hit makes the torso recoil away from the incoming direction.
		# This is intentionally brief and additive to the existing stance.
		var impact := sin(clampf(1.0 - react_t / 0.26, 0.0, 1.0) * PI)
		var impact_basis := Basis(Vector3.UP, atan2(react_dir.x, react_dir.y))
		var impact_side := signf(impact_basis.x.dot(cb.x))
		cb = cb * Basis.from_euler(Vector3(-0.22 * impact, 0.18 * impact_side * impact, 0.0))
	var sb := Basis(hb.get_rotation_quaternion().slerp(cb.get_rotation_quaternion(), 0.55))
	var ps := pp + hb * Vector3(0, d.spine - d.pelvis, 0)
	var pc := ps + sb * Vector3(0, d.chest - d.spine + breath * 0.004, 0)
	_bone(P.HIPS, hb, pp)
	_bone(P.SPINE, sb, ps)
	_bone(P.CHEST, cb, pc)
	# head stays on the target
	var hp := pc + cb * Vector3(0, d.head - d.chest, 0)
	var hroll := 0.0
	var hpitch := 0.02
	var hyaw := 0.0
	if armed and g != null and reload < 0.0 and aim_k > 0.01:
		var ak := smoothstep(0.0, 1.0, clampf(aim_k, 0.0, 1.0))
		if long:
			hroll = 0.16 * ak
		hpitch = lerpf(hpitch, 0.12 if long else 0.09, ak)
	if reload >= 0.0 or use >= 0.0:
		hpitch = 0.34
		hyaw = 0.2
	elif armed and g != null and stance in [READY, AIM] and strike < 0.0:
		hpitch -= aim_pitch * 0.45
	if stance == RELAX:
		hyaw += sin(t * 0.43) * 0.22 * (1.0 - w) + sin(t * 0.91 + 2.0) * 0.1 * (1.0 - w)
		if ride_kind == "bike":
			hyaw = -0.83 * foot_push
		hpitch += sin(t * 2.6) * 0.05 * talk
	var hbs := Basis.from_euler(Vector3(hpitch, hyaw, hroll))
	_bone(P.HEAD, hbs, hp)
	_bone(P.JAW, hbs, hp + hbs * (rest[P.JAW] - rest[P.HEAD]))
	_legs(ga, lb, hb, pp, dt)
	# gun
	var sl := pc + cb * Vector3(d.sh_w, d.sh_h - d.chest, 0)
	var sr := pc + cb * Vector3(-d.sh_w, d.sh_h - d.chest, 0)
	if g != null:
		_gun(dt, pc, lv, w)
	_arms(dt, sl, sr, cb, pc, lb, w, armed)
	head_w = global_transform * (hp + hbs * Vector3(0, 0.12, 0.1))
	chest_w = global_transform * pc


func _legs(ga: Array, lb: Basis, hb: Basis, pp: Vector3, _dt: float) -> void:
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var f: Vector3 = ga[i]
		f = Vector3(f.x * big, 0.08 + (f.y - 0.08) * big, f.z * big)
		var at := lb * f
		var hip := pp + hb * Vector3(d.hip_w * s, d.hip_h - d.pelvis, 0)
		var toe := 0.14 if spd < 2.0 else 0.06
		var fb := lb * Basis(Vector3.UP, toe * s) * Basis(Vector3.RIGHT, ga[2 + i])
		_limb(P.THIGH_L if i == 0 else P.THIGH_R, hip, at, d.th, d.shin, lb * Vector3(0.16 * s, 0.0, 1.0), -1.0, fb)


static func _mix_pose(a: Array, b: Array, k: float) -> Array:
	return [
		(a[0] as Vector3).lerp(b[0] as Vector3, k),
		lerpf(float(a[1]), float(b[1]), k),
		lerpf(float(a[2]), float(b[2]), k),
		lerpf(float(a[3]), float(b[3]), k),
	]


## [position against the chest, yaw, up, roll]
func _gun_pose() -> Array:
	var ak := smoothstep(0.0, 1.0, clampf(aim_k, 0.0, 1.0))
	if g.style == "pistol":
		if reload >= 0.0:
			return [Vector3(-0.06, 0.02, 0.29), 0.35, 0.4, 0.35]
		match stance:
			READY, AIM:
				# Two-handed hip hold raises straight out to a two-handed iron-sight hold.
				return _mix_pose([Vector3(-0.07, 0.0, 0.37), 0.02, -0.06, 0.0],
					[Vector3(-0.01, 0.15, 0.48), 0.0, 0.0, 0.0], ak)
			SPRINT:
				return [Vector3(-0.25, -0.2, 0.2), 0.1, -0.35, 0.0]
		return [Vector3(-0.12, -0.2, 0.24), 0.3, -0.95, 0.0]
	if g.style == "sawn":
		if reload >= 0.0:
			return [Vector3(-0.08, -0.06, 0.28), 0.3, -0.55, 0.1]
		match stance:
			READY, AIM:
				return _mix_pose([Vector3(-0.13, -0.08, 0.27), 0.04, -0.02, 0.0],
					[Vector3(-0.06, 0.12, 0.35), 0.0, 0.0, 0.0], ak)
			SPRINT:
				return [Vector3(-0.16, -0.06, 0.2), 0.7, 0.6, 0.0]
		return [Vector3(-0.12, -0.16, 0.22), 0.6, -0.6, 0.0]
	if reload >= 0.0:
		return [Vector3(-0.13, -0.03, 0.22), 0.3, 0.28, 0.42]
	match stance:
		READY, AIM:
			# Hip hold at waist level -> rifle shoulder/cheek weld with the sights lined up.
			return _mix_pose([Vector3(-0.15, -0.055, 0.2), 0.05, -0.04, 0.0],
				[Vector3(-0.085, 0.135, 0.25 + minf(0.0, g.butt + 0.31)), 0.0, 0.0, 0.0], ak)
		SPRINT:
			return [Vector3(-0.17, -0.12, 0.2), 0.95, 0.52, -0.1]
	return [Vector3(-0.13, -0.12, 0.2), 0.72, -0.5, 0.12]


func _gun(dt: float, pc: Vector3, lv: Vector2, w: float) -> void:
	var q := _gun_pose()
	var pos: Vector3 = q[0]
	var ya: float = q[1]
	var up: float = q[2]
	var ro_: float = q[3]
	if g != null and stance in [READY, AIM] and reload < 0.0 and use < 0.0 and throwing < 0.0 and strike < 0.0:
		# The whole weapon (and both IK arms holding it) pitches to the surface the
		# cursor is on; positive up raises the muzzle, negative drops it toward the feet.
		up += aim_pitch
		pos.y += clampf(aim_pitch, -1.0, 1.0) * 0.045
	if strike >= 0.0 and strike_kind == "butt":
		# Firearm butt strike: wind the weapon back with both hands, swing the
		# stock end forward in a short arc across the body, then recover.
		var s := clampf(strike, 0.0, 1.0)
		var rest_p := pos
		var rest_ya := ya
		var rest_up := up
		var rest_ro := ro_
		var wpos := Vector3(-0.22, 0.16, 0.1)
		var hpos := Vector3(-0.02, 0.03, 0.56)
		var fpos := Vector3(0.04, -0.04, 0.44)
		var wya := -0.55
		var hya := 2.65
		var fya := 2.9
		if s < 0.18:
			var u := smoothstep(0.0, 0.18, s)
			pos = rest_p.lerp(wpos, u)
			ya = lerpf(rest_ya, wya, u)
			up = lerpf(rest_up, -0.35, u)
			ro_ = lerpf(rest_ro, 0.3, u)
		elif s < 0.46:
			var u := smoothstep(0.18, 0.46, s)
			pos = wpos.lerp(hpos, u)
			ya = lerpf(wya, hya, u)
			up = lerpf(-0.35, 0.08, u)
			ro_ = lerpf(0.3, -0.2, u)
		elif s < 0.64:
			var u := smoothstep(0.46, 0.64, s)
			pos = hpos.lerp(fpos, u)
			ya = lerpf(hya, fya, u)
			up = lerpf(0.08, 0.12, u)
			ro_ = lerpf(-0.2, -0.28, u)
		else:
			var u := smoothstep(0.64, 1.0, s)
			pos = fpos.lerp(rest_p, u)
			ya = lerpf(fya, rest_ya, u)
			up = lerpf(0.12, rest_up, u)
			ro_ = lerpf(-0.28, rest_ro, u)
	elif strike >= 0.0 or use >= 0.0 or throwing >= 0.0:
		pos = Vector3(-0.2, -0.16, 0.14)
		ya = 0.25
		up = -0.7 if g.style != "pistol" else -1.0
	if reload >= 0.0 and reload > 0.66 and reload < 0.75:
		pos.y += 0.02
	if pump > 0.0 and g.slide_mesh and g.style == "long":
		up += sin(pump * PI) * 0.12
		ro_ += sin(pump * PI) * 0.12
	var rot := Basis.from_euler(Vector3(-up, ya, ro_)).get_rotation_quaternion()
	var pose_rate := 26.0 if (strike >= 0.0 and strike_kind == "butt") else 15.0
	g_pos = g_pos.lerp(pos, _k(pose_rate, dt))
	g_rot = g_rot.slerp(rot, _k(pose_rate, dt))
	# steps, breath and the sideways pull of a quick start
	var sway := Vector3(sin(ph * TAU) * 0.012, absf(sin(ph * TAU)) * -0.016, 0) * w * lerpf(1.0, 0.4, clampf(aim_k, 0.0, 1.0))
	sway += Vector3(-lv.x * 0.004, sin(t * 1.7 + 0.6) * 0.003 * (1.0 - w), 0)
	var bs := Basis(g_rot) * Basis(Vector3.RIGHT, -kick_up * 0.3 - sway.y * 0.6)
	var at := pc + g_pos + sway - bs.z * kick * 0.012
	gun_root.transform = Transform3D(bs, at)
	muzzle = global_transform * (at + bs * g.muz)


func _arms(dt: float, sl: Vector3, sr: Vector3, cb: Basis, pc: Vector3, lb: Basis, w: float, armed: bool) -> void:
	var ua: float = d.ua
	var fa: float = d.fa
	var free := func(s: float) -> Vector3:
		# Empty hands hang relaxed at the sides, with only a tiny sway following
		# the body. No forward/back reaching arm swing while walking.
		var sway := Vector3(0.012 * sin(t * 1.6 + s * 0.8), 0.004 * sin(t * 1.3 + s), 0.0)
		return (sl if s > 0.0 else sr) + cb * (Vector3(0.06 * s, -0.50, 0.03) + sway)
	var right: Vector3 = free.call(-1.0)
	var left: Vector3 = free.call(1.0)
	var rpole := Vector3(-0.55, -0.8, -0.35)
	var lpole := Vector3(0.5, -0.85, -0.15)
	var item := ""
	var item_xf := Transform3D.IDENTITY
	if not armed:
		rpole = Vector3(-0.3, -0.1, -1.0)
		lpole = Vector3(0.3, -0.1, -1.0)
		if sit > 0.0:          # on the knees, or out to the fire
			for s: float in [1.0, -1.0]:
				var q := Vector3(0.15 * s, SEAT + 0.16, 0.36)
				var f := pc + Vector3(0.13 * s + 0.02 * sin(t * 1.1 + s), -0.2 + 0.02 * sin(t * 0.8 + s * 2.0), 0.44)
				q = q.lerp(f, warm * smoothstep(-0.5, 0.1, sin(t * 0.21 + 1.0)))
				if s > 0.0:
					left = left.lerp(q, sit)
				else:
					right = right.lerp(q, sit)
			rpole = Vector3(-0.7, -0.6, -0.4)
			lpole = Vector3(0.7, -0.6, -0.4)
		if talk > 0.0:         # hands speak along
			left = left.lerp(pc + Vector3(0.2 + 0.05 * sin(t * 2.1), -0.12 + 0.07 * sin(t * 3.3), 0.34), talk * (0.5 + 0.5 * sin(t * 0.7)))
			right = right.lerp(pc + Vector3(-0.2, -0.16 + 0.06 * sin(t * 2.7 + 1.0), 0.32), talk * (0.5 + 0.5 * sin(t * 0.9 + 2.0)))
		if ride_kind != "":
			var grip := Vector3(0.25, 1.13, 0.44)
			if ride_kind == "boat":
				grip = TransportModel.oar_grip(ride_phase)
			elif ride_kind == "cart":
				var lever_angle := 0.45 * sin(ride_phase)
				grip = Vector3(0.26, 1.68 + 0.4 * sin(lever_angle), 0.66 - 0.4 * cos(lever_angle))
			left = grip
			right = Vector3(-grip.x, grip.y, grip.z)
		if strike >= 0.0:
			# Bare-handed straight punch. Right button leads with the right fist;
			# left button mirrors the entire motion for the left fist while the
			# other hand stays up as a guard. A charged release skips the
			# wind-up because the charge pose already holds it.
			var s := clampf(strike, 0.0, 1.0)
			var lp := strike_left
			var side := 1.0 if lp else -1.0
			var lead_rest: Vector3 = left if lp else right
			var guard_rest: Vector3 = right if lp else left
			var lead_sh: Vector3 = sl if lp else sr
			var guard_pos := pc + Vector3(-side * 0.14, 0.06, 0.32)
			var wind := lead_sh + Vector3(side * (0.05 + (0.06 if strike_charged else 0.0)), 0.05 + (0.03 if strike_charged else 0.0), -0.09 - (0.08 if strike_charged else 0.0))
			var hit := pc + Vector3(side * 0.05, 0.05, 0.74)
			var follow := pc + Vector3(-side * 0.04, 0.0, 0.44)
			var lead := lead_rest
			var guard_hand := guard_rest
			if strike_charged:
				if s < 0.20:
					var u := smoothstep(0.0, 0.20, s)
					lead = wind.lerp(hit, u)
					guard_hand = guard_pos
				elif s < 0.38:
					var u := smoothstep(0.20, 0.38, s)
					lead = hit.lerp(follow, u)
					guard_hand = guard_pos
				else:
					var u := smoothstep(0.38, 1.0, s)
					lead = follow.lerp(lead_rest, u)
					guard_hand = guard_pos.lerp(guard_rest, u)
			elif s < 0.20:
				var u := smoothstep(0.0, 0.20, s)
				lead = lead_rest.lerp(wind, u)
				guard_hand = guard_rest.lerp(guard_pos, u)
			elif s < 0.45:
				var u := smoothstep(0.20, 0.45, s)
				lead = wind.lerp(hit, u)
				guard_hand = guard_pos
			elif s < 0.62:
				var u := smoothstep(0.45, 0.62, s)
				lead = hit.lerp(follow, u)
				guard_hand = guard_pos
			else:
				var u := smoothstep(0.62, 1.0, s)
				lead = follow.lerp(lead_rest, u)
				guard_hand = guard_pos.lerp(guard_rest, u)
			if lp:
				left = lead
				right = guard_hand
				lpole = Vector3(side * 0.55, -0.25, -0.65)
				rpole = Vector3(-side * 0.5, -0.7, -0.15)
			else:
				right = lead
				left = guard_hand
				rpole = Vector3(side * 0.55, -0.25, -0.65)
				lpole = Vector3(-side * 0.5, -0.7, -0.15)
		elif charge > 0.0:
			# Mouse held: the elbow draws back first, then the fist lifts in front
			# of the chest and finally arcs back beside the shoulder. A straight
			# hand path back to the shoulder used to line the arm up with the IK
			# pole and flip the elbow around its axis; this waypoint path and the
			# smoothly blended pole keep both elbow and upper-arm roll continuous.
			var raw := clampf(charge, 0.0, 1.0)
			var lp := charge_left
			var side := 1.0 if lp else -1.0
			var lead_rest: Vector3 = left if lp else right
			var guard_rest: Vector3 = right if lp else left
			var lead_sh: Vector3 = sl if lp else sr
			var guard_pos := pc + Vector3(-side * 0.14, 0.06, 0.32)
			var guard_hand := guard_rest.lerp(guard_pos, smoothstep(0.0, 1.0, raw))
			var lead := lead_sh + _charge_hand_offset(side, raw)
			var pole := _charge_pole(side, raw)
			if lp:
				left = lead
				right = guard_hand
				lpole = pole
				rpole = Vector3(-side * 0.5, -0.7, -0.15)
			else:
				right = lead
				left = guard_hand
				rpole = pole
				lpole = Vector3(-side * 0.5, -0.7, -0.15)
		_limb(P.ARM_L, sl, left, ua, fa, lpole, 1.0)
		_limb(P.ARM_R, sr, right, ua, fa, rpole, 1.0)
		hand_l = left
		hold("")
		return
	if react_t > 0.0:
		# Opponents visibly absorb the hit before returning to their normal pose.
		# The incoming vector is the same one used by gameplay knockback.
		var impact := sin(clampf(1.0 - react_t / 0.26, 0.0, 1.0) * PI)
		var impact_basis := Basis(Vector3.UP, atan2(react_dir.x, react_dir.y))
		var recoil := impact_basis * Vector3(0.0, 0.0, 0.24 * impact)
		left = sl + recoil + Vector3(0.12, 0.05, 0.0) * impact
		right = sr + recoil + Vector3(-0.12, 0.05, 0.0) * impact
		match react_style:
			"stab":
				left += impact_basis * Vector3(0.0, -0.08 * impact, -0.08 * impact)
				right += impact_basis * Vector3(0.0, -0.02 * impact, -0.16 * impact)
			"chop":
				right += impact_basis * Vector3(0.0, -0.18 * impact, 0.02 * impact)
				left += impact_basis * Vector3(0.0, 0.1 * impact, 0.0)
			"punch":
				right += impact_basis * Vector3(0.0, 0.06 * impact, 0.02 * impact)
				left += impact_basis * Vector3(0.0, 0.04 * impact, 0.0)
			"elbow":
				left += impact_basis * Vector3(0.0, 0.1 * impact, 0.0)
				right += impact_basis * Vector3(0.0, 0.06 * impact, -0.04 * impact)
			"butt":
				left += impact_basis * Vector3(0.0, 0.06 * impact, -0.06 * impact)
				right += impact_basis * Vector3(0.0, 0.1 * impact, -0.1 * impact)
			"swing":
				left += impact_basis * Vector3(-0.2 * impact, 0.08 * impact, 0.0)
				right += impact_basis * Vector3(0.2 * impact, -0.12 * impact, 0.0)
			_:
				left += impact_basis * Vector3(0.0, 0.08 * impact, 0.0)
				right += impact_basis * Vector3(0.0, -0.12 * impact, 0.0)
		for i in 2:
			var sh := sl if i == 0 else sr
			var h := left if i == 0 else right
			_limb(P.ARM_L if i == 0 else P.ARM_R, sh, h, ua, fa, lpole if i == 0 else rpole, 1.0)
		hand_l = left
		hold("")
		return
	# A melee tool is held in the dominant hand and remains visible between
	# attacks. During strike the hand travels from a clear wind-up position,
	# through the target, and into a follow-through. This is deliberately
	# separate from the firearm pose so the action reads as a close swing.
	if held_melee != "":
		var s := clampf(strike, 0.0, 1.0) if strike >= 0.0 else 0.0
		# Build the action from the actual aim direction and the dominant shoulder.
		# The old version used the chest basis here, so the blade could point away
		# from the target while the hit registered in front of the player.
		# Rig-local forward: the node itself is already turned to the facing angle.
		# Using the world facing angle again here would rotate every swing twice.
		var aim_basis := cb
		var shoulder := sr
		var camera_bias := Vector3(0.04, 0.03, 0.04)
		var idle := shoulder + aim_basis * Vector3(-0.08, -0.2, 0.28) + camera_bias
		var grip := idle
		var idle_basis := aim_basis * Basis.from_euler(Vector3(-0.7, -0.18, -0.35))
		# Item meshes are built along local +Y. Keep each tool's neutral pose
		# readable instead of letting every object inherit the firearm angle.
		match held_melee:
			"knife":
				idle_basis = aim_basis * Basis.from_euler(Vector3(0.95, 0.0, 0.0))
			"hatchet":
				idle_basis = aim_basis * Basis.from_euler(Vector3(0.0, 0.0, -0.12))
			"crowbar":
				idle_basis = aim_basis * Basis.from_euler(Vector3(0.0, 0.0, -PI * 0.5))
			_:
				idle_basis = aim_basis * Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0))
		var tool_basis := idle_basis.scaled(Vector3.ONE * 2.0)
		if strike >= 0.0:
			var wind := shoulder + aim_basis * Vector3(-0.34, 0.18, -0.2) + camera_bias
			var hit := shoulder + aim_basis * Vector3(-0.05, -0.1, 0.5) + camera_bias
			var follow := shoulder + aim_basis * Vector3(0.2, -0.3, 0.38) + camera_bias
			var wind_basis := aim_basis * Basis.from_euler(Vector3(-0.9, -0.75, -1.0))
			var hit_basis := aim_basis * Basis.from_euler(Vector3(0.28, 0.0, 0.08))
			var follow_basis := aim_basis * Basis.from_euler(Vector3(0.88, 0.55, 0.65))
			# Each tool has its own motion language. The knife sweeps in a broad diagonal slash,
	# the hatchet drops from above, the crowbar travels sideways, and the
			# shovel drives forward with a lower push.
			match held_melee:
				"knife":
					wind = shoulder + aim_basis * Vector3(-0.34, 0.24, -0.10) + camera_bias
					hit = shoulder + aim_basis * Vector3(0.02, -0.02, 0.50) + camera_bias
					follow = shoulder + aim_basis * Vector3(0.32, -0.24, 0.24) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-0.55, -0.75, -0.55))
					hit_basis = aim_basis * Basis.from_euler(Vector3(0.28, 0.55, 0.95))
					follow_basis = aim_basis * Basis.from_euler(Vector3(0.65, 1.15, 1.55))
				"hatchet":
					wind = shoulder + aim_basis * Vector3(-0.25, 0.48, -0.18) + camera_bias
					hit = shoulder + aim_basis * Vector3(-0.02, -0.14, 0.44) + camera_bias
					follow = shoulder + aim_basis * Vector3(0.14, -0.32, 0.3) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-1.35, -0.4, -0.55))
					hit_basis = aim_basis * Basis.from_euler(Vector3(0.12, 0.05, 0.05))
					follow_basis = aim_basis * Basis.from_euler(Vector3(0.95, 0.55, 0.7))
				"crowbar":
					wind = shoulder + aim_basis * Vector3(-0.42, 0.04, -0.12) + camera_bias
					hit = shoulder + aim_basis * Vector3(0.14, -0.1, 0.35) + camera_bias
					follow = shoulder + aim_basis * Vector3(0.4, -0.24, 0.2) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-0.15, -1.2, -0.9))
					hit_basis = aim_basis * Basis.from_euler(Vector3(0.12, 0.0, -PI * 0.5))
					follow_basis = aim_basis * Basis.from_euler(Vector3(0.7, 0.0, -PI * 0.5 + 0.35))
				_:
					wind = shoulder + aim_basis * Vector3(-0.18, 0.12, -0.22) + camera_bias
					hit = shoulder + aim_basis * Vector3(-0.03, -0.1, 0.56) + camera_bias
					follow = shoulder + aim_basis * Vector3(0.12, -0.22, 0.42) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-0.55, -0.45, -0.35))
					hit_basis = aim_basis * Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0))
					follow_basis = aim_basis * Basis.from_euler(Vector3(PI * 0.5 + 0.35, 0.35, 0.35))
			if s < 0.26:
				var u := smoothstep(0.0, 0.26, s)
				grip = wind.lerp(hit, u)
				tool_basis = Basis(wind_basis.get_rotation_quaternion().slerp(hit_basis.get_rotation_quaternion(), u)).scaled(Vector3.ONE * 2.0)
			elif s < 0.62:
				var u := smoothstep(0.26, 0.62, s)
				grip = hit.lerp(follow, u)
				tool_basis = Basis(hit_basis.get_rotation_quaternion().slerp(follow_basis.get_rotation_quaternion(), u)).scaled(Vector3.ONE * 2.0)
			else:
				var u := smoothstep(0.62, 1.0, s)
				grip = follow.lerp(idle, u)
				tool_basis = Basis(follow_basis.get_rotation_quaternion().slerp(idle_basis.get_rotation_quaternion(), u)).scaled(Vector3.ONE * 2.0)
		elif charge > 0.0:
			# Right mouse held: draw the tool back into its wind-up and hold it
			# there so the charged swing is clearly telegraphed on the character.
			var u := smoothstep(0.0, 1.0, clampf(charge, 0.0, 1.0))
			var wind := shoulder + aim_basis * Vector3(-0.34, 0.18, -0.2) + camera_bias
			var wind_basis := aim_basis * Basis.from_euler(Vector3(-0.9, -0.75, -1.0))
			match held_melee:
				"knife":
					wind = shoulder + aim_basis * Vector3(-0.34, 0.24, -0.10) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-0.55, -0.75, -0.55))
				"hatchet":
					wind = shoulder + aim_basis * Vector3(-0.25, 0.48, -0.18) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-1.35, -0.4, -0.55))
				"crowbar":
					wind = shoulder + aim_basis * Vector3(-0.42, 0.04, -0.12) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-0.15, -1.2, -0.9))
				_:
					wind = shoulder + aim_basis * Vector3(-0.18, 0.12, -0.22) + camera_bias
					wind_basis = aim_basis * Basis.from_euler(Vector3(-0.55, -0.45, -0.35))
			grip = idle.lerp(wind, u)
			tool_basis = Basis(idle_basis.get_rotation_quaternion().slerp(wind_basis.get_rotation_quaternion(), u)).scaled(Vector3.ONE * 2.0)
		# Long tools use the off hand on the shaft. The knife remains a quick
		# one-handed action, while crowbar, hatchet and shovel have two-hand weight.
		if held_melee == "knife":
			left = free.call(1.0)
		else:
			var support_dist := 0.28 if held_melee == "crowbar" else 0.25
			left = grip + aim_basis * Vector3(0.06, -0.02, support_dist)
		right = grip
		for i in 2:
			var sh := sl if i == 0 else sr
			var h := left if i == 0 else right
			var v := h - sh
			h -= v.normalized() * 0.062
			var over := (h - sh).length() - (ua + fa) * 0.99
			if over > 0.0:
				sh += (h - sh).normalized() * minf(over, 0.07)
			_limb(P.ARM_L if i == 0 else P.ARM_R, sh, h, ua, fa, lpole if i == 0 else rpole, 1.0)
		hand_l = left
		hold(held_melee)
		item_mi.transform = Transform3D(tool_basis, grip + aim_basis * Vector3(0, 0, 0.02))
		return
	var gt := gun_root.transform
	var slide := 0.0
	var pk := sin(pump * PI) if pump > 0.0 else 0.0
	if g.style == "pistol":
		slide = -g.travel * clampf(kick / 3.5, 0.0, 1.0)
	elif g.slide_mesh:
		slide = -g.travel * pk
	gun_mi[2].position = Vector3(0, 0, slide)
	right = gt.origin
	if g.has_meta("bolt") and pk > 0.01:
		right = right.lerp(gt * Vector3(-0.065, 0.035, 0.03 + slide), smoothstep(0.0, 0.5, pk))
	var fore: Vector3 = g.fore
	if g.slide_mesh and not g.has_meta("bolt") and g.style == "long":
		fore.z += slide
	var on_gun := gt * fore
	if g.style == "long" and fore.z > 0.0:          # the hand lies under the wood, a little to its left
		on_gun += gt.basis * Vector3(0.012, -0.018, 0)
	var want := 0.0
	left = on_gun
	var mag_off := Vector3.ZERO
	var mag_on := true
	if reload >= 0.0:
		var pouch := pc + cb * Vector3(0.14, -0.22, 0.17)
		var well := gt * (g.mag_at + Vector3(0.02, -0.04, 0))
		var top := gt * (g.sight + Vector3(0.02, 0.0, 0.06))
		var r := reload
		if reload_kind == 0:
			if r < 0.12:
				left = on_gun.lerp(well, smoothstep(0.0, 0.12, r))
			elif r < 0.3:
				left = well.lerp(pouch, smoothstep(0.12, 0.3, r))
				mag_off = left - well
			elif r < 0.42:
				left = pouch
				mag_on = false
			elif r < 0.66:
				left = pouch.lerp(well, smoothstep(0.42, 0.66, r))
				mag_off = left - well
			elif r < 0.74:
				left = well
			elif r < 0.9:
				left = well.lerp(top, smoothstep(0.74, 0.8, r)) - gt.basis.z * 0.07 * smoothstep(0.8, 0.86, r)
			else:
				left = top.lerp(on_gun, smoothstep(0.9, 1.0, r))
		elif reload_kind == 1:
			var c := fposmod(r * 3.0, 1.0)
			left = pouch.lerp(well, sin(c * PI)) if r < 0.92 else well.lerp(on_gun, smoothstep(0.92, 1.0, r))
		else:
			left = top - gt.basis.z * 0.08 * absf(sin(r * PI * 3.0))
	elif use >= 0.0:
		var a := t * 6.0
		match use_item:
			"":
				left = right + Vector3(0.05, 0.03, 0.05)
			_:
				var ty: String = Items.get_def(use_item).get("type", "med") if use_item != "" else "med"
				if ty in ["food", "drink"]:
					item = ty
					left = pc + Vector3(0.05, 0.28 * smoothstep(0.1, 0.3, use) - 0.02 + 0.015 * sin(a), 0.24)
					item_xf = Transform3D(Basis.from_euler(Vector3(-0.9 * smoothstep(0.2, 0.4, use), 0, 0)), left + Vector3(0, 0.03, 0.02))
				else:
					item = "med"
					left = pc + Vector3(-0.04 + 0.07 * cos(a), -0.2 + 0.05 * sin(a), 0.26)
					item_xf = Transform3D(Basis.from_euler(Vector3(0, a, 0.4)), left + Vector3(-0.02, 0.02, 0.05))
	elif strike >= 0.0 and strike_kind != "butt":
		# Other one-handed actions keep the off hand busy; a butt strike keeps
		# both hands on the weapon so the stock is driven by the whole gun.
		var s := strike
		var base_l := on_gun
		var tuck := pc + Vector3(0.09, 0.05, 0.12)
		var drive := pc + Vector3(-0.16, 0.07, 0.18)
		var after := pc + Vector3(-0.22, 0.0, 0.28)
		if s < 0.20:
			var u := smoothstep(0.0, 0.20, s)
			left = base_l.lerp(tuck, u)
			lpole = Vector3(0.8, 0.1, -0.4)
		elif s < 0.46:
			var u := smoothstep(0.20, 0.46, s)
			left = tuck.lerp(drive, u)
			lpole = Vector3(0.15, -0.05, 1.0)
		elif s < 0.64:
			var u := smoothstep(0.46, 0.64, s)
			left = drive.lerp(after, u)
			lpole = Vector3(0.1, -0.3, 0.9)
		else:
			var u := smoothstep(0.64, 1.0, s)
			left = after.lerp(base_l, u)
			lpole = Vector3(0.3, -0.5, 0.4)
	elif throwing >= 0.0:
		var s := throwing
		var up := smoothstep(0.0, 0.18, s)
		var go := smoothstep(0.2, 0.36, s)
		left = pc + Vector3(0.28, 0.1, 0.1).lerp(Vector3(0.3, 0.42, -0.18), up).lerp(Vector3(0.1, 0.2, 0.52), go)
		left = left.lerp(on_gun, smoothstep(0.55, 0.95, s))
	elif g.style == "pistol" and stance == RELAX:
		want = 1.0
	off_k = lerpf(off_k, want, _k(12.0, dt))
	if off_k > 0.01:
		left = left.lerp(free.call(1.0), off_k)
		lpole = lpole.lerp(Vector3(0.3, -0.1, -1.0), off_k)
	gun_mi[1].visible = mag_on
	gun_mi[1].position = gt.basis.inverse() * mag_off
	# arms longer than they look: the shoulder goes with a far reach
	for i in 2:
		var s := sl if i == 0 else sr
		var h := left if i == 0 else right
		var v := h - s
		h -= v.normalized() * 0.062
		var over := (h - s).length() - (ua + fa) * 0.99
		if over > 0.0:
			s += (h - s).normalized() * minf(over, 0.07)
		_limb(P.ARM_L if i == 0 else P.ARM_R, s, h, ua, fa, lpole if i == 0 else rpole, 1.0)
	hand_l = left
	hold(item)
	if item != "":
		item_mi.transform = item_xf


# ------------------------------------------------------------------ mutants
func _beast(dt: float) -> void:
	_turn_legs(dt, 0.0)
	var ly := wrapf(leg_yaw - yaw, -PI, PI)
	var lb := Basis(Vector3.UP, ly)
	var brute := kind == "brute"
	var tall := kind == "screamer"
	var ga := _gait(dt, 0.11 if not brute else 0.2, Vector3(0.13 if not brute else 0.24, 0.08, 0.07), Vector3(-0.13 if not brute else -0.24, 0.08, -0.07))
	var w: float = ga[5]
	var lv := _rot2(vel, yaw)
	lean = lean.lerp(lv * 0.03, _k(6.0, dt))
	var swing := sin(ph * TAU) * w
	var hunch := 0.42 if not tall else 0.2        # how far it stoops
	var drop := 0.07
	var head_up := -0.35
	var jaw := 0.06 + 0.04 * sin(t * 1.9)
	var roll := sin(ph * TAU) * 0.1 * w + sin(t * 0.8) * 0.03
	var cyaw := swing * 0.25
	var hl := Vector3(0.02, 0, 0)
	if brute:
		hunch = 0.3
		drop = 0.06
		head_up = -0.2
	var reach := 0.0         # arms toward the prey
	var raise := 0.0
	var slam := 0.0
	match act:
		"chase":
			hunch += 0.14
			reach = 0.75 if not brute else 0.15
			jaw = 0.3 + 0.12 * sin(t * 9.0)
			head_up -= 0.15
		"listen":
			hl.x = sin(t * 0.9) * 0.35
		"windup":
			var k := smoothstep(0.0, 0.3, act_t)
			raise = k
			hunch -= 0.35 * k
			jaw = 0.5 * k
			cyaw += 0.45 * k if not brute else 0.0
		"lunge":
			slam = smoothstep(0.0, 0.1, act_t)
			raise = 1.0 - slam
			hunch += 0.45 * slam if not brute else 0.75 * slam
			drop += 0.16 * slam if brute else 0.1 * slam
			jaw = 0.55
			cyaw += lerpf(0.45, -0.5, slam) if not brute else 0.0
		"recover":
			var k := 1.0 - smoothstep(0.15, 0.6, act_t)
			slam = k
			hunch += (0.6 if brute else 0.3) * k
			drop += 0.12 * k if brute else 0.0
			cyaw += -0.4 * k if not brute else 0.0
		"roar":
			var k := smoothstep(0.55, 0.7, act_t)
			var pre := smoothstep(0.0, 0.5, act_t) * (1.0 - k)
			hunch += -0.55 * pre + (0.3 if tall else 0.15) * k
			head_up = lerpf(-0.75, -0.1, k) if tall else -0.7
			jaw = 0.1 + 0.85 * k
			raise = -0.6 * maxf(k, pre)
			roll += sin(t * 38.0) * 0.02 * k
		"charge":
			hunch = 0.95
			head_up = -0.55
			jaw = 0.4
			reach = -0.35
			drop = 0.12
		"dazed":
			hunch += 0.2
			roll += sin(t * 5.0) * 0.16
			hl.x = sin(t * 4.0) * 0.4
			drop += 0.06
	var hb := lb * Basis.from_euler(Vector3(hunch * 0.25 + lean.y * 0.4, -swing * 0.15, roll * 0.5))
	var cb := _lean_basis(lean) * Basis.from_euler(Vector3(hunch, cyaw, roll))
	var sb := Basis(hb.get_rotation_quaternion().slerp(cb.get_rotation_quaternion(), 0.5))
	var pp := Vector3(0, d.pelvis - drop * big + ga[4] * big + sin(t * 1.5) * 0.006, -hunch * 0.16 * big)
	var ps := pp + hb * Vector3(0, d.spine - d.pelvis, 0)
	var pc := ps + sb * Vector3(0, d.chest - d.spine, 0)
	_bone(P.HIPS, hb, pp)
	_bone(P.SPINE, sb, ps)
	_bone(P.CHEST, cb, pc)
	var hp := pc + cb * Vector3(0, d.head - d.chest, 0.02)
	var hbs := cb * Basis.from_euler(Vector3(head_up, hl.x + sin(t * 1.1) * 0.12 * (1.0 - w), sin(t * 0.7) * 0.1))
	_bone(P.HEAD, hbs, hp)
	_bone(P.JAW, hbs * Basis(Vector3.RIGHT, jaw), hp + hbs * (rest[P.JAW] - rest[P.HEAD]))
	_legs(ga, lb, hb, pp, dt)
	var ln: float = d.ua + d.fa
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var sh := pc + cb * Vector3(d.sh_w * s, d.sh_h - d.chest, 0)
		var hang := Vector3(0.07 * s * big, -ln * 0.93, 0.1 + 0.22 * -s * swing * ln) + Vector3(0.02 * sin(t * 1.2 + s), 0, 0.03 * sin(t * 0.9 + s * 2.0))
		var to := hang
		if reach > 0.0:
			to = to.lerp(Vector3(-0.04 * s, -ln * 0.28 + 0.06 * sin(t * 7.0 + s), ln * 0.82), reach)
		elif reach < 0.0:
			to = to.lerp(Vector3(0.12 * s, -ln * 0.7, -ln * 0.45), -reach * 2.0)
		if raise > 0.0:
			to = to.lerp(Vector3(0.1 * s, ln * 0.72, -ln * 0.1) if brute else Vector3(0.28 * s, ln * (0.55 if s > 0.0 else 0.1), ln * 0.15), raise)
		elif raise < 0.0:
			to = to.lerp(Vector3(0.45 * s, -ln * 0.55, -ln * 0.4), -raise)
		if slam > 0.0:
			to = to.lerp(Vector3(-0.12 * s, -ln * 0.72, ln * 0.62) if brute else Vector3(-0.3 * s, -ln * 0.35, ln * 0.75), slam)
		_limb(P.ARM_L if i == 0 else P.ARM_R, sh, sh + to, d.ua, d.fa, Vector3(0.55 * s, -0.1 if raise <= 0.0 else 0.4, -0.8), 1.0)
	head_w = global_transform * (hp + hbs * Vector3(0, 0.12, 0.1))
	chest_w = global_transform * pc


# ------------------------------------------------------------------ death
## push: m/s it is knocked over with.
func die(push: Vector2, quick := false) -> void:
	if dead:
		return
	dead = true
	still = false
	fall_t = 0.0
	if _pose[P.HIPS] == null:
		update_rest()
	var tr := global_transform
	var q := [_pose[P.HIPS], _pose[P.CHEST], _pose[P.HEAD] + (Basis(sk.get_bone_pose_rotation(P.HEAD)) * Vector3(0, 0.13 * big, 0)), _pose[P.ARM_L], _pose[P.FORE_L], _pose[P.HAND_L],
		_pose[P.ARM_R], _pose[P.FORE_R], _pose[P.HAND_R], _pose[P.THIGH_L], _pose[P.SHIN_L], _pose[P.FOOT_L], _pose[P.THIGH_R], _pose[P.SHIN_R], _pose[P.FOOT_R]]
	rp.resize(15)
	ro.resize(15)
	var r := rest
	var rq := [r[P.HIPS], r[P.CHEST], r[P.HEAD] + Vector3(0, 0.13 * big, 0), r[P.ARM_L], r[P.FORE_L], r[P.HAND_L], r[P.ARM_R], r[P.FORE_R], r[P.HAND_R],
		r[P.THIGH_L], r[P.SHIN_L], r[P.FOOT_L], r[P.THIGH_R], r[P.SHIN_R], r[P.FOOT_R]]
	links = []
	for l in [[0, 1], [0, 3], [0, 6], [1, 3], [1, 6], [3, 6], [9, 12], [0, 9], [0, 12], [1, 9], [1, 12], [3, 9], [6, 12], [3, 12], [6, 9], [1, 2], [2, 3], [2, 6],
			[3, 4], [4, 5], [6, 7], [7, 8], [9, 10], [10, 11], [12, 13], [13, 14]]:
		links.append([l[0], l[1], (rq[l[0]] as Vector3).distance_to(rq[l[1]])])
	var p3 := Vector3(push.x, 0, push.y)
	var v3 := Vector3(vel.x, 0, vel.y)
	var side := Vector3(-push.y, 0, push.x).normalized() * randf_range(-0.8, 0.8)
	var k := [0.5, 1.0, 1.15, 1.0, 0.8, 0.5, 1.0, 0.8, 0.5, 0.45, 0.2, 0.0, 0.45, 0.2, 0.0]
	for i in 15:
		rp[i] = tr * (q[i] as Vector3)
		var v: Vector3 = v3 * (0.85 if i < 9 else 0.5) + p3 * float(k[i]) + side * float(k[i]) + Vector3(0, randf_range(0.0, 0.5) * float(k[i]), 0)
		ro[i] = rp[i] - v / 60.0
	gun_root.visible = false
	hold("")
	if quick:            # already lying when it comes into view
		hurry = 90


func update_rest() -> void:
	for i in P.BONES:
		_pose[i] = rest[i]


func _fall(dt: float) -> void:
	if hurry > 0:         # nobody sees it: worked out a few steps a frame, all at once when he comes into view
		var m := hurry if visible else mini(hurry, 8)
		for i in m:
			_sim()
		hurry -= m
		if hurry <= 0:
			_lay()
			still = true
		return
	fall_t += dt
	var n := clampi(int(round(dt * 60.0)), 1, 4)
	for i in n:
		_sim()
	_lay()
	if fall_t > 3.2:
		still = true


func _sim() -> void:
	var rad := 0.07 * big
	for i in 15:
		var v := (rp[i] - ro[i]) * 0.985
		ro[i] = rp[i]
		var q := rp[i] + v + Vector3(0, -9.8 / 3600.0, 0)
		var low: float = rad * (1.5 if i < 3 or i == 9 or i == 12 else (1.2 if i in [3, 6] else 0.75))
		if q.y < low:
			q.y = low
			ro[i] = Vector3(lerpf(ro[i].x, q.x, 0.32), q.y, lerpf(ro[i].z, q.z, 0.32))
		if solid.is_valid() and i in [0, 1, 2, 11, 14] and solid.call(Vector2(q.x, q.z)):
			q.x = rp[i].x
			q.z = rp[i].z
			ro[i] = Vector3(q.x, ro[i].y, q.z)
		rp[i] = q
	for it in 5:
		for l in links:
			var a: Vector3 = rp[l[0]]
			var b: Vector3 = rp[l[1]]
			var v := b - a
			var ln := v.length()
			if ln > 0.0001:
				var c: Vector3 = v * (0.5 * (ln - float(l[2])) / ln)
				rp[l[0]] = a + c
				rp[l[1]] = b - c
		# knees and elbows do not fold flat, knees stay apart
		for l in [[9, 11, 0.42], [12, 14, 0.42], [3, 5, 0.28], [6, 8, 0.28], [10, 13, 0.16], [2, 0, 0.5], [5, 0, 0.2], [8, 0, 0.2]]:
			var a: Vector3 = rp[l[0]]
			var b: Vector3 = rp[l[1]]
			var v := b - a
			var ln := v.length()
			var m: float = l[2] * big
			if ln < m and ln > 0.0001:
				var c := v * (0.5 * (ln - m) / ln)
				rp[l[0]] = a + c
				rp[l[1]] = b - c


static func _frame(y: Vector3, x: Vector3) -> Basis:
	var yy := y.normalized()
	var xx := (x - yy * x.dot(yy)).normalized()
	return Basis(xx, yy, xx.cross(yy))


func _lay() -> void:
	var inv := global_transform.affine_inverse()
	var q: Array = []
	for i in 15:
		q.append(inv * rp[i])
	var mid: Vector3 = (q[3] + q[6]) * 0.5
	var xs: Vector3 = (q[3] - q[6]).normalized()
	var xh: Vector3 = (q[9] - q[12]).normalized()
	var up: Vector3 = mid - q[0]
	var hb := _frame(q[1] - q[0], xh)
	var cb := _frame(up, xs)
	_bone(P.HIPS, hb, q[0])
	_bone(P.SPINE, Basis(hb.get_rotation_quaternion().slerp(cb.get_rotation_quaternion(), 0.5)), (q[0] as Vector3).lerp(q[1], (d.spine - d.pelvis) / (d.chest - d.pelvis)))
	_bone(P.CHEST, cb, q[1])
	var hp: Vector3 = q[1] + cb * Vector3(0, d.head - d.chest, 0)
	var hb2 := _frame((q[2] as Vector3) - hp, xs)
	_bone(P.HEAD, hb2, hp)
	_bone(P.JAW, hb2, hp + hb2 * (rest[P.JAW] - rest[P.HEAD]))
	for l in [[P.ARM_L, 3, 1.0], [P.ARM_R, 6, 1.0], [P.THIGH_L, 9, -1.0], [P.THIGH_R, 12, -1.0]]:
		var a: Vector3 = q[l[1]]
		var b: Vector3 = q[l[1] + 1]
		var c: Vector3 = q[l[1] + 2]
		var x := cb.x if l[0] in [P.ARM_L, P.ARM_R] else hb.x
		var b1 := _frame(a - b, x)
		var b2 := _frame(b - c, x)
		_bone(l[0], b1, a)
		_bone(l[0] + 1, b2, b)
		_bone(l[0] + 2, b2 if l[2] > 0.0 else _frame(b - c, x) * Basis(Vector3.RIGHT, 0.5), c)
	chest_w = rp[1]
	head_w = rp[2]


## How it is drawn: fog of war, white flash when hit, death, blood.
func paint(flash: float, gone := 0.0, blood := 0.0) -> void:
	var v := Vector4(seen, flash, gone, blood)
	for m: MeshInstance3D in [mi, gun_mi[0], gun_mi[1], gun_mi[2], item_mi]:
		m.set_instance_shader_parameter("body", v)
