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
const EAVE_H := 2.42         # m: wall-top / roof eave lip height (the highest bullet surface outside)
const EAVE_OVER := 0.38      # m: how far the roof lip overhangs past a wall cell
const WALL_H := 2.4
const FOV := 27.0            # a long lens from far away: little perspective, but things do have depth
const PITCH := 47.0          # degrees the camera looks down
const DIST := 33.0           # m from the camera to the spot it looks at
const ZOOM_MIN := 0.75       # mouse wheel: widest view
const ZOOM_MAX := 1.75       # mouse wheel: closest view
const ZOOM_STEP := 0.1       # zoom change per wheel notch
const ZOOM_SPEED := 8.0      # zoom units per second while easing
const CAM_YAW_START := PI * 0.25  # default view: across the map grid
const CAM_TURN_SPEED := 1.9  # rad/s while Z / C is held (about 109 deg/s)
const HOLE := 0.105          # radius of the see-through hole, part of the picture's height
const PICK_LAYER := 1 << 19  # 3D ray-pick layer of solid target models (not a gameplay physics layer)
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
const Dummy3D := preload("res://scripts/view3d/training_dummy3d.gd")
var training_nodes: Array = []   # {t: TrainingTarget, n: Node3D root, body: Node3D, parts, picks, ...}
var training_by_id := {}         # TrainingTarget instance id -> its training_nodes entry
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
var zoom := 1.0                  # mouse wheel zoom factor (1 = default lens)
var zoom_target := 1.0
var cam_yaw := CAM_YAW_START     # radians around the look-at point (Z left / C right)
var cam_yaw_target := CAM_YAW_START
var cam_flat := Vector2(0.7071, 0.7071)   # ground-plane direction from target toward the camera
var shot_kick := 0.0             # short camera punch after the player fires (decays in _process)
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


## The CollisionShape2D a 2D physics ray hit (null when it cannot be resolved).
static func hit_shape(col, hit: Dictionary) -> CollisionShape2D:
	if col is CollisionObject2D and hit.has("shape"):
		var idx := int(hit.shape)
		if idx >= 0:
			var owner_id: int = int(col.shape_find_owner(idx))
			var node = col.shape_owner_get_owner(owner_id)
			if node is CollisionShape2D:
				return node
	return null


## See-through cover: windows, fences, cloth shelters, clotheslines. Never a surface for aim or impacts.
static func hit_transparent(col, sh: CollisionShape2D = null) -> bool:
	if sh != null and sh.has_meta("transparent") and bool(sh.get_meta("transparent")):
		return true
	return col != null and is_instance_valid(col) and col.has_meta("transparent") and bool(col.get_meta("transparent"))


## Top height and overhang of a bullet-blocking shape. A map wall without an explicit
## material gets the roof eave lip (2.42 m, 0.38 m overhang) only while that house's
## roof is on; while the roof is faded (standing inside / right beside the house) it
## stays a plain wall top so the invisible roof never catches the cursor or a shot.
## Props use their own "top". `near` (world map px) picks the wall cell under the hit.
func surface_info(sh: CollisionShape2D, near := Vector2.INF) -> Dictionary:
	if sh == null:
		return {"top": WALL_H, "margin": 0.0, "wall": false}
	if sh.has_meta("mat"):
		return {"top": float(sh.get_meta("top", WALL_H)), "margin": 0.0, "wall": false}
	var info := {"top": WALL_H, "margin": 0.0, "wall": true}
	if near == Vector2.INF or not (sh.shape is RectangleShape2D):
		return info
	var house := _house_at_wall(sh, near)
	if house != null and float(house.k) > 0.5:
		info["top"] = EAVE_H
		info["margin"] = EAVE_OVER
	return info


## House whose roof covers this wall cell (null for a free-standing wall or no house).
func _house_at_wall(sh: CollisionShape2D, near: Vector2) -> Houses3D.House:
	if raid == null or scenery == null or scenery.walls == null:
		return null
	var hs: Houses3D = scenery.walls.houses
	if hs == null or hs.map == null or hs.at.is_empty():
		return null
	var c := float(MapData.CELL)
	var sz: Vector2 = (sh.shape as RectangleShape2D).size
	var center := sh.global_position
	var x0 := int(floor((center.x - sz.x * 0.5) / c))
	var x1 := int(ceil((center.x + sz.x * 0.5) / c)) - 1
	var cy := clampi(int(floor(center.y / c)), 0, hs.map.ch - 1)
	var cx := clampi(int(floor(near.x / c)), 0, hs.map.cw - 1)
	var idx := hs.at[cy * hs.map.cw + cx]
	if idx == 0:
		# side-face hits sit just outside the row's column range
		for off: int in [1, -1]:
			var cx2: int = cx + off
			if cx2 >= maxi(x0, 0) and cx2 <= mini(x1, hs.map.cw - 1):
				idx = hs.at[cy * hs.map.cw + cx2]
				if idx > 0:
					break
	if idx > 0 and idx <= hs.list.size():
		return hs.list[idx - 1]
	return null


## Whether a map-px point lies inside the shape's footprint (optionally grown by margin metres).
static func shape_contains(sh: CollisionShape2D, p: Vector2, margin_m := 0.0) -> bool:
	if sh == null or not is_instance_valid(sh) or sh.shape == null:
		return false
	var lp: Vector2 = sh.global_transform.affine_inverse() * p
	var m := margin_m * PXM
	if sh.shape is RectangleShape2D:
		var hs: Vector2 = (sh.shape as RectangleShape2D).size * 0.5
		return absf(lp.x) <= hs.x + m and absf(lp.y) <= hs.y + m
	if sh.shape is CircleShape2D:
		return lp.length() <= (sh.shape as CircleShape2D).radius + m
	return false


## Nearest hit of a 3D ray (metres, normalised) against Raid.cover_boxes: axis-aligned boxes
## rotated around Y with a real [bottom, top] height band. Used for open-frame props whose
## visible parts do not fill their footprint (e.g. the notice board's panel, roof and posts).
static func hit_cover_boxes(boxes: Array, o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	if boxes.is_empty() or max_t <= 0.02:
		return {}
	var best := {}
	var best_t := max_t
	for box: Dictionary in boxes:
		var c: Vector2 = box.center
		var half: Vector2 = box.half
		var yaw := float(box.yaw)
		var cs := cos(yaw)
		var sn := sin(yaw)
		var wx := o.x - c.x / PXM
		var wz := o.z - c.y / PXM
		# world -> box-local: invert the model yaw (local +Z turns toward +X with +yaw)
		var ox := wx * cs - wz * sn
		var oz := wx * sn + wz * cs
		var dx := d.x * cs - d.z * sn
		var dz := d.x * sn + d.z * cs
		var hx := half.x / PXM
		var hz := half.y / PXM
		var lo := float(box.bottom)
		var hi := float(box.top)
		var tn := -INF
		var tf := INF
		var axis := ""
		var face := 0.0
		# X slab
		if absf(dx) < 0.000001:
			if absf(ox) > hx:
				continue
		else:
			var x1 := (-hx - ox) / dx
			var x2 := (hx - ox) / dx
			if x1 > x2:
				var xt := x1
				x1 = x2
				x2 = xt
			if x1 > tn:
				tn = x1
				axis = "x"
				face = -signf(dx)
			tf = minf(tf, x2)
		# Z slab
		if absf(dz) < 0.000001:
			if absf(oz) > hz:
				continue
		else:
			var z1 := (-hz - oz) / dz
			var z2 := (hz - oz) / dz
			if z1 > z2:
				var zt := z1
				z1 = z2
				z2 = zt
			if z1 > tn:
				tn = z1
				axis = "z"
				face = -signf(dz)
			tf = minf(tf, z2)
		# Y band
		if absf(d.y) < 0.000001:
			if o.y < lo or o.y > hi:
				continue
		else:
			var y1 := (lo - o.y) / d.y
			var y2 := (hi - o.y) / d.y
			if y1 > y2:
				var yt := y1
				y1 = y2
				y2 = yt
			if y1 > tn:
				tn = y1
				axis = "y"
				face = -signf(d.y)
			tf = minf(tf, y2)
		if tn > tf or tn <= 0.02 or tn >= best_t:
			continue
		var ln := Vector3.ZERO
		if axis == "x":
			ln = Vector3(face, 0.0, 0.0)
		elif axis == "z":
			ln = Vector3(0.0, 0.0, face)
		else:
			ln = Vector3(0.0, face, 0.0)
		var n := Vector3(ln.x * cs + ln.z * sn, ln.y, -ln.x * sn + ln.z * cs)
		best_t = tn
		best = {
			"t": tn, "p3": o + d * tn, "normal": n, "box": box,
			"top_hit": axis == "y" and face > 0.0,
			"bottom_hit": axis == "y" and face < 0.0,
		}
	return best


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
	for t in raid.training_targets:
		add_training_target(t)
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
	Game.fit_full(overlay)
	raid.decals.sink = self
	Game.quality_changed.connect(_on_quality)
	_on_quality()
	_process(0.0)


# ================================================================== projection
func screen_of(p: Vector2, hpx := 0.0) -> Vector2:
	return cam.unproject_position(lp3(p, hpx))


## World-space 3D point -> screen; returns Vector2.INF when behind the camera.
func screen_of3(p3: Vector3) -> Vector2:
	if cam.is_position_behind(p3):
		return Vector2.INF
	return cam.unproject_position(p3)


func screen_dir(p: Vector2, d: Vector2) -> Vector2:
	var v := screen_of(p + d * 16.0, GUN_H) - screen_of(p, GUN_H)
	return v.normalized() if v.length() > 0.001 else d


## The cursor as a logic point at gun height (the plane the crosshair lives on).
## Walls, doors, props and bodies do NOT clamp the crosshair: the pointer may sit across them,
## so the crosshair stays under the mouse and the character turns toward that spot.
func mouse_world() -> Vector2:
	return cursor_world(get_viewport().get_mouse_position())


func mouse_surface() -> Dictionary:
	return cursor_surface(get_viewport().get_mouse_position())


func cursor_world(mp: Vector2) -> Vector2:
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
	return Vector2(w.x * PXM, w.z * PXM - GUN_H)


## Ray vs a walking upright body cylinder: only a pixel really overlapping the body
## hits, and the hit is where the ray enters the model, never a snap to its axis.
func _ray_actor_hit(e: Dictionary, o: Vector3, d: Vector3) -> Dictionary:
	if not is_instance_valid(e.a):
		return {}
	var a: Actor = e.a
	if a.dead or a == raid.player or a.modulate.a < 0.5:
		return {}
	var ap := to3(a.global_position)
	var rad := float(e.wide)
	var tall := float(e.tall)
	var rx := o.x - ap.x
	var rz := o.z - ap.z
	var aa := d.x * d.x + d.z * d.z
	if aa < 0.000001:
		return {}
	var bb := 2.0 * (rx * d.x + rz * d.z)
	var cc := rx * rx + rz * rz - rad * rad
	var disc := bb * bb - 4.0 * aa * cc
	var best := {}
	if disc >= 0.0:
		var t0 := (-bb - sqrt(disc)) / (2.0 * aa)
		var y0 := o.y + d.y * t0
		if t0 > 0.02 and y0 >= 0.0 and y0 <= tall:
			var p := o + d * t0
			var nr := Vector3(p.x - ap.x, 0.0, p.z - ap.z)
			if nr.length_squared() > 0.0001:
				nr = nr.normalized()
			best = {"t": t0, "kind": "actor", "raw": Vector2(p.x * PXM, p.z * PXM),
				"h": y0, "p3": p, "normal": nr, "actor": a}
	if d.y < -0.0001 and tall < o.y:
		var tt := (tall - o.y) / d.y
		if tt > 0.02 and (best.is_empty() or tt < float(best.t)):
			var pt := o + d * tt
			var cx := pt.x - ap.x
			var cz := pt.z - ap.z
			if cx * cx + cz * cz <= rad * rad:
				best = {"t": tt, "kind": "actor", "raw": Vector2(pt.x * PXM, pt.z * PXM),
					"h": tall, "p3": pt, "normal": Vector3.UP, "actor": a}
	return best


## What the pointer pixel actually overlaps, first model along the camera ray:
## solid target meshes (exact 3D triangle pick), character bodies, opaque wall/prop faces
## and tops, else the ground plane. Transparent cover and roofs are passed through.
## Returns raw map px x/z, the hit height h and its 3D point; kind is "actor", "wall",
## "prop", "ground" or "far".
func _pick_surface(mp: Vector2) -> Dictionary:
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	if d.y > -0.0001:
		var far3 := o + d * 80.0
		return {"raw": Vector2(far3.x * PXM, far3.z * PXM), "h": GUN_Y, "p3": far3,
			"normal": Vector2.UP, "kind": "far"}
	var tg := -o.y / d.y                         # ray parameter at the ground plane
	var g3 := o + d * tg
	var ground_raw := Vector2(g3.x * PXM, g3.z * PXM)
	var best := {"t": tg, "kind": "ground", "raw": ground_raw, "h": 0.0, "p3": g3, "normal": Vector2.UP}
	var best_t := tg
	# 3D parts of open-frame props (notice board panel / roof / posts): the gaps between
	# them stay see-through for the crosshair, matching the visible model.
	if raid != null and not raid.cover_boxes.is_empty():
		var hb := hit_cover_boxes(raid.cover_boxes, o, d, tg)
		if not hb.is_empty() and float(hb.t) > 0.01 and float(hb.t) < best_t:
			var pb: Vector3 = hb.p3
			var nb: Vector3 = hb.normal
			best_t = float(hb.t)
			best = {"t": best_t, "kind": "prop", "raw": Vector2(pb.x * PXM, pb.z * PXM),
				"h": pb.y, "p3": pb, "normal": Vector2(nb.x, nb.z),
				"top_hit": bool(hb.get("top_hit", false))}

	# 1. training target visual meshes: true ray/triangle pick at the cursor pixel.
	if not is_inside_tree():
		return best
	var w3 := get_world_3d()
	if w3 != null and w3.direct_space_state != null:
		var q3 := PhysicsRayQueryParameters3D.create(o, o + d * tg, PICK_LAYER)
		q3.collide_with_areas = false
		q3.collide_with_bodies = true
		var h3: Dictionary = w3.direct_space_state.intersect_ray(q3)
		if not h3.is_empty():
			var col = h3.collider
			var who = col.get_meta("view_actor", null) if col != null and col.has_meta("view_actor") else null
			var hp3: Vector3 = h3.position
			var k3 := (hp3 - o).dot(d)
			if who != null and is_instance_valid(who) and not who.dead and k3 > 0.01 and k3 < best_t:
				best_t = k3
				best = {"t": k3, "kind": "actor", "raw": Vector2(hp3.x * PXM, hp3.z * PXM),
					"h": hp3.y, "p3": hp3, "normal": h3.normal, "actor": who,
					"part": str(col.get_meta("view_part", ""))}

	# 2. walking bodies near the picture: ray against their upright body volume.
	for e in shown:
		if e.rig == null:
			continue
		var cand: Dictionary = _ray_actor_hit(e, o, d)
		if not cand.is_empty() and float(cand.t) > 0.01 and float(cand.t) < best_t:
			best_t = float(cand.t)
			best = cand

	# 3. walls and props: walk the camera ray's footprint across 2D bullet blockers.
	if raid == null or raid.get_world_2d() == null:
		return best
	var cam2 := Vector2(o.x * PXM, o.z * PXM)
	var seg := ground_raw - cam2
	var seg_len := seg.length()
	if seg_len <= 1.0:
		return best
	var space: PhysicsDirectSpaceState2D = raid.get_world_2d().direct_space_state
	var dir2 := seg / seg_len
	var cur := cam2
	# Walls and props share one StaticBody2D per layer, so excluding a body RID would drop
	# every wall at once. Instead step the ray's start just past each rejected high hit;
	# a 2D ray does not report shapes that contain its origin, so the next lower one wins.
	for _i in 24:
		var q := PhysicsRayQueryParameters2D.create(cur, ground_raw, Actor.LAYER_BULLET)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			break
		var col: Object = hit.collider
		var sh: CollisionShape2D = hit_shape(col, hit)
		var hp: Vector2 = hit.position
		if hit_transparent(col, sh):
			cur = hp + dir2 * 1.6
			if cam2.distance_to(cur) >= seg_len:
				break
			continue
		var info := surface_info(sh, hp)
		var top := float(info.top)
		var wall_like := bool(info.wall)
		var ratio := clampf(cam2.distance_to(hp) / seg_len, 0.0, 1.0)
		var t_side := tg * ratio
		var y_hit := o.y + d.y * t_side
		var side_ok := y_hit >= -0.05 and y_hit <= top + 0.03
		var t_top := -1.0
		var top_raw := Vector2.ZERO
		if top < o.y:
			var tt := (top - o.y) / d.y
			if tt > 0.01 and tt <= tg + 0.02:
				var p3t := o + d * tt
				var p2t := Vector2(p3t.x * PXM, p3t.z * PXM)
				if shape_contains(sh, p2t, float(info.margin)):
					t_top = tt
					top_raw = p2t
		var kind := "wall" if wall_like or raid.map.wall_at(raid.map.cell_of(hp - hit.normal * 2.0)) >= 0 else "prop"
		if t_top > 0.0 and (not side_ok or t_top <= t_side):
			var pt3 := o + d * t_top
			if t_top < best_t:
				return {"t": t_top, "kind": kind, "raw": top_raw, "h": top, "p3": pt3, "normal": Vector2.UP, "top_hit": true}
			return best
		if side_ok and t_side < best_t:
			return {"t": t_side, "kind": kind, "raw": hp, "h": maxf(y_hit, 0.0),
				"p3": Vector3(hp.x / PXM, maxf(y_hit, 0.0), hp.y / PXM), "normal": hit.normal}
		cur = hp + dir2 * 1.6
		if cam2.distance_to(cur) >= seg_len:
			break
	return best


func cursor_surface(mp: Vector2) -> Dictionary:
	return _pick_surface(mp)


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
	return lerpf(0.15, 1.0, smoothstep(-0.35, 0.8, d.x * cam_flat.x + d.z * cam_flat.y))


# ================================================================== camera
func _camera() -> void:
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 1.0
	cam.far = 95.0
	cam.rotation_degrees = Vector3(-PITCH, rad_to_deg(cam_yaw), 0)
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


## Mouse wheel zoom: positive steps zoom in, negative steps zoom out.
func zoom_by(steps: float) -> void:
	zoom_target = clampf(zoom_target + steps * ZOOM_STEP, ZOOM_MIN, ZOOM_MAX)


## Keeps the 16:9 horizontal view on tall windows; wide windows see more to the sides.
func _lens_fov() -> float:
	var vs := Game.view_size()
	var aspect := vs.x / maxf(vs.y, 1.0)
	var base := 640.0 / 360.0
	if aspect >= base:
		return FOV
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(FOV) * 0.5) * base / aspect))


func camera_yaw() -> float:
	return cam_yaw


func _update_camera(dt := 0.0) -> void:
	if dt > 0.0 and raid != null and raid.state == "play" and not raid.ui_open and not raid.title_mode:
		var turn := Input.get_action_strength("cam_left") - Input.get_action_strength("cam_right")
		if absf(turn) > 0.01:
			cam_yaw_target = wrapf(cam_yaw_target + turn * CAM_TURN_SPEED * dt, -PI, PI)
		cam_yaw = wrapf(lerp_angle(cam_yaw, cam_yaw_target, 1.0 - exp(-22.0 * dt)), -PI, PI)
	if dt > 0.0 and not is_equal_approx(zoom, zoom_target):
		zoom = move_toward(zoom, zoom_target, ZOOM_SPEED * dt)
	if cam:
		cam.fov = _lens_fov() / zoom
	var c2: Camera2D = raid.camera
	var player: Player = raid.player
	_walk_offset = player.walk_render_offset() if player and not raid.title_mode else Vector2.ZERO
	if player and player.riding():
		raid.transport.render(_walk_offset)
	mid = to3(c2.global_position + Vector2(0, 10) + _walk_offset)
	shot_kick = maxf(0.0, shot_kick - dt * 11.0)
	var punch := shot_kick * shot_kick
	cam.rotation_degrees = Vector3(-PITCH + punch * 1.15, rad_to_deg(cam_yaw), punch * 0.45 * sin(shot_kick * 37.0))
	cam.position = mid + cam.basis.z * DIST * step_back + cam.basis.z * (0.55 * punch)
	cam_flat = Vector2(cam.basis.z.x, cam.basis.z.z).normalized()
	day.follow(mid, (player.global_position + _walk_offset) / PXM)


## A small camera punch for each player shot (scaled by the weapon's kick).
func add_shot_kick(k: float) -> void:
	shot_kick = clampf(maxf(shot_kick, 0.0) + k, 0.0, 1.0)


## Entry (rig, height, width) of an actor in the 3D view; empty when it is not drawn there.
func entry_of(a) -> Dictionary:
	if a == null or not is_instance_valid(a):
		return {}
	return by_id.get(a.get_instance_id(), {})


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
		var vs := Game.view_size()
		var on := al > 0.02 and sp.x > -70.0 and sp.y > -40.0 and sp.x < vs.x + 70.0 and sp.y < vs.y + 130.0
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


## Hub straw dummy: split into breakable parts (stump, lower stick, body core,
## left/right crossbar arms, top stick + head) each with its own pick volume.
func add_training_target(t) -> void:
	if t == null:
		return
	var root := Node3D.new()
	add_child(root)
	var base := to3(t.global_position, scenery.rest(t.global_position / PXM))
	root.position = base
	var scale_k: float = 1.16 if t.target_kind == "melee" else 1.0
	root.basis = Basis(Vector3.UP, t.target_yaw) * Basis.from_scale(Vector3.ONE * scale_k)
	var meshes: Dictionary = Dummy3D.meshes()
	var stump := Mats.put(root, meshes["stump"], scenery.low_mat)
	stump.position = Dummy3D.pivot("stump")
	var body := Node3D.new()
	root.add_child(body)
	var parts := {}
	var picks := {}
	for key in ["post_low", "core", "arm_l", "arm_r", "post_top"]:
		var mi := Mats.put(body, meshes[key], scenery.low_mat)
		mi.position = Dummy3D.pivot(key)
		parts[key] = mi
		var pb := StaticBody3D.new()
		pb.collision_layer = PICK_LAYER
		pb.collision_mask = 0
		pb.set_meta("view_actor", t)
		pb.set_meta("view_part", key)
		var cs := CollisionShape3D.new()
		cs.shape = (meshes[key] as Mesh).create_trimesh_shape()
		pb.add_child(cs)
		mi.add_child(pb)
		picks[key] = pb
	var en := {"t": t, "n": root, "stump": stump, "body": body, "parts": parts, "picks": picks,
		"base": base, "yaw": t.target_yaw, "scale": scale_k, "debris": [], "collapsing": false,
		"collapse_t": 0.0, "collapse_dir": Vector3(0, 0, 1)}
	training_nodes.append(en)
	training_by_id[t.get_instance_id()] = en
	by_id[t.get_instance_id()] = {"a": t, "wide": 0.58, "tall": 2.05, "rig": null}


func _pick_off(pb) -> void:
	if pb != null and is_instance_valid(pb):
		pb.collision_layer = 0
		pb.set_meta("view_actor", null)
		pb.queue_free()


## Bullet ray vs the dummy's remaining part meshes (PICK_LAYER). `ray` is the
## non-unit (E, slope, D) direction; returned t matches Bullets' parameter.
func ray_training_parts(o: Vector3, ray: Vector3, max_t: float) -> Dictionary:
	if max_t <= 0.02 or not is_inside_tree():
		return {}
	var l2 := ray.length_squared()
	if l2 < 0.0001:
		return {}
	var dn := ray / sqrt(l2)
	var q := PhysicsRayQueryParameters3D.create(o, o + dn * (max_t * sqrt(l2)), PICK_LAYER)
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var h: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty():
		return {}
	var col = h.get("collider")
	if col == null or not col.has_meta("view_actor"):
		return {}
	var who = col.get_meta("view_actor")
	if who == null or not is_instance_valid(who) or who.dead:
		return {}
	var p3: Vector3 = h.position
	return {"t": (p3 - o).dot(ray) / l2, "hit3": p3, "actor": who,
		"part": str(col.get_meta("view_part", "")), "normal": h.normal}


## A hit took one part off the dummy: detach it into a tumbling piece, or fold
## the whole upper dummy down when the lower supporting stick snaps.
func training_part_break(t, part: String, dir: Vector2, _hit3: Vector3) -> void:
	if t == null or not is_instance_valid(t):
		return
	var en: Dictionary = training_by_id.get(t.get_instance_id(), {})
	if en.is_empty():
		return
	var sc: float = en.scale
	var push := Vector3(dir.x, 0.0, dir.y)
	if push.length_squared() < 0.0001:
		push = Basis(Vector3.UP, en.yaw) * Vector3(0, 0, 1)
	push = push.normalized()
	if part == "post_low":
		if bool(en.collapsing):
			return
		en.collapsing = true
		en.collapse_t = 0.0
		en.collapse_dir = (Basis(Vector3.UP, en.yaw).inverse() * push).normalized()
		for key in en.picks.keys():
			_pick_off(en.picks[key])
		en.picks.clear()
		return
	var mi: MeshInstance3D = en.parts.get(part, null)
	if mi == null or not is_instance_valid(mi):
		return
	var pb = en.picks.get(part, null)
	_pick_off(pb)
	en.picks.erase(part)
	en.parts.erase(part)
	var gi: Transform3D = mi.global_transform
	mi.reparent(self, true)
	mi.global_transform = gi
	# Tumble away from the shot with a little randomness, then rest on the ground.
	var side := Vector3(-push.z, 0.0, push.x)
	var vel: Vector3 = push * randf_range(1.3, 2.1) + side * randf_range(-0.55, 0.55) + Vector3.UP * randf_range(1.1, 1.9)
	var axis := Vector3.UP.cross(push)
	if axis.length_squared() < 0.0001:
		axis = Vector3.RIGHT
	axis = (axis + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))).normalized()
	var rest_y: float = (0.055 if part.begins_with("arm") else 0.15) * sc
	en.debris.append({"node": mi, "pos": gi.origin, "vel": vel, "axis": axis,
		"spin": randf_range(2.8, 6.2) * (0.7 if part == "post_top" else 1.0),
		"angle": 0.0, "base_basis": gi.basis, "rest_y": rest_y, "settled": false})


## Rebuild an intact dummy after its auto-reset timer (old debris and pieces are freed).
func reset_training_target(t) -> void:
	if t == null or not is_instance_valid(t):
		return
	var en: Dictionary = training_by_id.get(t.get_instance_id(), {})
	if en.is_empty():
		return
	for d in en.get("debris", []):
		var node = d.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
	var old_root = en.get("n")
	if old_root != null and is_instance_valid(old_root):
		old_root.queue_free()
	training_nodes.erase(en)
	training_by_id.erase(t.get_instance_id())
	by_id.erase(t.get_instance_id())
	add_training_target(t)


func _update_training(dt: float) -> void:
	for e in training_nodes:
		var t = e.t
		if not is_instance_valid(t):
			continue
		var n: Node3D = e.n
		n.position = e.base
		var sc: float = e.scale
		var yb := Basis(Vector3.UP, e.yaw) * Basis.from_scale(Vector3.ONE * sc)
		if bool(e.collapsing):
			n.basis = yb
			e.collapse_t = float(e.collapse_t) + dt
			var k: float = clampf(float(e.collapse_t) / 0.85, 0.0, 1.0)
			var ek: float = 1.0 - pow(1.0 - k, 3.0)
			var f: Vector3 = e.collapse_dir
			var hinge := Vector3(0.0, 0.30, 0.0)
			var axis := Vector3.UP.cross(f)
			if axis.length_squared() < 0.0001:
				axis = Vector3.RIGHT
			axis = axis.normalized()
			var rot := Basis(axis, 1.52 * ek)
			var body: Node3D = e.body
			body.transform = Transform3D(rot, hinge - rot * hinge + Vector3(0.0, -0.16 * ek, 0.0))
		else:
			var w: float = t.wobble
			if absf(w) > 0.0005:
				var d: Vector2 = t.wobble_dir
				n.basis = Basis(Vector3(d.y, 0.0, -d.x), w * 0.32) * yb
			else:
				n.basis = yb
		for d in e.debris:
			if bool(d.settled):
				continue
			var node: Node3D = d.node
			if node == null or not is_instance_valid(node):
				continue
			var v: Vector3 = d.vel
			v.y -= 9.8 * dt
			var p: Vector3 = d.get("pos", node.position) + v * dt
			var ang: float = d.angle + float(d.spin) * dt
			var rest_y: float = d.rest_y
			if p.y <= rest_y:
				p.y = rest_y
				if absf(v.y) > 0.9:
					v.y = -v.y * 0.28
					v.x *= 0.55
					v.z *= 0.55
					d.spin = float(d.spin) * 0.55
				else:
					v = Vector3.ZERO
					d.spin = 0.0
					d.settled = true
			d.vel = v
			d.pos = p
			d.angle = ang
			node.global_transform = Transform3D(Basis(d.axis, ang) * (d.base_basis as Basis), p)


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
## y_m >= 0 overrides the impact height (the pointer sits on that spot of the wall).
func hit_wall(pos: Vector2, nrm: Vector2, y_m := -1.0, big := 1.0, normal3 := Vector3.ZERO) -> void:
	fx.hole(pos, nrm, big, y_m, 0.193, normal3)


func hit_thing(pos: Vector2, nrm: Vector2, y_m := -1.0, mat := "", normal3 := Vector3.ZERO) -> void:
	if mat in ["wood", "metal", "concrete", "brick", "sand"]:
		fx.hole(pos, nrm, 0.78 if mat in ["wood", "metal"] else 0.62, y_m, 0.06, normal3)


## A bullet stopped on the ground the pointer was on: a real scorched crater, not just a dot.
func hit_ground(raw_pos: Vector2, big := 1.0) -> void:
	fx.crater(raw_pos, big)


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
	_update_camera(dt)
	beams.clear()
	gear_t -= dt
	if gear_t <= 0.0 and not actors.is_empty():      # a vest or a pack put on or taken off
		gear_t = 0.4
		var e: Dictionary = actors[0]
		if e.rig is Rig3D and not e.rig.dead:
			e.rig.wear(_wear(raid.player))
	_globals(dt)
	_sync_actors(dt)
	_update_training(dt)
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
	overlay.queue_redraw()
	ms = (Time.get_ticks_usec() - t0) / 1000.0
