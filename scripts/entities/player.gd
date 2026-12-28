class_name Player
extends Actor
## Player controller: input, stamina, camera, interaction.

var stamina := 100.0
var max_stamina := 100.0
var sprinting := false
var stamina_lock := 0.0
var trauma := 0.0
var cam_look := Vector2.ZERO
var _step_from := Vector2.ZERO
var _step_to := Vector2.INF
var test_aim := Vector2.INF   # autotest override (world pos)
var test_surface := {}        # autotest override (View3D.cursor_surface result)
var aim_surface := {}         # what the real pointer is on (View3D.cursor_surface)
var aim_pitch := 0.0          # radians: + muzzle up to a high surface, - muzzle down at the feet
var aim_visual_dir := Vector2.DOWN  # x/z toward the picked surface (keeps the 3D rig facing the impact point)
var test_move := Vector2.INF
var test_fire := false
var torch := true          # F: flashlight on / off (matters after dark)
var hitmark_ms := -100000   # last time one of our hits landed
var hitmark_kill := false
var hitmark_armor := false
var hit_fx: Array = []          # per-hit-point marks {p3, ms, kill, dmg, label}
var _hit_sfx_ms := -100000
var reticle_kick_ms := -100000   # last shot time; HUD expands the reticle briefly
var test_aim_hold := false
const ENEMY_DMG_MUL := 0.75
var enemy_dmg := ENEMY_DMG_MUL     # (the video scenario story_demo lowers it)
var input_enabled := true
var slots := ["kr7", "pm9"]   # weapon ids per slot
var slot_ammo := [30, 8]
var slot_i := 0
var slot_mods := [{}, {}]
var use_timer := 0.0
var use_item := ""
var use_total := 1.0
var use_cb: Callable
var carry_weight := 0.0
var fracture := false
var noise_t := 0.0
var stone_aiming := false
var stones := 0
var stone_cd := 0.0
var stone_time := -1.0
var stone_origin := Vector2.ZERO
var stone_goal := Vector2.ZERO
const STONE_FLIGHT := 0.55
const STONE_RANGE := 240.0
const ADS_SPEED_MUL := 0.35
const ADS_BLEND_SPEED := 7.0
var aim_k := 0.0


func _ready() -> void:
	super._ready()
	coat_col = Color8(84, 98, 64)
	move_speed = 74.0


func riding() -> bool:
	return raid != null and raid.transport != null and not raid.transport.active.is_empty()


func _on_step() -> void:
	if not riding():
		super._on_step()


func current_speed() -> float:
	var s := move_speed
	if sprinting:
		s *= 1.55
	if aim_k > 0.0:
		s *= lerpf(1.0, ADS_SPEED_MUL, clampf(aim_k, 0.0, 1.0))
	if Input.is_action_pressed("walk"):
		s *= 0.5
	if use_timer > 0.0:
		s *= 0.45
	if fracture:
		s *= 0.7
	var over: float = max(0.0, carry_weight - Skills.carry_limit())
	s *= clamp(1.0 - over * 0.025, 0.45, 1.0)
	return s


func _physics_process(delta: float) -> void:
	if dead:
		return
	if raid and raid.state == "play" and not raid.is_hub():
		_tick_stone(delta)
		if stone_aiming and (not input_enabled or riding() or raid.ui_open or use_timer > 0 or not Input.is_action_pressed("distract")):
			stone_aiming = false
	var mv := Vector2.ZERO
	if input_enabled:
		mv = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if raid and raid.view3d:
			mv = mv.rotated(-raid.view3d.camera_yaw())      # W is up the picture: follow the rotated camera
	if test_move != Vector2.INF:
		mv = test_move
	desired_move = mv.limit_length(1.0)
	if riding():
		var t = raid.transport
		var steering := desired_move
		var reverse := false
		if test_move == Vector2.INF:
			if t.active.kind == "bike":
				# The handlebar only follows the pointer while moving forward.
				# Backing up locks the wheel, even with a steering key held.
				var turn := Input.get_axis("move_left", "move_right")
				reverse = Input.is_action_pressed("move_down")
				var forward := Input.is_action_pressed("move_up")
				var heading: Vector2 = t.active.dir
				steering = Vector2.ZERO
				if reverse:
					steering = -heading
				elif absf(turn) > 0.1:
					steering = heading.rotated(turn * 0.7) * (1.0 if forward else 0.55)
				elif forward:
					var to_pointer := aim_point - global_position
					steering = to_pointer.normalized() if to_pointer.length() > 10.0 else heading
			elif t.active.kind == "cart":
				steering = Vector2(Input.get_axis("move_left", "move_right"), 0)
		_step_from = global_position
		t.drive(steering if input_enabled and raid.state == "play" else Vector2.ZERO, delta, reverse)
		_step_to = global_position
		return
	var want_sprint := input_enabled and Input.is_action_pressed("sprint") and mv.length() > 0.1 and not aiming
	if stamina_lock > 0.0:
		stamina_lock -= delta
		want_sprint = false
	sprinting = want_sprint and stamina > 0.0 and not fracture
	if sprinting:
		stamina -= 18.0 * delta
		if stamina <= 0.0:
			stamina = 0.0
			stamina_lock = 1.2
			Sfx.play("breath", global_position, -6.0)
	else:
		stamina = min(max_stamina, stamina + (14.0 if mv.length() < 0.1 else 8.0) * delta * Skills.stamina_regen_mul() * (1.15 if raid and raid.fieldwork.active("scout") else 1.0))
	_step_from = global_position
	super._physics_process(delta)
	_step_to = global_position
	if sprinting:
		noise_t -= delta
		if noise_t <= 0.0:
			noise_t = 0.4
			raid.make_noise(global_position, 140.0 * Skills.noise_mul(), self)


## Visual offset only. The camera and rig draw the same instant between
## two completed steps. Respawns, teleports and mounting must snap immediately.
func walk_render_offset() -> Vector2:
	if dead or _step_to != global_position or _step_from == _step_to:
		return Vector2.ZERO
	return (_step_from - _step_to) * (1.0 - clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))


func _process(delta: float) -> void:
	if dead:
		super._process(delta)
		_update_camera(delta)
		return
	if melee_face_lock > 0.0:
		melee_face_lock = maxf(0.0, melee_face_lock - delta)
	var mouse: Vector2 = raid.view3d.mouse_world() if raid.view3d else get_global_mouse_position()
	if test_aim != Vector2.INF:
		mouse = test_aim
		aim_surface = {}
	elif raid.view3d:
		aim_surface = raid.view3d.mouse_surface()
	else:
		aim_surface = {}
	aim_point = mouse
	var pivot := global_position + gun_pivot_local()
	var to := mouse - pivot
	if riding():
		# The HUD compass, minimap and lamps follow the frame, not the
		# next steering target. Mouse movement alone cannot turn a vehicle.
		aim_dir = raid.transport.active.dir
	elif melee_face_lock > 0.0:
		# A swing that found something to hit turns the body that way for the
		# duration of the animation, even if the pointer is still pointing off.
		aim_dir = melee_face_dir
	elif to.length() > 4.0:
		aim_dir = to.normalized()
	# Vertical aim: the gun and arms follow the picked surface height (roof eave -> up,
	# ground by the feet -> down), using the same surface point the bullets fly to.
	var s := shot_surface()
	var raw := aim_point + Vector2(0, View3D.GUN_H)
	var aim_h := 0.0
	var has_vis := false
	if not s.is_empty() and s.get("raw", Vector2.INF) != Vector2.INF:
		raw = s.raw
		aim_h = float(s.get("h", 0.0))
		has_vis = true
	var adx := raw.x - global_position.x
	var adz := raw.y - global_position.y
	var ahd := sqrt(adx * adx + adz * adz)
	if has_vis and ahd > 0.5:
		aim_visual_dir = Vector2(adx, adz) / ahd
	else:
		aim_visual_dir = aim_dir
	var want_pitch := clampf(atan2(aim_h - View3D.GUN_Y, maxf(ahd / View3D.PXM, 0.18)), -1.2, 1.2) if not riding() else 0.0
	aim_pitch = lerpf(aim_pitch, want_pitch, 1.0 - exp(-16.0 * delta))
	# Right mouse button is precision aim only while a firearm is held. With
	# empty hands or a melee tool it winds up a charged melee strike instead.
	aiming = (input_enabled and Input.is_action_pressed("aim") and not melee_capable()) or test_aim_hold
	if gun_butt_active():
		aiming = false
	aim_k = move_toward(aim_k, 1.0 if aiming else 0.0, delta * ADS_BLEND_SPEED)
	_melee_charge_tick(delta)
	super._process(delta)
	if not riding():
		_weapon_input()
	else:
		aiming = false
		cancel_melee_charge()
	_use_tick(delta)
	_update_camera(delta)


## The surface the real pointer is on, in the form Bullets.spawn expects. Autotests that drive
## test_aim keep aiming at that exact point; the 2D fallback uses the raw cursor position.
func shot_surface() -> Dictionary:
	if not test_surface.is_empty():
		return test_surface
	if test_aim != Vector2.INF:
		return {}
	if raid == null or raid.view3d == null:
		return {"raw": aim_point + Vector2(0, View3D.GUN_H), "h": 0.0, "p3": Vector3.ZERO,
			"normal": Vector2.UP, "kind": "ground"}
	# Use the surface sampled from the pointer this frame (test_aim clears it above).
	return aim_surface


func _weapon_input() -> void:
	var trig := (input_enabled and Input.is_action_pressed("fire")) or test_fire
	# Attacking is allowed in camp too (melee and shooting work there).
	if use_timer > 0.0 or sprinting:
		trig = false
	if weapon == null:
		# Empty hands: real mouse keys are routed through _unhandled_input so left
		# and right both support click / hold-charge punches. test_fire remains a
		# simple autotest trigger for the left fist.
		if test_fire and not melee_charging:
			melee(1.0, false, true)
		return
	# Tools occupy the same slots as firearms, but left click swings them instead of
	# trying to fire a zero-round magazine.  V/melee remains available as the quick
	# attack key, so a player can keep fighting while the firearm is empty.
	if weapon.def.get("melee", false):
		if trig and not melee_charging:
			melee()
		return
	var first_trigger := trig and not weapon.trigger_was_down
	var fired: bool = try_fire(trig)
	# Auto reload: when a shot empties the magazine, start reloading at once if
	# there is reserve ammunition. An already-empty weapon picked from a slot
	# waits for the next trigger press instead of reloading by itself.
	if weapon.ammo <= 0 and not weapon.is_reloading() and (fired or first_trigger):
		request_reload()
	if weapon.ammo <= 0 and first_trigger and not weapon.is_reloading():
		var other := 1 - slot_i
		if other >= 0 and other < slots.size() and not slots[other].is_empty() and Items.get_def(slots[other]).get("melee", false):
			raid.hud.toast("弹药耗尽，按 %d 切换近战" % (other + 1), 1.5)
	# reload progress
	if weapon.is_reloading():
		weapon.reloading -= get_process_delta_time()
		if weapon.reloading <= 0.0:
			_finish_reload()


func _unhandled_input(event: InputEvent) -> void:
	if dead or not input_enabled:
		return
	if raid.state != "play":
		return
	if event.is_action_pressed("ride") and raid.transport:
		raid.transport.toggle()
		return
	if event is InputEventMouseButton and event.pressed and not raid.ui_open and not (raid.hud and raid.hud.big_map):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if raid.view3d:
				raid.view3d.zoom_by(maxf(1.0, event.factor))
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if raid.view3d:
				raid.view3d.zoom_by(-maxf(1.0, event.factor))
			return
	if riding():
		if event.is_action_pressed("reload"):
			raid.transport.repair()
		return
	# Empty hands: left mouse = left fist, right mouse = right fist. Both are
	# quick on click and wind up while held. A melee tool keeps right click for
	# its charged swing; a firearm keeps right click for precision aim.
	if melee_capable():
		if weapon == null:
			if event.is_action_pressed("fire"):
				if not raid.ui_open and not (raid.hud and raid.hud.big_map):
					start_melee_charge(true)
				return
			if event.is_action_released("fire"):
				if melee_charging and melee_charge_left:
					release_melee_charge()
				return
		if event.is_action_pressed("aim"):
			if not raid.ui_open and not (raid.hud and raid.hud.big_map):
				start_melee_charge(false)
			return
		if event.is_action_released("aim"):
			if melee_charging and not melee_charge_left:
				release_melee_charge()
			return
	if event.is_action_pressed("reload"):
		request_reload()
	elif event.is_action_pressed("distract"):
		if stones == 0:
			throw_stone()
		else:
			stone_aiming = stone_cd <= 0 and use_timer <= 0
	elif event.is_action_released("distract") and stone_aiming:
		stone_aiming = false
		throw_stone()
	elif event.is_action_pressed("throw"):
		throw_grenade()
	elif event.is_action_pressed("melee"):
		# If the firearm just ran dry, V should use the equipped tool in the
		# other slot instead of silently falling back to a punch.  Manual 1/2
		# switching remains available and the fallback still works when no tool
		# is carried.
		switch_to_empty_melee()
		melee()
	elif event.is_action_pressed("torch") and raid.night_level() >= 0.3:
		toggle_torch()
	elif event.is_action_pressed("fire_mode") and weapon:
		weapon.cycle_mode()
		Sfx.ui("click")
	elif event.is_action_pressed("weapon_1"):
		switch_slot(0)
	elif event.is_action_pressed("weapon_2"):
		switch_slot(1)
	elif event.is_action_pressed("interact"):
		raid.try_interact()
	else:
		for q in ["quick_1", "quick_2", "quick_3", "quick_4"]:
			if event.is_action_pressed(q):
				raid.quick_use(q)


var throw_cd := 0.0
var hit_marks: Array = []      # [{src: Vector2, t: s left, k: 0..1 strength}] drawn by the HUD
var melee_cd := 0.0
const MELEE_CHARGE_TIME := 0.9
const MELEE_CHARGE_MIN := 0.1
const MELEE_CHARGE_MAX_BONUS := 0.9
const MELEE_FACE_LOCK := 0.30       # keep facing the auto-picked target while the swing shows
var melee_face_lock := 0.0
var melee_face_dir := Vector2.RIGHT
var melee_charging := false
var melee_charge_t := 0.0
var melee_charge_k := 0.0
var melee_swing_charged := false   # current swing came from a held charge (skip re-winding up)
var melee_swing_left := false      # current bare-hand swing uses the left fist
var melee_charge_left := false     # held bare-hand charge is winding up the left fist
var test_melee_hold := false   # autotest override for keeping the charge held


## Empty hands or a melee tool use mouse buttons for melee attacks (bare hands:
## left = left fist, right = right fist; tool: right = charged swing).
## A firearm keeps right click for precision aim.
func melee_capable() -> bool:
	return weapon == null or bool(weapon.def.get("melee", false))


func is_firearm_held() -> bool:
	return weapon != null and not bool(weapon.def.get("melee", false))


## True while a firearm butt strike is playing; the gun is busy swinging, so
## right-click aim pauses and resumes after the animation.
func gun_butt_active() -> bool:
	return is_firearm_held() and Game.ms() / 1000.0 < melee_cd


## Current reticle half-angle in degrees: hip fire uses the weapon's full
## spread, ADS tightens it by the weapon's ads factor, and aim_k blends both.
func aim_spread_deg(ads_override := -1.0) -> float:
	if not is_firearm_held():
		return 0.0
	var moving := clampf(velocity.length() / 80.0, 0.0, 1.0)
	var hip := weapon.spread_deg(moving, false)
	var ads := weapon.spread_deg(moving, true)
	var k := clampf(aim_k if ads_override < 0.0 else ads_override, 0.0, 1.0)
	return lerpf(hip, ads, k)


## Screen-space half-gap of the gun crosshair: hip fire is a wide four-tick
## cross sized by the weapon's full spread, iron sights bring the ticks inward
## around a small centre dot. aim_k blends the two without moving the centre.
func reticle_radius() -> float:
	if not is_firearm_held():
		return 2.5
	# Compact BF1-style gap: hip fire opens with real spread, ADS closes right
	# around the centre dot. Still in logical 640x360 UI units.
	var hip := clampf(2.6 + aim_spread_deg(0.0) * 0.55, 3.0, 8.0)
	var ads := clampf(1.2 + aim_spread_deg(1.0) * 0.30, 1.6, 3.2)
	return lerpf(hip, ads, clampf(aim_k, 0.0, 1.0))


func start_melee_charge(use_left := false) -> void:
	if dead or not input_enabled or raid == null or raid.state != "play" or raid.ui_open or riding() or not melee_capable():
		return
	if use_timer > 0.0 or (raid.hud and raid.hud.big_map):
		return
	if melee_charging:
		return
	melee_charging = true
	melee_charge_left = use_left and weapon == null
	melee_charge_t = 0.0
	melee_charge_k = 0.0
	aiming = false


func cancel_melee_charge() -> void:
	melee_charging = false
	melee_charge_left = false
	melee_charge_t = 0.0
	melee_charge_k = 0.0


func _melee_charge_tick(delta: float) -> void:
	if not melee_charging:
		return
	if dead or not input_enabled or raid == null or raid.state != "play" or raid.ui_open or riding() or not melee_capable() or use_timer > 0.0:
		cancel_melee_charge()
		return
	var charge_action := "fire" if melee_charge_left else "aim"
	if not Input.is_action_pressed(charge_action) and not test_melee_hold:
		cancel_melee_charge()
		return
	melee_charge_t = minf(MELEE_CHARGE_TIME, melee_charge_t + delta)
	# A short tap is a plain strike with no charge bonus; only holding past
	# the minimum starts building the heavier release.
	melee_charge_k = clampf((melee_charge_t - MELEE_CHARGE_MIN) / maxf(0.01, MELEE_CHARGE_TIME - MELEE_CHARGE_MIN), 0.0, 1.0)


func release_melee_charge() -> void:
	if not melee_charging:
		return
	var k := melee_charge_k
	var use_left := melee_charge_left
	cancel_melee_charge()
	melee(1.0 + MELEE_CHARGE_MAX_BONUS * k, k > 0.001, use_left)


## Closest attackable actor within melee reach in the 180° half-circle ahead,
## or null. Not only enemies: camp straw dummies (any actor that can be hit and
## is not on our team) also count, so a swing automatically goes their way.
func melee_target() -> Actor:
	var md := _active_melee_stats()
	var reach_len: float = float(md.get("melee_reach", 34.0))
	var best: Actor = null
	var bd := reach_len + 1.0
	var cand: Array = raid.around(global_position)
	if not raid.training_targets.is_empty():
		cand = cand.duplicate()
		cand.append_array(raid.training_targets)
	for e in cand:
		if not is_instance_valid(e) or e.dead or e.team == team:      # never the wardens
			continue
		var to: Vector2 = e.global_position - global_position
		var dist := to.length()
		if dist > bd:
			continue
		if dist > 0.01 and absf(aim_dir.angle_to(to)) > PI * 0.5 + 0.001:
			continue
		bd = dist
		best = e
	return best


## After dark a lit flashlight shows more of the forest - and gives you away from further off.
func torch_lit() -> bool:
	return torch and not dead and raid != null and raid.night_level() >= 0.3


func toggle_torch() -> void:
	torch = not torch
	Sfx.play("torch_click", global_position, -4.0, 0.05)
	if raid.hud:
		raid.hud.toast("手电：%s" % ("开" if torch else "关"), 1.2)


## A hound winding up or leaping at us: V meets it with the knife.
func can_counter(e: Actor) -> bool:
	return e is Hound and not e.dead and e.can_be_countered() and (e as Hound).state in [Hound.S.WINDUP, Hound.S.LUNGE]


## A raider that hasn't noticed the player and has his back turned: the knife kills silently.
func can_takedown(e: Actor) -> bool:
	if e == null or e.dead:
		return false
	var dir := (e.global_position - global_position).normalized()
	if e is Mutant:
		return e.unaware() and e.aim_dir.dot(-dir) < 0.35
	if not (e is Raider) or e.title != "":     # not the captains
		return false
	var r: Raider = e
	return r.target != self and r.state in [Raider.S.IDLE, Raider.S.PATROL, Raider.S.INVESTIGATE] and r.aim_dir.dot(-dir) < 0.35


## Hand-to-hand fallback: quick low-damage jab when both hands are empty or the
## equipped tool is broken.
func _fist_stats() -> Dictionary:
	return {"melee_damage": 14.0, "melee_reach": 24.0, "melee_cd": 0.70,
		"melee_stamina": 7.0, "melee_noise": 45.0, "melee_pen": 0, "melee_knock": 80.0,
		"melee_arc": 0.9, "melee_takedown": true}


## While a firearm is held, V is a butt strike: the stock is driven forward /
## swung down with both hands, harder than a fist and a little longer, but still
## far weaker than a dedicated blade.
func _butt_stats() -> Dictionary:
	return {"melee_damage": 26.0, "melee_reach": 30.0, "melee_cd": 0.66,
		"melee_stamina": 10.0, "melee_noise": 80.0, "melee_pen": 1, "melee_knock": 160.0,
		"melee_arc": 1.0, "melee_takedown": true}


## The equipped tool's melee fields, butt strike when holding a firearm, or the
## fist fallback when no tool is equipped / the tool has reached zero condition.
func _active_melee_stats() -> Dictionary:
	if weapon != null and weapon.def.get("melee", false):
		var it: Dictionary = Game.gear.get("w%d" % slot_i, {})
		if not it.is_empty() and Items.cond_of(it) > 0.0:
			return weapon.def
		return _fist_stats()
	if weapon != null:
		return _butt_stats()
	return _fist_stats()


func _melee_style() -> String:
	if weapon != null:
		if weapon.def.get("melee", false):
			var it: Dictionary = Game.gear.get("w%d" % slot_i, {})
			if not it.is_empty() and Items.cond_of(it) > 0.0:
				match weapon.id:
					"knife": return "stab"
					"hatchet": return "chop"
					"crowbar": return "swing"
					_: return "push"
			return "punch"
		return "butt"
	return "punch"


## Move to the carried hand tool when the active firearm has no rounds.  This
## is used by V so the emergency attack is a real object melee attack whenever
## one is available, while a loaded firearm never changes slots unexpectedly.
func switch_to_empty_melee() -> bool:
	if weapon == null or weapon.def.get("melee", false) or weapon.ammo > 0 or weapon.is_reloading():
		return false
	var other := 1 - slot_i
	if other < 0 or other >= slots.size() or slots[other].is_empty() or not Items.get_def(slots[other]).get("melee", false):
		return false
	switch_slot(other)
	if raid.hud:
		raid.hud.toast("弹药耗尽，已切换近战物体", 1.2)
	return true


func _wear_melee() -> void:
	if raid.is_hub():
		return
	if weapon == null or not weapon.def.get("melee", false):
		return
	var it: Dictionary = Game.gear.get("w%d" % slot_i, {})
	if it.is_empty() or it.id != weapon.id:
		return
	if not it.has("data"):
		it["data"] = {}
	var c := maxf(0.0, Items.cond_of(it) - Items.melee_wear_of(weapon.id))
	it.data["cond"] = c
	if c <= 0.0 and raid.hud:
		raid.hud.toast("%s 已损坏，只能用拳头" % Items.name_of(weapon.id), 2.0)


## Melee: a quick jab by default, or a heavier hit when a mouse button was held.
## Bare hands alternate by button (right by default, left when use_left is true).
## Unaware humans struck from behind die silently (takedown); otherwise a cut + shove.
func melee(power := 1.0, from_charge := false, use_left := false) -> Actor:
	cancel_melee_charge()
	power = clampf(power, 1.0, 1.0 + MELEE_CHARGE_MAX_BONUS)
	var now := Game.ms() / 1000.0
	if dead or use_timer > 0.0 or now < melee_cd:
		return null
	var md := _active_melee_stats()
	var style := _melee_style()
	var cost: float = float(md.get("melee_stamina", 16.0))
	if stamina < cost:
		melee_swing_charged = false
		melee_swing_left = false
		if raid.hud:
			raid.hud.toast("体力不足，无法挥动近战物体", 1.2)
		return null
	stamina -= cost
	melee_swing_charged = from_charge
	melee_swing_left = use_left and weapon == null
	melee_cd = now + float(md.get("melee_cd", 0.55))
	var swing_vol := -4.0 if style in ["stab", "chop", "swing", "push"] else (-5.0 if style == "butt" else -8.0)
	Sfx.play("swoosh", global_position, swing_vol, 0.1)
	var hit_sfx := "stab" if style in ["stab", "chop", "swing", "push"] else "hit_flesh"
	gun_kick = 5.0 * (0.85 + 0.35 * (power - 1.0))
	var best := melee_target()
	if best != null:
		var to_best: Vector2 = best.global_position - global_position
		if to_best.length_squared() > 0.01:
			# Auto-aim the swing at whatever valid target was found: lock the
			# facing briefly so the body/arm animation follows this direction.
			melee_face_dir = to_best.normalized()
			aim_dir = melee_face_dir
			melee_face_lock = MELEE_FACE_LOCK
	var sw := aim_dir.angle()
	for i in 0 if raid.view3d else 6:      # the 3D view moves the arm
		var a := sw + (i - 2.5) * 0.28
		raid.fx._add(global_position + Vector2(0, -8) + Vector2.from_angle(a) * 14.0, Vector2.from_angle(a) * 30.0, 8.0, 0.0,
			0.12, Color(1.6, 1.6, 1.5, 0.8), 1.0, Fx.F_FADE)
	if best == null:
		return null
	var dir := (best.global_position - global_position).normalized()
	best.melee_reaction(style, dir)
	var dmg: float = float(md.get("melee_damage", 34.0)) * power
	if can_counter(best):
		# a hound mid-leap: the knife meets it in the air
		var h: Hound = best
		h.bit = true
		h.take_hit(maxf(80.0 * power, dmg * 1.4), dir, self, int(md.get("melee_pen", 1)), h.global_position + Vector2(0, -6))
		h.knock += dir * float(md.get("melee_knock", 140.0)) * power
		if not h.dead:
			h._set_state(Hound.S.RECOVER)
			h.recover_time = 1.6
		Sfx.play(hit_sfx, h.global_position, 0.0, 0.05)
		Game.add_xp(10, "反击")
		Game.quest_event("do", "counter")
		Game.hitstop(0.07)
		add_trauma(0.18)
		_wear_melee()
		return best
	if can_takedown(best) and bool(md.get("melee_takedown", true)):
		best.armor = {}
		best.take_hit(9999.0, dir, self, 9, best.global_position + Vector2(0, -8))
		Sfx.play(hit_sfx, best.global_position, 0.0, 0.05)
		Game.add_xp(25, "暗杀")
		Game.quest_event("do", "takedown")
		Game.hitstop(0.08)
		add_trauma(0.15)
		_wear_melee()
	else:
		var msurf: Dictionary = shot_surface()
		if best.has_method("take_hit_at") and str(msurf.get("kind", "")) == "actor" and msurf.get("actor") == best:
			best.take_hit_at(dmg, dir, self, int(md.get("melee_pen", 1)), best.global_position + Vector2(0, -8), msurf.get("p3", Vector3.INF))
		else:
			best.take_hit(dmg, dir, self, int(md.get("melee_pen", 1)), best.global_position + Vector2(0, -8))
		best.knock += dir * float(md.get("melee_knock", 140.0)) * power
		Sfx.play(hit_sfx, best.global_position, -3.0, 0.1)
		Game.hitstop(0.04 + 0.04 * (power - 1.0))
		add_trauma(0.22 + 0.12 * (power - 1.0))
		raid.make_noise(global_position, float(md.get("melee_noise", 90.0)), self)
		_wear_melee()
	return best


## G: throw a grenade at the aim point (max ~200 px).
# A small noise calls one curious guard. It cannot interrupt a fight or
# reveal the thrower to enemies who did not see the throw.
func stone_landing(point: Vector2) -> Vector2:
	var end := global_position + (point - global_position).limit_length(STONE_RANGE)
	if end.distance_to(global_position) < 1:
		return global_position
	var query := PhysicsRayQueryParameters2D.create(global_position, end, Actor.LAYER_BULLET)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var dist := maxf(0.0, global_position.distance_to(hit.position) - 5.0)
		end = global_position + global_position.direction_to(end) * dist
	return end


func throw_stone() -> bool:
	if dead or not input_enabled or raid.is_hub() or raid.state != "play" or raid.ui_open or riding() or use_timer > 0 or stone_cd > 0:
		return false
	if stones <= 0:
		raid.hud.toast("本区熟练度 2 解锁投石" if Raid.Fieldwork.points(raid.map.region) < 2 else "石子用完了")
		return false
	var end := stone_landing(aim_point)
	if end.distance_to(global_position) < 32:
		raid.hud.toast("换个落点，避开墙壁和脚下")
		return false
	stone_origin = global_position
	stone_goal = end
	stone_time = 0.0
	stone_cd = 8.0
	stones -= 1
	return true


func _tick_stone(delta: float) -> void:
	stone_cd = maxf(0, stone_cd - delta)
	if stone_time < 0:
		return
	var before := stone_time
	stone_time += delta
	if before < STONE_FLIGHT and stone_time >= STONE_FLIGHT:
		Sfx.play("step_gravel", stone_goal, -2.0, 0.05, 1.45)
		var nearest: Raider
		var distance: float = 125.0 * raid.noise_mul
		for e in raid.men():
			if not is_instance_valid(e) or e.dead or not hostile_to(e) or e.sniper or e.title != "":
				continue
			if e.state not in [Raider.S.IDLE, Raider.S.PATROL] or e.target != null:
				continue
			var d := stone_goal.distance_to(e.global_position)
			if d < distance and raid.line_of_sight(e.global_position, stone_goal):
				nearest = e
				distance = d
		if nearest:
			nearest.hear(stone_goal, self)
	if stone_time > STONE_FLIGHT + 0.6:
		stone_time = -1.0


func throw_grenade() -> void:
	if dead or raid.is_hub() or use_timer > 0.0 or Game.ms() / 1000.0 < throw_cd:
		return
	for inv in Game.carried_invs():
		for it in inv.items:
			if it.id == "grenade":
				it.n -= 1
				if it.n <= 0:
					inv.remove(it)
				else:
					inv.changed.emit()
				throw_cd = Game.ms() / 1000.0 + 0.9
				raid.grenades.throw(global_position + Vector2(0, -10), aim_point, self, team)
				Sfx.play("grenade_pin", global_position, -4.0)
				gun_kick = 3.0
				return
	raid.hud.toast("没有手雷")


func grenade_count() -> int:
	var n := 0
	for inv in Game.carried_invs():
		for it in inv.items:
			if it.id == "grenade":
				n += it.n
	return n


func reserve_for(cal: String) -> int:
	return raid.inv_count_caliber(cal)


func start_reload(reserve: int) -> bool:
	if not super.start_reload(reserve):
		return false
	if raid and raid.fieldwork.active("combat"):
		weapon.reloading *= 0.88
		weapon.reload_total = weapon.reloading
	return true


func request_reload() -> void:
	if weapon == null:
		return
	if weapon.def.get("melee", false):
		if raid.hud:
			raid.hud.toast("近战物体不需要换弹" if Items.cond_of(Game.gear.get("w%d" % slot_i, {})) > 0.0 else "近战物已损坏，只能用拳头", 1.2)
		return
	if weapon.jammed:
		if not weapon.is_reloading():
			weapon.clearing = true
			weapon.reloading = 0.8
			weapon.reload_total = weapon.reloading
			Sfx.play("reload_out", global_position, -6.0)
		return
	if start_reload(reserve_for(weapon.def.get("caliber", ""))):
		pass


func _finish_reload() -> void:
	if weapon.clearing:
		weapon.clearing = false
		weapon.jammed = false
		weapon.reloading = 0.0
		Sfx.play("reload_in", global_position, -6.0)
		return
	var cal: String = weapon.def.get("caliber", "")
	var need: int = weapon.def.get("mag", 0) - weapon.ammo
	if weapon.def.get("reload_single", false):
		need = 1
	var got: int = raid.inv_take_caliber(cal, need)
	weapon.ammo += got
	weapon.reloading = 0.0
	Sfx.play("reload_in", global_position, -4.0)
	if weapon.def.get("reload_single", false) and weapon.ammo < weapon.def.get("mag", 0) and reserve_for(cal) > 0:
		start_reload(reserve_for(cal))


func switch_slot(i: int) -> void:
	if i == slot_i or i >= slots.size() or slots[i] == "":
		return
	if weapon:
		slot_ammo[slot_i] = weapon.ammo
	slot_i = i
	equip(slots[i], false, slot_mods[i])
	weapon.ammo = slot_ammo[i]
	Sfx.play("equip", global_position, -6.0)


func noise_mul() -> float:
	return Skills.noise_mul()


func bleed_rate_mul() -> float:
	return Skills.bleed_mul()


## Rebuild the held weapon (after attachments / skills change), keeping the loaded ammo.
func refresh_weapon() -> void:
	if weapon == null or slots[slot_i] == "":
		return
	var am := weapon.ammo
	var mi := weapon.mode_i
	equip(slots[slot_i], false, slot_mods[slot_i])
	weapon.ammo = min(am, int(weapon.def.get("mag", am)))
	weapon.mode_i = mi


func _on_fired() -> void:
	reticle_kick_ms = Game.ms()
	raid.shots += 1
	if raid.shots == 1 and raid.story and raid.map.snowy() and Game.quest_active("s_silent"):
		raid.hud.toast("你开枪了——“别吵醒它们”这一趟不算。", 3.0)
	var d: Dictionary = weapon.def
	# the last fifth of a magazine: a light rattle with each shot, a little louder towards the end, so the ear
	# knows a reload is coming without a look at the numbers
	var mag: int = d.get("mag", 10)
	var low := maxi(2, roundi(mag * 0.2))
	if mag >= 6 and weapon.ammo <= low:
		Sfx.play("dry_fire", global_position, lerpf(-9.0, -16.0, float(weapon.ammo) / low), 0.03, 1.3)
	_wear_weapon()


## Each shot wears the weapon; worn weapons can jam (R to clear).
func _wear_weapon() -> void:
	if raid.is_hub():
		return
	var it: Dictionary = Game.gear.get("w%d" % slot_i, {})
	if it.is_empty() or it.id != weapon.id:
		return
	if not it.has("data"):
		it["data"] = {}
	var c: float = max(0.0, Items.cond_of(it) - Items.wear_of(weapon.id))
	it.data["cond"] = c
	if weapon.ammo > 0 and randf() < Items.jam_chance(c):
		weapon.jammed = true
		Sfx.play("jam", global_position, -2.0)
		raid.hud.toast("卡壳！按 R 排除", 1.8)


func add_trauma(t: float) -> void:
	trauma = min(1.0, trauma + t)


func _update_camera(delta: float) -> void:
	var cam: Camera2D = raid.camera
	var mouse := aim_point
	# Hip fire and iron sights keep the same look bias: entering ADS must not
	# pan the view, so the crosshair stays put and only tightens in place.
	var look_max := 70.0
	var off := (mouse - global_position)
	var target_look := off * 0.22
	if riding():
		# Keep the way ahead visible even when the pointer is parked on a HUD corner.
		target_look = velocity * 0.23
	target_look = target_look.limit_length(look_max)
	cam_look = cam_look.lerp(target_look, 1.0 - pow(0.001, delta))
	trauma = max(0.0, trauma - delta * 2.2)
	# a smooth wobble of a few hertz rather than a new random spot every frame (that read as a buzz at high fps);
	# 3 px (about 13 pixels on a 1080p screen) at full trauma, was 6; pause menu: off / half / full
	var sh := trauma * trauma * Game.shake_k()
	var t := Game.ms() / 1000.0
	var shake := Vector2(sin(t * 29.0) + 0.6 * sin(t * 47.0 + 1.7), sin(t * 33.0 + 0.9) + 0.6 * sin(t * 53.0 + 2.6)) / 1.6 * sh * 3.0
	cam.global_position = global_position + Vector2(0, -10) + cam_look + shake
	if raid.view3d == null:
		cam.global_position = cam.global_position.round()


func start_use(item_id: String, dur: float, cb: Callable) -> void:
	use_item = item_id
	if Items.get_def(item_id).get("type", "") == "med":
		dur *= Skills.use_time_mul()
	use_timer = dur
	use_total = dur
	use_cb = cb
	Sfx.play("use_med", global_position, -6.0)


func _use_tick(delta: float) -> void:
	if use_timer > 0.0:
		use_timer -= delta
		if use_timer <= 0.0:
			use_timer = 0.0
			if use_cb.is_valid():
				use_cb.call()
			use_item = ""


## One of our bullets / blades / grenades hurt something: queue a yellow hit X
## at the actual 3D hit point (several enemies hit by one blast each get one),
## together with the red damage number shown above that X.
func hit_confirm(kill: bool, armored: bool, at3 := Vector3.INF, dmg := 0.0, label := "") -> void:
	var now: int = Game.ms()
	hitmark_ms = now
	hitmark_kill = kill
	hitmark_armor = armored
	if at3.is_finite():
		hit_fx.append({"p3": at3, "ms": now, "kill": kill, "dmg": dmg, "label": label})
		if hit_fx.size() > 24:
			hit_fx.pop_front()
	if now - _hit_sfx_ms >= 40:
		_hit_sfx_ms = now
		Sfx.ui("killmark" if kill else "hitmark", -7.0 if kill else -12.0)


func take_hit(dmg: float, dir: Vector2, shooter: Node, pen: int, pos: Vector2, hit3 := Vector3.INF) -> void:
	if dead or (raid and raid.state == "extracted"):
		return
	if shooter is Raider:
		dmg *= enemy_dmg
	var hp0 := hp
	# where it came from (HUD hit-direction arcs): the shooter if known, else back along the bullet
	var src := global_position - dir * 200.0
	if shooter is Node2D and is_instance_valid(shooter) and shooter != self:
		src = (shooter as Node2D).global_position
	hit_marks.append({"src": src, "t": 1.4, "k": clampf(dmg / 40.0, 0.4, 1.0)})
	if hit_marks.size() > 6:
		hit_marks.pop_front()
	super.take_hit(dmg, dir, shooter, pen, pos, hit3)
	if AutoTest.active:
		AutoTest.log_msg("HIT by %s dmg=%.1f lost=%.1f" % [shooter.kind if shooter is Actor else str(shooter), dmg, hp0 - hp])
	add_trauma(0.35)
	raid.on_player_hurt(dmg)
	if randf() < dmg / 160.0:
		fracture = true


func die(killer: Node) -> void:
	super.die(killer)
	raid.on_player_died(killer)
