class_name Raid
extends Node2D
## Builds and runs one raid: map, actors, vision, lighting, extraction.

const C := MapData.CELL
const RAYS := 360
const MAX_DIST := 430.0

var map: MapData
var player: Player
var camera: Camera2D
var fx: Fx
var bullets: Bullets
var decals: Decals
var world: Node2D
var hud: Control
var transport: Node
var ui_layer: CanvasLayer
var post_rect: ColorRect
var post_mat: ShaderMaterial
var canvas_mod: CanvasModulate
var astar: AStarGrid2D
var enemies: Array = []          # every AI actor (raiders, hounds, friendly wardens)
var events: WorldEvents
var markers: Array = []          # map markers {pos, label, col, kind}
var rain_snd: AudioStreamPlayer
var shore_snd: AudioStreamPlayer2D
var rain_gain := 0.0
var boxes: Array = []
var extracts: Array = []
var flicker_lights: Array = []
var rays := PackedFloat32Array()
var ray_n := PackedFloat32Array()        # the same / MAX_DIST: what the texture holds
var ray_to := PackedVector2Array()
var ray_q := PhysicsRayQueryParameters2D.new()
var ray_half := 0
var ray_rest := 0        # frames he has not moved
var ray_img: Image
var ray_tex: ImageTexture
var cone_half := deg_to_rad(50.0)
var cone_range := 330.0
var near_r := 52.0
var raid_time := 0.0
var time_limit := 30.0 * 60.0
var extract_progress := 0.0
var extract_need := 6.0
var current_extract := {}
var extract_warned := false    # "you can't leave here" toast shown for the current visit
var state := "play"
var state_t := 0.0
const Fieldwork := preload("res://scripts/world/fieldwork.gd")
var fieldwork := Fieldwork.new()
var initial_step := ""
var kills := 0
var shots := 0          # fired by the player in this raid
var kill_log: Array = []
var rng := RandomNumberGenerator.new()
var ui_open := false
var loot_ui: Control = null
var fog_enabled := true
var noise_img: Image
var smoke_t := 0.0
var damage_flash := 0.0
var start_value := 0
var mode := "raid"  # "raid" or "hub"
var grenades: Grenades
var crows: Crows
var tod_start := ""        # a dusk raid slowly turns into night (8 -> 20 min)
var night_k := 0.0
var lantern: PointLight2D
var light_base: Array = []  # [PointLight2D, dusk energy]
var hint_t := 2.0
var stinger_ms := -100000   # last "you've been spotted" stinger (Raider._enter_combat)
var indoor_t := 0.0
var indoor_k := 0.0
var lab_k := 0.0        # inside the institute with the power on: its hum
var footprints: Array = []   # [pos, angle, born_ms]: boot prints in the mud while it rains (View3D)
var bush_grid := {}   # cell -> bush position (rustling when walked through)
var death_cause := ""
var xp_raid := 0
var title_mode := false   # camp shown behind the title menu: no player, no HUD, slow camera pan
var title_t := 0.0
var aid_notice := ""
static var must_pois: Array = []   # forest POIs that have to be on the next map (story, tests)
var power_lights: Array = []       # lamps that hang on the town's mains
var door_bodies := {}              # id -> StaticBody2D (locked doors, RaidOps opens them)
var cover_boxes: Array = []        # 3D opaque parts of open-frame props (board panel/roof/posts); gaps stay open to shots
var camp_gate := Rect2()
var ops: RaidOps = null            # doors, devices, power
var story: RaidStory = null        # what the main line needs on this map
var interacts: Array = []  # {kind, pos, label}
var npcs: Array = []
var training_targets: Array = []   # hub straw dummies: 1 melee + 3 range targets
const TrainingTargetScript := preload("res://scripts/entities/training_target.gd")
const HUB_TRAINING := [
	{"kind": "melee", "pos": Vector2(296, 252), "yaw": 1.16},
	{"kind": "range", "pos": Vector2(136, 232), "yaw": PI * 0.5},
	{"kind": "range", "pos": Vector2(136, 252), "yaw": PI * 0.5},
	{"kind": "range", "pos": Vector2(136, 272), "yaw": PI * 0.5},
]
# The shooting range is the old wood yard between the warehouse and the institute.
# Test weapons come from the table inside it and are taken back as soon as the player steps out.
const RANGE_ZONE := Rect2(112, 208, 152, 80)
const RANGE_TABLE_POS := Vector2(248, 264)
const RANGE_TABLE_INTERACT := Vector2(234, 264)
var range_test_weapon := ""
var range_test_slot := -1
var noise_mul := 1.0
var enemy_sight := 360.0
var rain: Rain = null
var view3d: View3D = null
static var use_3d := true
var ground_poly: Polygon2D
const TOD := {
	"morning": {"mod": Color(0.92, 0.91, 0.9), "cone": 380.0, "near": 64.0, "lights": 0.35, "amb": "amb_forest", "fog": 0.48},
	"dusk": {"mod": Color(0.84, 0.74, 0.7), "cone": 330.0, "near": 56.0, "lights": 1.0, "amb": "amb_forest", "fog": 0.62},
	"night": {"mod": Color(0.33, 0.37, 0.54), "cone": 230.0, "near": 46.0, "lights": 1.5, "amb": "amb_night", "fog": 0.74},
}


func is_hub() -> bool:
	return mode == "hub" or mode == "outskirts"


func is_outskirts() -> bool:
	return mode == "outskirts"


func _ready() -> void:
	Sfx.occluder = self
	process_priority = 10
	if Game.stash == null:
		Game.new_game()
	Game.xp_gained.connect(_on_xp_gained)
	var seed_ := Game.raid_seed if Game.raid_seed != 0 else randi()
	rng.seed = seed_
	if is_hub():
		if is_outskirts():
			map = MapGen.new().generate_outskirts()
		else:
			map = LevelLoad.read("camp") if not ModelLib.off and LevelLoad.has("camp") else MapGen.new().generate_hub()
		if not map.starts.is_empty():
			map.player_spawn = map.starts[0]
		fog_enabled = false
		interacts = map.interacts
		if mode == "hub":
			_prepare_camp_gate()
	else:
		var reg: Dictionary = Regions.info(Game.raid_region)
		initial_step = Game.route_key(Game.raid_region)
		map = Regions.generate(Game.raid_region, seed_, must_pois if not must_pois.is_empty() else Story.must())
		Game.supply_entry = false
		preload("res://scripts/world/reservoir.gd").prepare(map)
		RaidStory.prepare(map, rng)
		interacts = map.interacts
		time_limit = 60.0 * float(reg.minutes)
	if map.level == null:            # (a level has its lamps)
		LampPlan.plan(map, seed_, is_hub())
	_build_ground()
	decals = Decals.new()
	add_child(decals)
	_scatter_decals()
	world = Node2D.new()
	world.y_sort_enabled = true
	add_child(world)
	if mode == "hub" and not title_mode:
		_build_training_range()
	_build_walls()
	_build_props()
	_build_containers()
	fx = Fx.new()
	fx.decals = decals
	add_child(fx)
	bullets = Bullets.new()
	bullets.fx = fx
	bullets.raid = self
	add_child(bullets)
	grenades = Grenades.new()
	grenades.raid = self
	add_child(grenades)
	crows = Crows.new()
	crows.raid = self
	add_child(crows)
	canvas_mod = CanvasModulate.new()
	canvas_mod.color = Color(0.74, 0.76, 0.88)
	add_child(canvas_mod)
	_build_lights()
	_build_astar()
	ops = RaidOps.new()
	ops.setup(self)
	add_child(ops)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = -24
	camera.limit_right = int(map.px_size().x)
	camera.limit_bottom = int(map.px_size().y)
	add_child(camera)
	camera.make_current()
	_spawn_player()
	if is_hub():
		_spawn_npcs()
	else:
		_spawn_enemies()
		crows.spawn(seed_)
	_build_post()
	_build_hud()
	rays.resize(RAYS)
	ray_img = Image.create(RAYS, 1, false, Image.FORMAT_RF)
	ray_tex = ImageTexture.create_from_image(ray_img)
	post_mat.set_shader_parameter("rays", ray_tex)
	Game.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if title_mode else Input.MOUSE_MODE_CONFINED_HIDDEN)
	start_value = _carried_value()
	_apply_weather()
	if use_3d and OS.get_environment("GREYPINE_NO3D") == "":
		_build_view3d()
		if view3d:
			if camp_gate.has_area():
				preload("res://scripts/view3d/transport.gd").checkpoint(view3d, camp_gate)
			for it in interacts:
				if it.get("id") == "post_radio":
					view3d.spot_model("finder", it.pos)
	if not title_mode and (is_hub() or map.region == "forest"):
		transport = preload("res://scripts/world/transport.gd").new()
		add_child(transport)
		transport.setup(self)
	if title_mode:
		player.input_enabled = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.modulate.a = 0.0
		hud.visible = false
		hud.process_mode = Node.PROCESS_MODE_DISABLED
		ui_open = true


# ================================================================== build
func _build_ground() -> void:
	var img := Image.create_from_data(map.cw * 2, map.ch * 2, false, Image.FORMAT_R8, map.ground_ids())
	var ttex := ImageTexture.create_from_image(img)
	var fn := FastNoiseLite.new()
	fn.seed = 7
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	noise_img = fn.get_seamless_image(256, 256)
	var ntex := ImageTexture.create_from_image(noise_img)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	mat.set_shader_parameter("terrain", ttex)
	mat.set_shader_parameter("noise_tex", ntex)
	mat.set_shader_parameter("map_px", map.px_size())
	var poly := Polygon2D.new()
	var s := map.px_size()
	poly.polygon = PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)])
	poly.material = mat
	poly.z_index = -10
	add_child(poly)
	ground_poly = poly


func _scatter_decals() -> void:
	var s := map.px_size()
	var n := int(s.x * s.y / 700.0)
	for i in n:
		var p := Vector2(rng.randf_range(0, s.x), rng.randf_range(0, s.y))
		var t := map.t_at_px(p)
		if t == MapData.T.GRASS:
			decals.add_tex("tuft_%d" % (rng.randi() % 6), p, 0.0, Color.WHITE, false)
		elif t == MapData.T.DIRT and rng.randf() < 0.5:
			decals.add_tex("pebble_%d" % (rng.randi() % 3), p, 0.0, Color.WHITE, false)
		elif t == MapData.T.SNOW and rng.randf() < 0.14 and map.inside_at(map.cell_of(p)) == 0:
			# blades of dead grass that stick out of the snow
			decals.add_tex("tuft_%d" % (rng.randi() % 6), p, 0.0, Color(1.15, 0.95, 0.75), false)
	# radiation: yellowed, sickly grass
	for z in map.rad_zones:
		for k in int(z.r * z.r / 160.0):
			var q: Vector2 = z.pos + Vector2.from_angle(rng.randf() * TAU) * z.r * sqrt(rng.randf())
			if map.t_at_px(q) == MapData.T.GRASS:
				decals.add_tex("tuft_%d" % (rng.randi() % 6), q, 0.0, Color(1.5, 1.35, 0.45), false)
			elif rng.randf() < 0.3:
				decals.add_px(q, Color(0.55, 0.62, 0.2, 0.55), 2)
	for pr in map.props:
		if pr.kind == "rubble":
			for k in 3:
				decals.add_tex("pebble_%d" % (rng.randi() % 3), pr.pos + Vector2(rng.randf_range(-6, 6), rng.randf_range(-4, 4)), 0.0, Color(1.15, 1.15, 1.15), false)


func _static_body(layer: int) -> StaticBody2D:
	var sb := StaticBody2D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	return sb


## The baked camp and the fallback generator share a south-facing gap.
## Use the actual wall ends for the barrier, navigation and interaction.
func _prepare_camp_gate() -> void:
	for it in interacts:
		if it.kind != "deploy":
			continue
		var c := map.cell_of(it.pos)
		var left := c.x
		var right := c.x
		while left > 0 and map.wall_at(Vector2i(left - 1, c.y)) < 0:
			left -= 1
		while right < map.cw and map.wall_at(Vector2i(right, c.y)) < 0:
			right += 1
		if left == 0 or right == map.cw or left >= right:
			push_warning("Camp exit needs a gap between two walls")
			return
		for x in range(left, right):
			map.set_solid(Vector2i(x, c.y))
		camp_gate = Rect2(left * C, (c.y + 0.5) * C - 2, (right - left) * C, 4)
		it.pos = camp_gate.get_center() + Vector2.UP * C
		it.label = "营地大门 · 选择去向"
		return


func _build_walls() -> void:
	var atlas := Game.tex("walls")
	var walls_body := _static_body(Actor.LAYER_SOLID | Actor.LAYER_BULLET | Actor.LAYER_VISION)
	add_child(walls_body)
	# windows and fences stop people, not bullets or eyes
	var open_body := _static_body(Actor.LAYER_SOLID)
	open_body.set_meta("transparent", true)      # windows, fences, gates, water: see-through, never a bullet surface
	add_child(open_body)
	if is_hub():
		# The navigation border does not provide physics for walkers or bikes.
		var extent := Vector2(map.px_size())
		for side in [0.0, 1.0]:
			_rect_collider(open_body, Vector2(extent.x * side, extent.y * 0.5), Vector2(C * 2, extent.y))
			_rect_collider(open_body, Vector2(extent.x * 0.5, extent.y * side), Vector2(extent.x, C * 2))
		if camp_gate.has_area():
			_rect_collider(open_body, camp_gate.get_center(), camp_gate.size, "metal")
			var rail := Node2D.new()
			rail.position = camp_gate.get_center()
			world.add_child(rail)
			rail.draw.connect(func():
				var w := camp_gate.size.x
				rail.draw_rect(Rect2(-w / 2, -15, w, 5), Color("debc7d"))
				for i in int(w / 8):
					var x := -w / 2 + i * 8
					rail.draw_line(Vector2(x, -10), Vector2(x + 4, -15), Color("954831"), 3.0))
	else:
		# The navigation border does not provide physics for walkers or bikes:
		# ring every raid map with a solid edge so neither the player nor AI can walk out into the void.
		# It is an invisible boundary, not a wall: keep it off the bullet layer so shots and the
		# crosshair are not stopped in mid-air at the undeveloped edge of the map.
		var extent := Vector2(map.px_size())
		_rect_collider(open_body, Vector2(-C, extent.y * 0.5), Vector2(C * 2, extent.y + C * 4), "none")
		_rect_collider(open_body, Vector2(extent.x + C, extent.y * 0.5), Vector2(C * 2, extent.y + C * 4), "none")
		_rect_collider(open_body, Vector2(extent.x * 0.5, -C), Vector2(extent.x + C * 4, C * 2), "none")
		_rect_collider(open_body, Vector2(extent.x * 0.5, extent.y + C), Vector2(extent.x + C * 4, C * 2), "none")
	# Solid navigation flags alone do not stop a CharacterBody2D from walking over a lake.
	if map.places.has("boathouse"):
		for y in map.ch:
			var start := -1
			for x in map.cw + 1:
				if map.get_t(x * 2, y * 2) == MapData.T.WATER and map.is_solid(Vector2i(x, y)):
					if start == -1:
						start = x
				elif start != -1:
					_rect_collider(open_body, Vector2((start + x) * C * 0.5, (y + 0.5) * C), Vector2((x - start) * C, C))
					start = -1
	for c in map.windows:
		_rect_collider(open_body, map.cell_center(c), Vector2(C, C))
	for fe in map.fences:
		var fa: Vector2 = map.cell_center(fe.cells[0])
		var fb: Vector2 = map.cell_center(fe.cells[-1])
		_rect_collider(open_body, (fa + fb) * 0.5, (fb - fa).abs() + Vector2(5, 5))
	for d in map.doors:
		var db := _static_body(Actor.LAYER_SOLID | Actor.LAYER_BULLET | Actor.LAYER_VISION)
		add_child(db)
		for c in d.cells:
			_rect_collider(db, map.cell_center(c), Vector2(C, C), "metal", 2.2)
		door_bodies[d.id] = db
	var wall_shadow := Node2D.new()
	wall_shadow.z_index = -8
	add_child(wall_shadow)
	var shadow_rects: Array = []
	for cy in map.ch:
		var cells: Array = []
		var run_start := -1
		for cx in map.cw + 1:
			var w := map.wall_at(Vector2i(cx, cy)) >= 0 and not map.windows.has(Vector2i(cx, cy)) if cx < map.cw else false
			if w:
				cells.append(cx)
				if run_start < 0:
					run_start = cx
			elif run_start >= 0:
				var cs := CollisionShape2D.new()
				var rs := RectangleShape2D.new()
				rs.size = Vector2((cx - run_start) * C, C)
				cs.shape = rs
				cs.position = Vector2(run_start * C + rs.size.x * 0.5, cy * C + C * 0.5)
				walls_body.add_child(cs)
				if map.wall_at(Vector2i(run_start, cy + 1)) < 0 or true:
					shadow_rects.append(Rect2(run_start * C + 3, cy * C + C, (cx - run_start) * C, 5))
				run_start = -1
		if cells.is_empty():
			continue
		var wr := WallRow.new()
		wr.map = map
		wr.row = cy
		wr.cells = cells
		wr.atlas = atlas
		wr.position = Vector2(0, (cy + 1) * C)
		world.add_child(wr)
	wall_shadow.draw.connect(func():
		for r in shadow_rects:
			wall_shadow.draw_rect(r, Color(0, 0, 0, 0.28)))
	wall_shadow.queue_redraw()


func _add_prop(tex_name: String, pos: Vector2) -> Prop:
	var p := Prop.new()
	p.setup(tex_name)
	p.position = pos.round()
	p.raid = self
	world.add_child(p)
	return p


## Hub training ground: the shooting range sits in the open wood yard shown by the
## user (between the warehouse and the institute). Three live straw targets stand
## along its west side, the weapon table is at the south-east corner, and the old
## objects of the south range plus the melee dummy are cleared out of the way.
func _build_training_range() -> void:
	# 1. move the old south-range scenery and the yard clutter out of the new range.
	var stage := {Vector2(104, 408): Vector2(400, 376), Vector2(216, 432): Vector2(424, 384),
		Vector2(232, 424): Vector2(440, 384), Vector2(312, 424): Vector2(408, 408),
		Vector2(152, 264): Vector2(296, 264), Vector2(136, 216): Vector2(296, 232)}
	for pr in map.props:
		var pp: Vector2 = pr.get("pos", Vector2.ZERO)
		if pr.get("kind", "") == "model" and str(pr.get("m", "")) == "dummy":
			map.set_solid(map.cell_of(pp), false)
			continue
		for old_pos in stage:
			if pp.distance_to(old_pos) < 3.0 and _prop_is_range_clutter(pr, old_pos):
				_move_prop(pr, stage[old_pos])
				break
	var keep: Array = []
	for pr in map.props:
		if pr.kind == "model" and str(pr.get("m", "")) == "dummy":
			continue
		keep.append(pr)
	map.props = keep
	training_targets.clear()
	# 2. weapon table at the south-east corner (2x1 footprint)
	var tc := map.cell_of(RANGE_TABLE_POS)
	for dx in 2:
		map.set_solid(Vector2i(tc.x + dx, tc.y), true)
	map.props.append({"kind": "model", "m": "camptable", "pos": RANGE_TABLE_POS.round(), "rot": 0, "size": Vector2i(2, 1)})
	interacts.append({"kind": "range_table", "pos": RANGE_TABLE_INTERACT, "label": "靶场武器台"})
	# a warm work-light over the range so the straw targets read in the dusk
	map.lights.append({"pos": Vector2(200, 244), "color": Color(1.0, 0.76, 0.46), "energy": 0.95, "radius": 125.0, "flicker": true, "h": 1.5})
	for it in HUB_TRAINING:
		var pos: Vector2 = it.pos
		var t = TrainingTargetScript.new()
		t.setup_target(self, str(it.kind), float(it.yaw))
		t.position = pos.round()
		world.add_child(t)
		training_targets.append(t)


func _prop_is_range_clutter(pr: Dictionary, old_pos: Vector2) -> bool:
	if pr.get("kind", "") == "hay":
		return true
	if pr.get("kind", "") == "model" and str(pr.get("m", "")) in ["sandbag", "ammobox", "firebarrel", "stump", "jerry"]:
		return true
	return false


## Move a map prop to a new centre, keeping its old cells walkable and blocking its
## new footprint (models only: hay is flat scenery without a solid cell).
func _move_prop(pr: Dictionary, new_center: Vector2) -> void:
	if pr.get("kind", "") == "model":
		var sz: Vector2i = pr.get("size", Vector2i(1, 1))
		var old_tl := Vector2i(floori((pr.pos.x - sz.x * 0.5 * C) / C), floori((pr.pos.y - sz.y * 0.5 * C) / C))
		for dy in sz.y:
			for dx in sz.x:
				map.set_solid(Vector2i(old_tl.x + dx, old_tl.y + dy), false)
		pr["pos"] = new_center.round()
		var new_tl := Vector2i(floori((pr.pos.x - sz.x * 0.5 * C) / C), floori((pr.pos.y - sz.y * 0.5 * C) / C))
		for dy in sz.y:
			for dx in sz.x:
				map.set_solid(Vector2i(new_tl.x + dx, new_tl.y + dy), true)
	else:
		pr["pos"] = new_center.round()


## Record a model's real 3D cover parts in map space for bullets and crosshair picking.
func _add_cover_boxes(pr: Dictionary) -> void:
	var yaw := float(pr.get("yaw", int(pr.get("rot", 0)) * PI * 0.5))
	var cs := cos(yaw)
	var sn := sin(yaw)
	var origin: Vector2 = pr.pos
	for bx: Dictionary in Models3D.COVER_BOXES[str(pr.m)]:
		var lc: Vector3 = bx.c
		var ls: Vector3 = bx.s
		cover_boxes.append({
			"center": origin + Vector2(lc.x * cs + lc.z * sn, -lc.x * sn + lc.z * cs) * C,
			"half": Vector2(ls.x, ls.z) * C * 0.5,
			"yaw": yaw,
			"bottom": lc.y - ls.y * 0.5,
			"top": lc.y + ls.y * 0.5,
			"mat": str(bx.get("mat", "wood")),
		})


func _build_props() -> void:
	var trunks := _static_body(Actor.LAYER_SOLID | Actor.LAYER_BULLET)
	add_child(trunks)
	# tall props (boxcars) also block sight
	var tall := _static_body(Actor.LAYER_SOLID | Actor.LAYER_BULLET | Actor.LAYER_VISION)
	add_child(tall)
	var low := _static_body(Actor.LAYER_SOLID)       # furniture one shoots over
	add_child(low)
	var cloth := _static_body(Actor.LAYER_SOLID | Actor.LAYER_VISION)
	cloth.set_meta("transparent", true)          # tents, bivouacs, screens: open frames, bullets fly through
	add_child(cloth)
	for pr in map.props:
		if pr.get("outside", false):
			continue
		match pr.kind:
			"model":
				var inf: Array = Models3D.INFO[pr.m]
				if int(inf[2]) == 0:
					continue
				if Models3D.COVER_BOXES.has(str(pr.m)):
					# Open-frame prop with real holes under/over its parts (notice board): walkers still
					# collide with the whole footprint, but shots and the crosshair use the actual 3D parts.
					_rect_collider(low, pr.pos, Vector2(pr.size) * C - Vector2(3, 3))
					_add_cover_boxes(pr)
					continue
				var tier := int(inf[2])
				var bd: StaticBody2D = [null, low, trunks, tall, cloth][tier]
				var top := 2.6 if tier == 3 else 1.6
				var transparent := tier == 4 or str(pr.m) == "laundry"   # open shelter / clothesline: see-through
				if inf.size() > 4:      # a pole: much thinner than its cell
					var pcs := CollisionShape2D.new()
					var pc := CircleShape2D.new()
					pc.radius = float(inf[4])
					pcs.shape = pc
					pcs.set_meta("mat", inf[3])
					pcs.set_meta("top", 2.6)
					pcs.position = pr.pos
					if transparent:
						pcs.set_meta("transparent", true)
					bd.add_child(pcs)
				else:
					_rect_collider(bd, pr.pos, Vector2(pr.size) * C - Vector2(3, 3), inf[3], top, transparent)
			"person":
				if float(pr.h) < 1.0:
					var ps := CollisionShape2D.new()
					var pc2 := CircleShape2D.new()
					pc2.radius = 4.5
					ps.shape = pc2
					ps.position = pr.pos
					low.add_child(ps)
			"baretree":
				var bcs := CollisionShape2D.new()
				var bc := CircleShape2D.new()
				bc.radius = 4.0
				bcs.shape = bc
				bcs.set_meta("mat", "wood")
				bcs.set_meta("top", 3.0)
				bcs.position = pr.pos
				trunks.add_child(bcs)
			"tree":
				var p := _add_prop("pine_%d_%d" % [pr.size, pr["var"]], pr.pos)
				var r: float = Game.meta("pine_%d_%d" % [pr.size, pr["var"]]).get("radius", 24)
				p.fade = true
				p.fade_rect = Rect2(-r, -r * 1.6, r * 2, r * 1.8)
				p.sway = 0.02
				var cs := CollisionShape2D.new()
				var c := CircleShape2D.new()
				c.radius = 4.0 + pr.size
				cs.shape = c
				cs.set_meta("mat", "wood")
				cs.set_meta("top", 4.0)
				cs.position = pr.pos
				trunks.add_child(cs)
			"bush":
				_add_prop("bush_%d" % pr["var"], pr.pos)
				bush_grid[map.cell_of(pr.pos)] = pr.pos
			"barrel":
				_add_prop(pr.sprite, pr.pos)
				_rect_collider(trunks, pr.pos + Vector2(0, -3), Vector2(16, 10), "metal", 1.0)
			"static":
				_add_prop(pr.sprite, pr.pos)
				_rect_collider(trunks, pr.pos + Vector2(0, -2), pr.col, {"sandbags": "sand", "logpile": "wood"}.get(str(pr.sprite), "metal"), 1.2)
			"crate_static":
				_add_prop("crate", pr.pos + Vector2(0, 6))
				_rect_collider(trunks, pr.pos, Vector2(20, 12), "wood", 0.8)
			"hay":
				_rect_collider(trunks, pr.pos, Vector2(14, 12), "wood", 0.8)
				_add_prop("logpile", pr.pos).scale = Vector2(0.4, 0.8)
			"tractor":
				_rect_collider(trunks, pr.pos, Vector2(44, 16), "metal", 1.8)
				_add_prop("car_wreck", pr.pos)
			"deadtree":
				_rect_collider(trunks, pr.pos, Vector2(6, 6), "wood", 2.6)
			"post":            # lamps (LampPlan)
				var lcs := CollisionShape2D.new()
				var lc := CircleShape2D.new()
				lc.radius = pr.r
				lcs.shape = lc
				lcs.set_meta("mat", "wood" if pr.r < 4.5 else "metal")
				lcs.set_meta("top", 2.6)
				lcs.position = pr.pos
				trunks.add_child(lcs)
			"mast":
				_rect_collider(trunks, pr.pos, Vector2(28, 28), "metal", 3.2)
				_add_prop("barrel_rust", pr.pos)
			"relaybox":
				_rect_collider(trunks, pr.pos, Vector2(14, 10), "metal", 1.2)
			"watertower":
				_rect_collider(trunks, pr.pos, Vector2(28, 28), "metal", 4.0)
			"boxcar":
				_rect_collider(tall, pr.pos, Vector2(float(pr.len) * C, 30), "metal", 2.8)
			"facility":
				var fr: Rect2i = pr.rect
				# An unbuilt plot is an open site: its footprint still keeps walkers out, but bullets and the
				# crosshair pass over it. Only a finished building stands in the way of a shot.
				var built := Base.level(pr.fac) > 0
				var fb := _static_body(Actor.LAYER_SOLID | (Actor.LAYER_BULLET if built else 0))
				add_child(fb)
				pr["body"] = fb
				_rect_collider(fb, (Vector2(fr.position) + Vector2(fr.size) * 0.5) * C, Vector2(fr.size) * C, "concrete", 2.6)
				_fac_sound(pr)
				# flat 2D stand-in (the 3D view builds real models)
				var fn := Node2D.new()
				fn.z_index = -1
				var fid: String = pr.fac
				fn.draw.connect(func():
					var rr := Rect2(Vector2(fr.position) * C, Vector2(fr.size) * C)
					var lvl := Base.level(fid)
					fn.draw_rect(rr, Color(0.36, 0.28, 0.2, 0.9) if lvl > 0 else Color(0.3, 0.26, 0.18, 0.35))
					fn.draw_rect(rr, Color(0.7, 0.6, 0.4), false, 1.0)
					fn.draw_string(Game.font, rr.position + Vector2(3, 12), Base.FAC[fid].name.left(2), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.86, 0.7)))
				add_child(fn)
				pr["node2d"] = fn
			"campfire":
				_add_prop("campfire", pr.pos)
				var snd := AudioStreamPlayer2D.new()
				var fs := Sfx.stream("fire_loop")
				if fs is AudioStreamWAV:
					fs.loop_mode = AudioStreamWAV.LOOP_FORWARD
					fs.loop_end = int(fs.get_length() * fs.mix_rate)
				snd.bus = "Amb"
				snd.stream = fs
				snd.max_distance = 280.0
				snd.volume_db = -4.0
				snd.autoplay = true
				snd.position = pr.pos
				add_child(snd)
				var fl := AnimatedSprite2D.new()
				var sf := SpriteFrames.new()
				var t := Game.tex("flame")
				for i in 4:
					var at := AtlasTexture.new()
					at.atlas = t
					at.region = Rect2(i * 20, 0, 20, 24)
					sf.add_frame("default", at)
				sf.set_animation_speed("default", 10)
				fl.sprite_frames = sf
				fl.play()
				fl.offset = Vector2(0, -12)
				fl.position = pr.pos + Vector2(0, 1)
				fl.modulate = Color(1.8, 1.6, 1.3)
				fl.z_index = 1
				world.add_child(fl)
				_rect_collider(trunks, pr.pos, Vector2(18, 10), "wood", 0.5)
			"log":
				var lg := Node2D.new()
				lg.position = pr.pos
				var rot: float = pr.rot
				lg.draw.connect(func():
					var d := Vector2.from_angle(rot) * 9.0
					lg.draw_line(-d, d, Color(0.06, 0.06, 0.06), 7.0)
					lg.draw_line(-d, d, Color8(86, 60, 38), 5.0)
					lg.draw_line(-d + Vector2(0, -1), d + Vector2(0, -1), Color8(110, 78, 48), 1.0))
				world.add_child(lg)


## mat: what a bullet hitting it looks / sounds like ("metal", "wood", "sand"; "" = walls lookup).
## top: how tall the shape stands (m), used when the crosshair picks the thing under the cursor.
func _rect_collider(body: StaticBody2D, center: Vector2, size: Vector2, mat := "", top := -1.0, transparent := false) -> CollisionShape2D:
	var cs := CollisionShape2D.new()
	if mat != "":
		cs.set_meta("mat", mat)
	if top > 0.0:
		cs.set_meta("top", top)
	if transparent:
		cs.set_meta("transparent", true)
	var rs := RectangleShape2D.new()
	rs.size = size
	cs.shape = rs
	cs.position = center
	body.add_child(cs)
	return cs


func _build_containers() -> void:
	var cbody := _static_body(Actor.LAYER_SOLID | Actor.LAYER_BULLET)
	add_child(cbody)
	var titles := {"crate": "木箱", "medbox": "医疗箱", "cabinet": "柜子", "weapons": "武器箱", "raider": "补给箱",
		"safe": "保险柜", "car": "汽车残骸", "tech": "器材箱", "radstash": "铅封箱", "freight": "货箱",
		"shop": "货箱", "garage": "工具箱", "tower": "研究所物资箱"}
	var model_titles := {"fridge": "冰箱", "cabinet": "柜子", "wardrobe": "衣柜", "filecab": "文件柜", "medcab": "药柜", "locker": "储物柜",
		"toolrack": "工作台", "shelf": "货架", "shopshelf": "货架", "safe3": "保险柜", "labcab": "样本柜", "leadbox": "铅封箱",
		"bookshelf": "书架", "bus": "公交车", "pcar": "警车"}
	for c in map.containers:
		var title: String = model_titles.get(c.get("model", ""), titles.get(c.kind, "箱子"))
		var inv := Inventory.new(5, 4, title)
		for l in c.loot:
			inv.add(l.id, l.n, l.get("data", {}))
		if randf() < Skills.extra_loot_chance():
			for l in Items.roll_loot(c.kind, 1, rng):
				inv.add(l.id, l.n, l.get("data", {}))
		var b := LootBox.new()
		b.setup(c.sprite, c.kind, inv)
		b.title = inv.title
		b.key_id = c.get("key", "")
		b.position = c.pos.round() + Vector2(0, 6)
		if c.has("look"):
			b.set_meta("look", c.look)
		if c.has("model"):
			for pr in map.props:
				if pr.kind == "model" and pr.pos == c.pos:
					b.foot = Vector2(pr.size) * C
		world.add_child(b)
		boxes.append(b)
		if c.sprite != "":
			_rect_collider(cbody, c.pos + Vector2(0, 0), Vector2(20, 12) if c.sprite == "crate" else Vector2(12, 8),
				"wood" if c.sprite == "crate" else "metal")
	for e in map.extracts:
		var p := _add_prop("flare", e.pos)
		var ex := {"pos": e.pos, "name": e.name, "r": 44.0}
		for k in ["need", "cost", "key"]:
			if e.has(k):
				ex[k] = e[k]
		extracts.append(ex)


func _light_tex() -> Texture2D:
	return fx.light_tex


## Dusk raids get dark between minute 8 and 20: shorter sight (for everyone), stronger lamps, head lamp,
## night ambience, a darker 3D sun / ambient (View3D.set_night).
func _update_nightfall() -> void:
	var k := smoothstep(480.0, 1200.0, raid_time)
	if absf(k - night_k) < 0.004 and k < 1.0:
		return
	if k == night_k:
		return
	var was := night_k
	night_k = k
	var dusk: Dictionary = TOD["dusk"]
	var night: Dictionary = TOD["night"]
	cone_range = lerpf(dusk.cone, night.cone, k) * Skills.sight_mul() * (0.9 if rain_on() else 1.0) * (0.62 if Game.raid_fog else 1.0)
	near_r = lerpf(dusk.near, night.near, k) * (0.9 if Game.raid_fog else 1.0)
	enemy_sight = cone_range + 30.0
	var lm := lerpf(1.0, night.lights / dusk.lights, k)
	for lb in light_base:
		if lb[0] is PointLight2D and is_instance_valid(lb[0]):
			lb[0].energy = lb[1] * lm
		elif lb[0] is Array:
			lb[0][1] = lb[1] * lm
	if lantern:
		lantern.energy = 0.55 * smoothstep(0.35, 1.0, k)
	canvas_mod.color = (dusk.mod as Color).lerp(night.mod, k) * (Color(0.84, 0.88, 0.98) if rain_on() else Color.WHITE)
	if view3d:
		view3d.set_night(k)
	else:
		post_mat.set_shader_parameter("fog_amount", lerpf(dusk.fog, night.fog, k))
	if was < 0.55 and k >= 0.55:
		Game.raid_tod = "night"
		if not map.snowy():
			Sfx.ambience("amb_night", -10.0)
		if events:
			events._say("天黑了。看得更近了——敌人也一样。", Color8(150, 170, 220))


## Bush within ~11 px of p (Vector2.INF if none).
func bush_near(p: Vector2) -> Vector2:
	var c: Vector2i = map.cell_of(p)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var b: Variant = bush_grid.get(c + Vector2i(dx, dy))
			if b != null and (b as Vector2).distance_to(p) < 11.0:
				return b
	return Vector2.INF


## Inside a building: walls within 6 cells in at least 3 of the 4 directions.
func is_indoors(p: Vector2) -> bool:
	var c: Vector2i = map.cell_of(p)
	if map.snowy():
		return map.inside_at(c) > 0
	var n := 0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for i in range(1, 7):
			if map.wall_at(c + d * i) >= 0:
				n += 1
				break
	return n >= 3


func _exit_tree() -> void:
	Sfx.reset_world_fx()
	if Sfx.occluder == self:
		Sfx.occluder = null


## "You've been spotted" stinger: first contact only (nobody else is already fighting the player),
## and not more than once every 30 s. Raider._enter_combat / Hound._aggro.
func spotted_stinger(by: Node) -> void:
	if player == null or player.dead:
		return
	var now := Game.ms()
	if now - stinger_ms < 30000:
		return
	for e in enemies:
		if e == by or not is_instance_valid(e) or e.dead:
			continue
		if e is Raider and (e.state == Raider.S.COMBAT or e.state == Raider.S.COVER) and e.target == player:
			return
		if e is Hound and e.state == Hound.S.CHASE and e.prey == player:
			return
	stinger_ms = now
	Sfx.ui("stinger", -9.0)


## One-time tip (remembered in the save).
func hint(key: String, text: String) -> void:
	if Game.hints.get(key, false) or hud == null or title_mode:
		return
	Game.hints[key] = true
	hud.toast(text, 5.0)


func _check_hints() -> void:
	if player == null or player.dead or ui_open:
		return
	# candidates in priority order; the first one not yet shown is shown, then 6 s of quiet
	# (the old if / elif chain let the grenade tip block every other tip while you carried grenades)
	var cands: Array = []
	if map.region == "forest" and Story.index() == 0 and not Game.quest_ready("m_listen") and not Game.hints.has("beginner"):
		if Game.quest_active("m_listen"):
			cands.append(["forest_story", "按 M 查看地图，金色菱形是主线，蓝色菱形是支线。靠近设备按一次 E，留在旁边等进度条走完。"])
		else:
			cands.append(["forest_free", "建筑附近常有掠夺者。按 M 找绿色撤离点，回营地找林博士接主线。"])
	if player.hp < player.max_hp * 0.45 and not Game.carried_invs().any(func(inv): return inv.count("medkit") > 0):
		cands.push_front(["retreat", "生命垂危，绷带只能止血。按 M 找绿色撤离点，任务物品要活着带回。"])
	if map.region == "forest" and raid_time > 6.0:
		cands.append(["stealth_approach", "黄色问号表示敌人起疑。按住 Ctrl 慢走，绕到树干或墙后避开视线。"])
	if player.grenade_count() > 0:
		cands.append(["grenade", "你带着手雷：按 G 朝准星方向投掷，约 2.6 秒后爆炸。"])
	if night_level() > 0.45:
		cands.append(["torch", "天黑了，掠夺者会打手电：看见光束就绕开，被照到会很快暴露。"])
		cands.append(["flashlight", "按 F 开关手电：开着看得更远，但敌人也会从更远处发现你。"])
	for inv in Game.carried_invs():
		if inv.count("signal_flare") > 0:
			cands.append(["flare", "信号棒：背包里右键点燃，约 50 秒后守林人卡车会开到最近的路上接你。"])
			break
	if raid_time > 20.0:
		for e in extracts:
			if e.has("need"):
				if map.snowy():
					cands.append(["special_extract_town", "镇上有一处特殊撤离点（按 M 看地图）：走私客的雪地车要付钱，铁路隧道要钥匙。"])
				else:
					cands.append(["special_extract", "这片林子有一处特殊撤离点（按 M 看地图）：护林员哨卡要付钱，铁路隧道要钥匙。"])
				break
	for c in cands:
		if not Game.hints.get(c[0], false):
			hint(c[0], c[1])
			hint_t = 6.0
			return


## The player's view range right now: a lit flashlight after dark reaches 30% further.
func player_cone() -> float:
	return cone_range * (1.3 if player != null and player.torch_lit() else 1.0)


## 0 = daylight / dusk, 1 = full night (dusk raids ramp up via night_k).
func night_level() -> float:
	if is_hub() or title_mode:
		return 0.0
	if tod_start == "night":
		return 1.0
	if tod_start == "dusk":
		return night_k
	return 0.0


## A boot print (rain, grass / dirt) near the player; fades out over a minute, at most 300 kept.
## A print in the rain mud: [pos, angle, born_ms, paw]. Only near the player; gone after a minute.
func add_footprint(p: Vector2, dir: Vector2, side: float, paw := false) -> void:
	if player == null or p.distance_squared_to(player.global_position) > 500.0 * 500.0:
		return
	var d := dir.normalized() if dir.length() > 0.01 else Vector2.DOWN
	var now := Game.ms()
	while not footprints.is_empty() and (footprints.size() >= 500 or now - int(footprints[0][2]) > 60000):
		footprints.pop_front()
	footprints.append([p + Vector2(-d.y, d.x) * (1.5 if paw else 3.0) * side + Vector2(0, 2), d.angle(), now, paw])


func rain_on() -> bool:
	return Game.raid_rain and not is_hub()    # the camp never shows rain (view3d), so no wet steps / prints there


func _apply_weather() -> void:
	var tod: String = "dusk" if is_hub() else Game.raid_tod
	var w: Dictionary = TOD[tod]
	var mod: Color = w.mod
	cone_range = w.cone * Skills.sight_mul()
	near_r = w.near
	for fl in flicker_lights:
		fl[1] *= w.lights
	for l in get_children():
		if l is PointLight2D:
			l.energy *= w.lights
	tod_start = tod
	if tod == "night" or (tod == "dusk" and not is_hub()):
		# head lamp: on at night, fades in as a dusk raid gets dark
		var pl := PointLight2D.new()
		pl.texture = fx.light_tex
		pl.color = Color(1.0, 0.92, 0.78)
		pl.energy = 0.55 if tod == "night" else 0.0
		pl.texture_scale = 100.0 / 64.0
		pl.position = Vector2(0, -8)
		player.add_child(pl)
		lantern = pl
	if tod == "dusk" and not is_hub():
		for l in get_children():
			if l is PointLight2D:
				light_base.append([l, l.energy])
		for fl in flicker_lights:
			light_base.append([fl, fl[1]])
	Sfx.ambience("amb_town" if map.snowy() else w.amb, -10.0)
	if Game.raid_fog and not is_hub():
		cone_range *= 0.62
		near_r *= 0.9
		mod = mod * Color(0.95, 0.96, 0.98)
	if Game.raid_rain and not is_hub():
		mod = mod * Color(0.84, 0.88, 0.98)
		cone_range *= 0.9
		noise_mul = 0.7
		_start_rain(false)
	canvas_mod.color = mod
	post_mat.set_shader_parameter("fog_amount", w.fog)
	enemy_sight = cone_range + 30.0


func _build_lights() -> void:
	for l in map.lights:
		var pl := PointLight2D.new()
		pl.texture = fx.light_tex
		pl.color = l.color
		pl.energy = l.energy
		pl.texture_scale = l.radius / 64.0
		pl.position = l.pos
		if l.get("lamp", false):
			pl.set_meta("cone", true)
		add_child(pl)
		if l.get("power", false):
			pl.enabled = Game.flags.get("power", false)
			power_lights.append(pl)
		if l.get("flicker", false):
			flicker_lights.append([pl, l.energy, rng.randf() * 10.0])


func _build_astar() -> void:
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, map.cw, map.ch)
	astar.cell_size = Vector2(C, C)
	astar.offset = Vector2(C * 0.5, C * 0.5)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for cy in map.ch:
		for cx in map.cw:
			if map.is_solid(Vector2i(cx, cy)):
				astar.set_point_solid(Vector2i(cx, cy))
			else:
				open_cell(Vector2i(cx, cy))


var _zone := PackedInt32Array()      # per cell: the piece of the map that hangs together with it (0: solid)
var _link := PackedInt32Array([0])   # pieces that turned out to be one: the lower number
var _detour := {}                    # [cell, piece] -> the nearest cell of that piece


func _piece(c: Vector2i) -> int:
	var k := _zone[c.y * map.cw + c.x]
	while _link[k] != k:
		k = _link[k]
	return k


## The cell can be walked on (at the start, or a door that opens).
func open_cell(c: Vector2i) -> void:
	if _zone.is_empty():
		_zone.resize(map.cw * map.ch)
	astar.set_point_solid(c, false)
	var k := 0
	for d: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]:
		var q := c + d
		if map.in_bounds(q):
			var j := _piece(q)
			if j > 0 and k > 0 and j != k:
				_link[maxi(j, k)] = mini(j, k)
				_detour.clear()
			if j > 0:
				k = j if k == 0 else mini(j, k)
	if k == 0:
		k = _link.size()
		_link.append(k)
	_zone[c.y * map.cw + c.x] = k


## There is no way from piece k to b: the nearest cell to b he can get to, or (-1, -1). (Godot's own search for that goes
## through the whole map, 8 ms each time.)
func _as_near(b: Vector2i, k: int) -> Vector2i:
	var key := [b, k]
	if not _detour.has(key):
		var got := Vector2i(-1, -1)
		var bd := 1e9
		for r in range(1, 41):
			if r >= bd:
				break
			for i in range(-r, r + 1):
				for q: Vector2i in [b + Vector2i(i, -r), b + Vector2i(i, r), b + Vector2i(-r, i), b + Vector2i(r, i)]:
					if map.in_bounds(q) and _piece(q) == k and Vector2(q - b).length() < bd:
						bd = Vector2(q - b).length()
						got = q
		_detour[key] = got
	return _detour[key]


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := map.cell_of(from)
	var b := map.cell_of(to)
	if not map.in_bounds(a) or not map.in_bounds(b):
		return PackedVector2Array()
	if astar.is_point_solid(b):
		b = _nearest_open(b)
	if astar.is_point_solid(a):
		a = _nearest_open(a)
	var k := _piece(a)
	if k > 0 and _piece(b) > 0 and k != _piece(b):
		b = _as_near(b, k)
		if b.x < 0:
			return PackedVector2Array()
	return astar.get_point_path(a, b, true)


func _nearest_open(c: Vector2i) -> Vector2i:
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := c + Vector2i(dx, dy)
				if map.in_bounds(q) and not astar.is_point_solid(q):
					return q
	return c


func _spawn_player() -> void:
	player = Player.new()
	player.setup(self, "player", 0)
	if not is_hub() and Fieldwork.points(map.region) >= 2:
		player.stones = 2
	player.position = map.player_spawn
	world.add_child(player)
	player.max_hp = Skills.max_hp()
	player.hp = min(Game.hp, player.max_hp)
	player.max_stamina = Skills.max_stamina()
	player.stamina = player.max_stamina
	sync_player_from_gear()
	camera.global_position = player.global_position


## Game.gear -> player (after spawn or inventory changes)
func sync_player_from_gear() -> void:
	var ids := [Game.gear_weapon_id(0), Game.gear_weapon_id(1)]
	var cur_id := player.weapon.id if player.weapon else ""
	var cur_mods: Dictionary = player.weapon.def.get("mods", {}) if player.weapon else {}
	player.slots = ids
	player.slot_mods = [Gunsmith.mods_of(Game.gear.w0).duplicate(), Gunsmith.mods_of(Game.gear.w1).duplicate()]
	player.slot_ammo = [int(Game.gear.w0.get("data", {}).get("ammo", 0)), int(Game.gear.w1.get("data", {}).get("ammo", 0))]
	# A range test weapon lives only in the player's hand: keep it while re-syncing
	# (inventory close, repairs, etc.) without ever writing it into Game.gear.
	if range_test_weapon != "" and range_test_slot >= 0 and range_test_slot < 2:
		var def := Items.get_def(range_test_weapon)
		if Items.is_firearm(range_test_weapon):
			ids[range_test_slot] = range_test_weapon
			player.slot_mods[range_test_slot] = {}
			player.slot_ammo[range_test_slot] = int(def.get("mag", 0))
			player.slot_i = range_test_slot
		else:
			range_test_weapon = ""
			range_test_slot = -1
	if ids[player.slot_i] == "":
		player.slot_i = 0 if ids[0] != "" else 1
	var want: String = ids[player.slot_i]
	if want == "":
		player.equip("")
	elif want != cur_id or player.weapon == null or cur_mods != player.slot_mods[player.slot_i]:
		player.equip(want, false, player.slot_mods[player.slot_i])
		player.weapon.ammo = min(player.slot_ammo[player.slot_i], int(player.weapon.def.get("mag", 0)))
	else:
		player.weapon.ammo = player.slot_ammo[player.slot_i]
	var a: Dictionary = Game.gear.armor
	player.armor = {} if a.is_empty() else {"id": a.id, "durability": float(a.data.get("durability", 50))}


## player -> Game.gear (ammo in mags, armor durability)
func sync_gear_from_player() -> void:
	if player.weapon:
		player.slot_ammo[player.slot_i] = player.weapon.ammo
	for i in 2:
		var it: Dictionary = Game.gear["w%d" % i]
		if not it.is_empty():
			if i == range_test_slot and range_test_weapon != "":
				continue      # never leak the test gun's ammo into the real loadout
			it.data["ammo"] = player.slot_ammo[i]
	if not Game.gear.armor.is_empty() and not player.armor.is_empty():
		Game.gear.armor.data["durability"] = player.armor.durability


## Equip a free shooting-range test weapon in the player's current slot. It never
## enters Game.gear; stepping outside RANGE_ZONE takes it back and restores the
## real loadout from Game.gear.
func equip_range_test_weapon(id: String) -> bool:
	if not Items.is_firearm(id):
		return false
	if range_test_weapon != "":
		# clear any previous test gun first so only one slot is ever borrowed
		var saved_slot := range_test_slot
		range_test_weapon = ""
		range_test_slot = -1
		sync_player_from_gear()
		player.slot_i = saved_slot if saved_slot >= 0 else 0
	range_test_slot = player.slot_i
	range_test_weapon = id
	sync_player_from_gear()
	if player.weapon:
		player.weapon.ammo = int(player.weapon.def.get("mag", 0))
		player.weapon.trigger_was_down = false
		player.weapon.cooldown = 0.0
	Sfx.play("equip", player.global_position, -6.0)
	return true


func clear_range_test_weapon(silent := false) -> void:
	if range_test_weapon == "":
		return
	range_test_weapon = ""
	range_test_slot = -1
	if player != null:
		sync_player_from_gear()
		if hud != null and not silent and mode == "hub":
			hud.toast("已离开靶场，测试武器已收回", 1.8)


func _tick_range_zone() -> void:
	if range_test_weapon != "" and player != null and not RANGE_ZONE.has_point(player.global_position):
		clear_range_test_weapon()


func _spawn_npcs() -> void:
	for n in map.npcs:
		var a := Actor.new()
		var visual_kind := str(n.get("kind", "guard"))
		a.setup(self, visual_kind, 0)
		a.position = n.pos
		world.add_child(a)
		a.facing = n.face
		a.aim_dir = Vector2(n.face, 0.2).normalized()
		a.hitbox.collision_layer = 0
		a.set_meta("npc_id", str(n.get("id", visual_kind)))
		a.equip("kr7" if visual_kind == "guard" else "")
		a.coat_col = {"trader": Color8(70, 74, 82), "scientist": Color8(184, 186, 178), "guard": Color8(66, 74, 60)}.get(visual_kind, Color8(80, 80, 80))
		npcs.append(a)


func _spawn_enemies() -> void:
	for e in map.enemies:
		if not e.get("sentry", false) and int(Foes.of(e.kind).team) == 1 and World.threat() == 1 and rng.randf() < 0.15:
			continue
		if map.snowy() and Foes.is_beast(e.kind) and Story.ending() != "" and rng.randf() < 0.6:
			continue      # most of them lie still since the tower went quiet
		var a := spawn_ai(e.kind, e.pos, e.group, e.get("weapon", "kr7"))
		if e.get("card", false):
			a.set_meta("drops", [["lab_card", 1]])
	events = WorldEvents.new()
	events.setup(self)
	add_child(events)
	events.start()
	story = RaidStory.new()
	story.setup(self)
	add_child(story)
	story.start()
	var solo := Game.solo_entry
	Game.solo_entry = false
	if not map.supply_entry and not solo:
		for i in Game.escort_count(map.region):
			var offset := Vector2(36, (i - 1) * 36)
			var ally := spawn_ai("warden", free_pos_near(player.global_position + offset), 1860, ["kr7","kr5","rl75"][i]) as Raider
			ally.escort = true
			ally.follow_off = offset
			ally.move_speed = 108.0
			ally.nades = 0
	_spawn_npc_aid()
	if map.supply_entry:
		add_marker(map.places.trail_ruins, "补给 · 废墟", Color8(104, 222, 202), "supply")
		add_marker(map.places.trail_shed, "补给 · 铁皮棚", Color8(104, 222, 202), "supply")
	_opening_encounter()


func _spawn_npc_aid() -> void:
	var support := str(Game.flags.get("npc_support_next", ""))
	if support != "":
		Game.flags.erase("npc_support_next")
		var weapon: String = str({"hunter": "db12", "mechanic": "kr7", "medic": "vsk", "trader": "kr7", "scientist": "vk9"}.get(support, "kr7"))
		var ally := spawn_ai("warden", free_pos_near(player.global_position + Vector2(42, 18)), 2400, weapon) as Raider
		ally.escort = true
		ally.follow_off = Vector2(42, 18)
		ally.move_speed = 112.0
		ally.nades = 0
		ally.set_meta("npc_id", support)
		aid_notice += "%s加入了这次行动。" % Game.npc_name(support)
	var drop := str(Game.flags.get("npc_drop_next", ""))
	if drop != "":
		Game.flags.erase("npc_drop_next")
		var inv := Inventory.new(5, 3, "%s的空投补给" % Game.npc_name(drop))
		for item in [["medkit", 1], ["bandage", 2], ["a_762x39", 30]]:
			inv.add(item[0], item[1])
		var box := LootBox.new()
		box.setup("", "ground", inv)
		box.title = inv.title
		box.searched = true
		box.position = free_pos_near(player.global_position + Vector2(-42, 20))
		world.add_child(box)
		boxes.append(box)
		add_marker(box.position, "NPC空投", Color8(241, 198, 105), "supply")
		aid_notice += "%s投放了补给箱。" % Game.npc_name(drop)
	Game.save_game()


## Keep the landing clear. Use the actual walking route, including detours around water.
func _opening_encounter() -> void:
	if map.region != "forest" or Story.index() != 0 or Game.quest_part("m_listen") > 0 or Game.quest_ready("m_listen"):
		return
	var dest := Vector2.ZERO
	for pin in markers:
		if pin.kind == "story":
			dest = pin.pos
			break
	if dest == Vector2.ZERO:
		if Game.raids > 0 or extracts.is_empty():
			return
		var best := INF
		for ex in extracts:
			var dist := map.player_spawn.distance_to(ex.pos)
			if extract_ok(ex) and dist < best:
				best = dist
				dest = ex.pos
	if dest == Vector2.ZERO:
		return
	var route := find_path(map.player_spawn, dest)
	for pos in route:
		if pos.distance_to(map.player_spawn) < 31 * C:
			continue
		if pos.distance_to(map.player_spawn) > 45 * C or pos.distance_to(dest) < 12 * C:
			return
		for a in enemies:
			if a.team != 0 and a.global_position.distance_to(pos) < 14 * C:
				return
		if map.rad_zones.any(func(z): return pos.distance_to(z.pos) < z.r + C):
			continue
		spawn_ai("hound", pos, 1801)
		return


## Spawn an AI actor: any kind in Foes.LIST.
func spawn_ai(kind: String, pos: Vector2, group: int, wid := "kr7") -> Actor:
	var a: Actor
	var beast := Foes.is_beast(kind)
	if kind == "hound":
		a = load("res://scripts/entities/hound.gd").new()
	elif beast:
		a = load("res://scripts/entities/mutant.gd").new()
	else:
		a = load("res://scripts/entities/raider.gd").new()
	a.setup(self, kind, int(Foes.of(kind).team))
	a.position = pos
	a.set("group", group)
	world.add_child(a)
	if not beast:
		a.equip(wid, true, _enemy_mods(wid, kind))
	a.died.connect(_on_enemy_died)
	enemies.append(a)
	_sorted_f = -100
	if view3d:
		view3d.add_actor(a)
	return a


## Nearest walkable cell centre to p.
func free_pos_near(p: Vector2) -> Vector2:
	var c0 := map.cell_of(p)
	# Airdrops and patrols can pick a road point now under the reservoir.
	var near_lake := map.places.has("island") and (map.t_at_px(p) == MapData.T.WATER or p.distance_to(map.places.island) < 7 * C)
	var component := _piece(map.cell_of(map.player_spawn)) if near_lake else 0
	for r in (40 if near_lake else 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if max(abs(dx), abs(dy)) != r:
					continue
				var c := c0 + Vector2i(dx, dy)
				if map.in_bounds(c) and not map.is_solid(c) and map.wall_at(c) < 0:
					if near_lake and (_piece(c) != component or map.t_at_px(map.cell_center(c)) == MapData.T.WATER):
						continue
					return map.cell_center(c) if r > 0 else p
	return p


## The wardens' truck, front along ang: the model, and something solid to walk around and to hide behind.
## Returns what drive_off() needs.
func park_truck(p: Vector2, ang: float) -> Dictionary:
	var sb := _static_body(Actor.LAYER_SOLID | Actor.LAYER_BULLET | Actor.LAYER_VISION)
	add_child(sb)
	_rect_collider(sb, Vector2.ZERO, Vector2(106, 33), "metal")
	sb.position = p
	sb.rotation = ang
	var cells: Array[Vector2i] = []
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var c := map.cell_of(p) + Vector2i(dx, dy)
			var q := (map.cell_center(c) - p).rotated(-ang)
			if map.in_bounds(c) and absf(q.x) < 59.0 and absf(q.y) < 22.0 and not astar.is_point_solid(c):
				cells.append(c)
				astar.set_point_solid(c)
	return {"body": sb, "cells": cells, "model": view3d.truck_model(p, ang) if view3d else null}


func drive_off(t: Dictionary) -> void:
	t.body.queue_free()
	for c in t.cells:
		astar.set_point_solid(c, false)
	if t.model:
		t.model.queue_free()


func add_marker(pos: Vector2, label: String, col: Color, kind := "diamond") -> void:
	markers.append({"pos": pos, "label": label, "col": col, "kind": kind})


## Random attachments for enemy guns (elites are well kitted).
func _enemy_mods(wid: String, kind: String) -> Dictionary:
	var chance := 0.65 if kind in ["raider_elite", "deserter", "raider_sniper", "tower_officer", "boss_badger", "boss_crow"] else (0.3 if kind.begins_with("tower") else 0.12)
	var out := {}
	for s in Gunsmith.slots_of(wid):
		if rng.randf() >= chance:
			continue
		var opts: Array = []
		for id in Items.db:
			if Gunsmith.fits(wid, id) and Items.db[id].slot == s:
				opts.append(id)
		if not opts.is_empty():
			out[s] = opts[rng.randi() % opts.size()]
	return out


func _build_post() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 1
	add_child(cl)
	post_rect = ColorRect.new()
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = load("res://shaders/post.gdshader")
	post_rect.material = post_mat
	cl.add_child(post_rect)
	Game.fit_full(post_rect)


func _build_hud() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	hud = load("res://scripts/ui/hud.gd").new()
	hud.raid = self
	hud.theme = Game.theme
	ui_layer.add_child(hud)
	Game.fit_full(hud)
	if aid_notice != "":
		hud.toast.call_deferred(aid_notice, 5.0)


# ================================================================== runtime
var prof := {}


func _p(key: String, t0: int) -> int:
	var t := Time.get_ticks_usec()
	prof[key] = prof.get(key, 0.0) * 0.9 + (t - t0) * 0.1
	return t


func field_action(key: String) -> void:
	if state == "play" and not is_hub() and not title_mode and fieldwork.advance(key):
		hud.notify("本局 · " + Fieldwork.TRACKS[key][2], Kit.GREEN)


func _process(delta: float) -> void:
	if Game.quitting:          # streams and audio players are torn down before the tree quits
		return
	var t0 := Time.get_ticks_usec()
	_sort_enemies()
	state_t += delta
	if title_mode:
		title_t += delta
		var fire := map.cell_center(Vector2i(24, 17))
		camera.global_position = fire + Vector2(cos(title_t * 0.05 + 2.2) * 150.0, sin(title_t * 0.05 + 2.2) * 70.0 - 20.0)
		_update_lights(delta)
		return
	if state == "play" and not is_hub():
		raid_time += delta
		if tod_start == "dusk":
			_update_nightfall()
		hint_t -= delta
		if hint_t <= 0.0:
			hint_t = 1.0
			_check_hints()
		indoor_t -= delta
		if indoor_t <= 0.0:
			indoor_t = 0.2
			if fieldwork.visit(map.pois, map.cell_of(player.global_position)):
				hud.notify("本局 · " + Fieldwork.TRACKS.scout[2], Kit.GREEN)
			var want := 1.0 if is_indoors(player.global_position) else 0.0
			if absf(want - indoor_k) > 0.01:
				indoor_k = move_toward(indoor_k, want, 0.34)
				Sfx.set_indoors(indoor_k)
			_update_water_audio()
			if rain_snd:
				rain_snd.volume_linear = rain_gain * db_to_linear(-10.0 * indoor_k)
			var hum := 1.0 if map.snowy() and Game.flags.get("power", false) and map.inside_at(map.cell_of(player.global_position)) == 2 else 0.0
			if absf(hum - lab_k) > 0.01:
				lab_k = move_toward(lab_k, hum, 0.2)
				Sfx.room_tone("amb_lab", lab_k)
		_update_extract(delta)
		if raid_time > time_limit and not player.dead:
			player.die(null)
	elif is_hub() and not title_mode:
		_tick_range_zone()
	t0 = _p("extract", t0)
	_update_vision()
	t0 = _p("vision", t0)
	_update_lights(delta)
	t0 = _p("lights", t0)
	_update_post(delta)
	_update_interact_hint()
	t0 = _p("post", t0)
	_survival(delta)
	t0 = _p("survival", t0)


func _update_vision() -> void:
	if player == null:
		return
	var space := get_world_2d().direct_space_state
	var eye := player.global_position + Vector2(0, -8)
	# every other ray in a frame: nobody sees the edge of sight being one frame late. Standing still: all of them, but
	# only every sixth frame (a door may open)
	ray_half = 1 - ray_half
	var first := ray_half
	var by := 2
	ray_rest = ray_rest + 1 if eye.distance_squared_to(ray_q.from) < 0.01 else 0
	if ray_rest > 2:
		first = 0 if ray_rest % 6 == 3 else RAYS
		by = 1
	if ray_to.is_empty():
		first = 0
		by = 1
		ray_n.resize(RAYS)
		ray_q.collision_mask = Actor.LAYER_VISION
		for i in RAYS:
			ray_to.append(Vector2.from_angle(float(i) / RAYS * TAU) * MAX_DIST)
	ray_q.from = eye
	for i in range(first, RAYS, by):
		ray_q.to = eye + ray_to[i]
		var hit := space.intersect_ray(ray_q)
		var d := MAX_DIST if hit.is_empty() else eye.distance_to(hit.position) + 10.0
		rays[i] = d
		ray_n[i] = d / MAX_DIST
	if first < RAYS:
		ray_img.set_data(RAYS, 1, false, Image.FORMAT_RF, ray_n.to_byte_array())
		ray_tex.update(ray_img)
	# enemy visibility
	var dt := get_process_delta_time()
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var p: Vector2 = e.global_position + Vector2(0, -8)
		var seen := not fog_enabled or (p.distance_squared_to(eye) < 450.0 * 450.0 and visibility_at(p) > 0.3)
		var a: float = e.modulate.a
		if seen or a > 0.0:
			e.set("seen_by_player", seen)
			var to := move_toward(a, 1.0 if seen else 0.0, dt * 6.0)
			if to != a:
				e.modulate.a = to


func visibility_at(p: Vector2) -> float:
	if not fog_enabled:
		return 1.0
	var eye := player.global_position + Vector2(0, -8)
	var dv := p - eye
	var dist := dv.length()
	var ang := fposmod(dv.angle(), TAU)
	var idx := int(ang / TAU * RAYS) % RAYS
	if dist > rays[idx]:
		return 0.0
	var da: float = abs(angle_difference(dv.angle(), player.aim_dir.angle()))
	var cone: float = clamp((cone_half - da) / 0.14, 0.0, 1.0) * clamp((player_cone() - dist) / 40.0, 0.0, 1.0)
	var near: float = clamp((near_r - dist) / 14.0, 0.0, 1.0)
	return max(cone, near)


func _fac_sound(pr: Dictionary) -> void:
	if pr.fac != "generator" or Base.level("generator") < 1 or pr.has("snd"):
		return
	var snd := AudioStreamPlayer2D.new()
	var fs := Sfx.stream("gen_hum")
	if fs is AudioStreamWAV:
		fs.loop_mode = AudioStreamWAV.LOOP_FORWARD
		fs.loop_end = int(fs.get_length() * fs.mix_rate)
	snd.stream = fs
	snd.max_distance = 220.0
	snd.volume_db = -10.0
	snd.autoplay = true
	snd.position = pr.pos
	add_child(snd)
	pr["snd"] = snd


## One local emitter follows the nearest bank. Sample once per indoor tick (5 Hz).
func _update_water_audio() -> void:
	var center := map.cell_of(player.global_position)
	var nearest := Vector2.ZERO
	var best := 10.0 * C
	for y in range(-10, 11):
		for x in range(-10, 11):
			var cell := center + Vector2i(x, y)
			if map.get_t(cell.x * 2, cell.y * 2) != MapData.T.WATER:
				continue
			var at := map.cell_center(cell)
			var dist := player.global_position.distance_to(at)
			if dist < best:
				nearest = at
				best = dist
	if best >= 10.0 * C:
		if shore_snd:
			shore_snd.stop()
		return
	if not shore_snd:
		shore_snd = AudioStreamPlayer2D.new()
		shore_snd.bus = "Amb"
		shore_snd.stream = Sfx.stream("shore")
		shore_snd.max_distance = 480.0
		add_child(shore_snd)
	shore_snd.global_position = nearest
	shore_snd.volume_linear = (1.0 - best / (10.0 * C)) * db_to_linear(-4.0 - indoor_k * 14.0)
	if not shore_snd.playing:
		shore_snd.play(fmod(raid_time, shore_snd.stream.get_length()))


func _start_rain(fade: bool) -> void:
	rain = Rain.new()
	rain.cam = camera
	rain.snow = map.snowy()
	rain.visible = view3d == null      # Fx3D draws it
	add_child(rain)
	rain_snd = AudioStreamPlayer.new()
	rain_snd.bus = "Amb"
	rain_snd.stream = Sfx.stream("drift" if rain.snow else "amb_rain")
	var level := -15.0 if rain.snow else -6.0
	rain_gain = db_to_linear(level)
	rain_snd.volume_linear = rain_gain * db_to_linear(-10.0 * indoor_k)
	rain_snd.autoplay = true
	add_child(rain_snd)
	if fade:
		rain.modulate.a = 0.0
		rain_gain = 0.0
		rain_snd.volume_linear = 0.0
		var tw := create_tween().set_parallel()
		tw.tween_property(rain, "modulate:a", 1.0, 5.0)
		tw.tween_property(self, "rain_gain", db_to_linear(level), 5.0)


## Weather turns mid-raid (WorldEvents "storm").
func set_rain(on: bool) -> void:
	if on == (rain != null):
		return
	Game.raid_rain = on
	if on:
		_start_rain(true)
		cone_range *= 0.9
		noise_mul = 0.7
	else:
		var r0 := rain
		var s0 := rain_snd
		rain = null
		rain_snd = null
		var tw := create_tween().set_parallel()
		tw.tween_property(r0, "modulate:a", 0.0, 5.0)
		tw.tween_property(s0, "volume_db", -40.0, 5.0)
		tw.chain().tween_callback(func():
			r0.queue_free()
			s0.queue_free())
		cone_range /= 0.9
		noise_mul = 1.0
	enemy_sight = cone_range + 30.0
	if view3d:
		view3d.set_rain(on)


## Camp: a facility was built / upgraded.
func on_facility_built(fid: String) -> void:
	for it in interacts:
		if it.kind == "plot" and it.fac == fid:
			it.label = Base.label(fid)
	for pr in map.props:
		if pr.kind == "facility":
			if pr.fac == fid and pr.has("body") and is_instance_valid(pr.body):
				pr.body.collision_layer = Actor.LAYER_SOLID | (Actor.LAYER_BULLET if Base.level(fid) > 0 else 0)
			if pr.fac == fid and pr.has("node2d"):
				pr.node2d.queue_redraw()
			_fac_sound(pr)
	if fid == "storage":
		Game.stash.resize(Base.STASH_SIZES[Base.level(fid)].x, Base.STASH_SIZES[Base.level(fid)].y)
	if fid == "tent" and player:
		player.max_hp = Skills.max_hp()
		player.max_stamina = Skills.max_stamina()
	if view3d:
		view3d.refresh_facility(fid)
	for pr in map.props:
		if pr.kind == "facility" and pr.fac == fid:
			fx.smoke(pr.pos, Color(0.6, 0.55, 0.45, 0.5), 10, Vector2(0, -10), 0.0)


func _build_view3d() -> void:
	view3d = View3D.new()
	view3d.setup(self)
	add_child(view3d)
	for c in get_children():
		if c is CanvasItem and not (c is PointLight2D):
			c.visible = false
	post_rect.get_parent().visible = false


func _update_post(delta: float) -> void:
	if view3d:
		damage_flash = max(0.0, damage_flash - delta * 2.5)
		return
	var tl := (camera.get_screen_center_position() - Game.view_size() * 0.5).round()
	var eye := player.global_position + Vector2(0, -8) - tl
	post_mat.set_shader_parameter("eye", eye)
	post_mat.set_shader_parameter("aim", player.aim_dir.angle())
	post_mat.set_shader_parameter("cone_half", cone_half)
	var rng_ := player_cone()
	if player.aiming and player.weapon and player.weapon.def.get("scope", false):
		rng_ = 420.0
	post_mat.set_shader_parameter("cone_range", rng_)
	post_mat.set_shader_parameter("near_r", near_r)
	post_mat.set_shader_parameter("max_dist", MAX_DIST)
	post_mat.set_shader_parameter("world_off", tl.floor())
	post_mat.set_shader_parameter("enabled", 1.0 if (fog_enabled and not player.dead) else 0.0)
	damage_flash = max(0.0, damage_flash - delta * 2.5)
	post_mat.set_shader_parameter("flash", Color(0.55, 0.05, 0.03, damage_flash * 0.35))


var smokers = null               # what may smoke: camp fires, facilities (null: not looked for yet)


func _update_lights(delta: float) -> void:
	if view3d:
		fx.eye = camera.global_position
	if smokers == null:
		smokers = map.props.filter(func(pr): return pr.kind == "campfire" or pr.kind == "facility")
	var c := camera.global_position
	for fl in flicker_lights:
		if c.distance_squared_to(fl[0].position) > 760.0 * 760.0:
			continue
		fl[2] += delta * 9.0
		var t: float = fl[2]
		fl[0].energy = fl[1] * (0.86 + 0.08 * sin(t) + 0.06 * sin(t * 2.7 + 1.3))
	smoke_t -= delta
	if smoke_t <= 0.0:
		smoke_t = 0.12
		for e in extracts:
			if c.distance_squared_to(e.pos) > 900.0 * 900.0:
				continue
			# flare smoke colour tells the kind of exit: green free, amber paid, blue keyed
			var sc: Color = {"money": Color(1.0, 0.74, 0.36, 0.45), "key": Color(0.52, 0.7, 1.0, 0.45)}.get(
				str(e.get("need", "")), Color(0.45, 0.95, 0.55, 0.45))
			fx.smoke(e.pos, sc, 1, Vector2(8, -22), 6.0)
		for pr in smokers:
			if c.distance_squared_to(pr.pos) > 900.0 * 900.0:
				continue
			if pr.kind == "campfire" and randf() < 0.5:
				fx.smoke(pr.pos, Color(0.5, 0.5, 0.52, 0.3), 1, Vector2(4, -14), 12.0)
			elif pr.kind == "facility" and randf() < 0.3:
				if pr.fac == "smokehouse" and Base.level("smokehouse") >= 1:
					var off := Vector2(7, -2) if Base.level("smokehouse") >= 2 else Vector2.ZERO
					fx.smoke(pr.pos + off, Color(0.55, 0.52, 0.5, 0.3), 1, Vector2(3, -12), 30.0 if off != Vector2.ZERO else 6.0)
				elif pr.fac == "generator" and Base.level("generator") >= 1 and randf() < 0.5:
					fx.smoke(pr.pos + Vector2(-8, -3), Color(0.3, 0.3, 0.32, 0.3), 1, Vector2(2, -10), 22.0)


func make_noise(pos: Vector2, radius: float, source: Node) -> void:
	radius *= noise_mul
	if crows and source != crows:
		crows.on_noise(pos, radius)
	if source is Raider:          # automatic fire: three times a second is enough to hear where somebody is
		var now := Game.ms()
		if now - source.noise_ms < 300 and radius <= source.noise_r:
			return
		source.noise_ms = now
		source.noise_r = radius
	var r2 := radius * radius
	for e in men():
		if is_instance_valid(e):
			var a: Raider = e
			if not a.dead and a != source and a.global_position.distance_squared_to(pos) < r2:
				a.hear(pos, source)
	for e in beasts():
		if is_instance_valid(e):
			var b: Hound = e
			var k := b.ear()
			if not b.dead and b != source and b.global_position.distance_squared_to(pos) < r2 * k * k:
				b.hear(pos, source)


const PATCH := 400.0           # px (nobody looks for others farther than 330 px away)
var _men: Array = []
var _beasts: Array = []
var _patches := {}             # Vector2i -> who is in that square of the map
var _around := {}              # Vector2i -> who is there or in one of the eight squares around it
var _sorted_f := -100
var friends: Array = []        # on the player's side
var snipers: Array = []
var titled: Array = []         # captains and brutes
var crowded := false           # a big fight in and around the picture: heads work at half speed (see Raider, Hound)


## The living of one sort, at most a fifth of a second old (whoever died since then is still in it).
func men() -> Array:
	_sort_enemies()
	return _men


func beasts() -> Array:
	_sort_enemies()
	return _beasts


## The living near p, both sorts, as old as that: everybody within 350 px and some from farther away.
func around(p: Vector2) -> Array:
	_sort_enemies()
	var c := Vector2i((p / PATCH).floor())
	if not _around.has(c):
		var got: Array = []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				got.append_array(_patches.get(c + Vector2i(dx, dy), []))
		_around[c] = got
	return _around[c]


func _sort_enemies() -> void:
	var f := Engine.get_physics_frames()
	if f - _sorted_f < 12:
		return
	_sorted_f = f
	_men = []
	_beasts = []
	_patches = {}
	_around = {}
	friends = []
	snipers = []
	titled = []
	var here := 0
	var c := camera.global_position
	for e in enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		var a: Actor = e
		var p := a.global_position
		_patches.get_or_add(Vector2i((p / PATCH).floor()), []).append(a)
		if p.distance_squared_to(c) < Actor.NEAR * Actor.NEAR:
			here += 1
		if a.team == 0:
			friends.append(a)
		if a.title != "":
			titled.append(a)
		if a is Raider:
			_men.append(a)
			if a.sniper:
				snipers.append(a)
		else:
			_beasts.append(a)
	crowded = here > 9


var _los: PhysicsRayQueryParameters2D


func line_of_sight(a: Vector2, b: Vector2) -> bool:
	if _los == null:
		_los = PhysicsRayQueryParameters2D.create(a, b, Actor.LAYER_VISION)
	_los.from = a
	_los.to = b
	return get_world_2d().direct_space_state.intersect_ray(_los).is_empty()


func line_of_fire(a: Vector2, b: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, Actor.LAYER_BULLET)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


# ================================================================== extraction
func _update_extract(delta: float) -> void:
	if player.dead:
		return
	current_extract = {}
	for e in extracts:
		if player.global_position.distance_to(e.pos) < e.r:
			current_extract = e
	if transport and transport.active.get("kind", "") == "cart":
		var stop: Dictionary = transport.rail_exit
		if player.global_position.distance_to(stop.pos) < stop.r:
			current_extract = stop
	if current_extract.is_empty():
		extract_progress = max(0.0, extract_progress - delta * 2.0)
		extract_warned = false
		return
	if not extract_ok(current_extract):
		extract_progress = max(0.0, extract_progress - delta * 2.0)
		if not extract_warned:
			extract_warned = true
			Sfx.ui("ui_error")
			if current_extract.need == "money":
				hud.toast(("走私客要 %d 资金才肯带你走——你的钱不够。" if map.snowy() else "护林员要 %d 资金才放行——你的钱不够。") % int(current_extract.cost))
			else:
				hud.toast("检修门锁着。需要 " + Items.name_of(current_extract.key) + "。")
		return
	extract_progress += delta
	if extract_progress >= extract_need:
		if transport and not transport.unload():
			extract_progress = 0
			return
		_pay_extract(current_extract)
		_finish_raid(true)


## Special extracts: a ranger post wants money (from the stash account), the tunnel wants its key.
func extract_ok(e: Dictionary) -> bool:
	match str(e.get("need", "")):
		"money":
			return Game.money >= int(e.cost)
		"key":
			for inv in Game.carried_invs():
				if inv.count(e.key) > 0:
					return true
			return false
	return true


## Short tag for HUD / map labels ("" for a normal extract).
func extract_tag(e: Dictionary, long := false) -> String:
	match str(e.get("need", "")):
		"money":
			return ("付费 %d" % int(e.cost)) if long else "付费"
		"key":
			return ("需要" + Items.name_of(e.key)) if long else "钥匙"
	return ""


func _pay_extract(e: Dictionary) -> void:
	match str(e.get("need", "")):
		"money":
			Game.money -= int(e.cost)
			hud.toast(("付给走私客 %d 资金。" if map.snowy() else "付给护林员 %d 资金。") % int(e.cost))
		"key":
			for inv in Game.carried_invs():
				if inv.take(e.key, 1) > 0:
					break
			hud.toast("钥匙留在了检修门上。")


func _finish_raid(success: bool) -> void:
	if state != "play" or is_hub():
		return
	state = "extracted" if success else "dead"
	state_t = 0.0
	_save_back(success)
	if success:
		# Keep the debrief visible without running another bleed, heal or reload tick.
		player.input_enabled = false
		player.set_process(false)
		player.set_physics_process(false)
		Sfx.ui("extract")


func _carried_value() -> int:
	var v: int = transport.cargo_value if transport else 0
	for inv in Game.carried_invs():
		v += inv.value()
	return v


func _save_back(success: bool) -> void:
	Game.raids += 1
	var failed_job := story.interrupted_job() if story and not success else ""
	if success:
		Game.stats.extracts += 1
		sync_gear_from_player()
		Game.add_xp(120 + int(max(0, _carried_value() - start_value) / 250), "撤离")
		Game.hp = max(1.0, player.hp)
	else:
		Game.stats.deaths += 1
		Game.lose_carried()
		Game.hp = Skills.max_hp()
	Game.last_result = {"success": success, "kills": kills, "time": raid_time, "value": _carried_value() - start_value if success else 0,
		"log": kill_log.duplicate(), "zone": map.display_name, "cause": death_cause, "xp": xp_raid}
	Game.last_result["field"] = fieldwork.settle(map.region, success)
	Game.raid_seed = 0
	if story:
		story.on_end(success, int(Game.last_result.value))
	Game.reconcile_story_item()
	if failed_job != "":
		Game.fail_attempt(failed_job)
	if not map.supply_entry or initial_step != Game.route_key(map.region):
		Game.record_route(map.region, initial_step, success)
	if not initial_step.is_empty():
		Game.last_result["next_goal"] = Story.line()
	if Game.has_method("on_raid_end"):
		Game.on_raid_end(success, self)


func on_player_hurt(dmg: float) -> void:
	if transport and not transport.active.is_empty():
		transport.active.hp = maxi(0, transport.active.hp - ceili(dmg))
	damage_flash = clamp(dmg / 25.0, 0.4, 1.0)


func _on_xp_gained(n: int, reason: String) -> void:
	if not is_hub() and (state == "play" or (state == "extracted" and reason == "撤离")):
		xp_raid += n


## Short Chinese description of what killed the player (end screen).
func _cause_of(killer: Node) -> String:
	if killer == player:
		return "死于自己的手雷"
	if killer is Actor and is_instance_valid(killer):
		var nm: String = Foes.of(killer.kind).get("cause", Foes.name_of(killer.kind))
		if killer.weapon:
			nm += "（%s）" % killer.weapon.def.get("name", "")
		return "被%s击杀" % nm
	if raid_time > time_limit:
		return "没能在时限内撤离"
	if Game.food <= 0.0 or Game.water <= 0.0:
		return "饥渴而死"
	return "伤重不治"


func on_player_died(_killer: Node) -> void:
	death_cause = _cause_of(_killer)
	_finish_raid(false)
	# the moment of death: slow motion, the world muffles and drains of colour (View3D hurt -> 1)
	Game.hitstop(0.9, 0.3)
	Sfx.on_death()


func _on_enemy_died(a: Actor, killer: Node) -> void:
	if state != "play":
		return
	if killer == player and a.team == player.team:
		Game.rep.wardens = int(Game.rep.get("wardens", 0)) - 5
		hud.toast("你打死了一名守林人……（守林人声望 -5）", 3.0)
	elif killer == player:
		kills += 1
		field_action("combat")
		if a.team == 2:
			Game.stats.hounds += 1
		else:
			Game.stats.kills += 1
		kill_log.append(a.kind)
		Game.hitstop(0.06)
		Game.add_xp(int(Foes.of(a.kind).xp), "击杀")
		if Game.has_method("quest_event"):
			Game.quest_event("kill", a.kind)
	# The patrol recovers issued equipment. Killing escorts cannot fund a run.
	if a is Raider and a.escort:
		return
	# corpse becomes lootable
	var inv := Inventory.new(5, 4, "尸体")
	var lt: Array = Foes.of(a.kind).loot
	for l in a.get_meta("drops", []) + Foes.of(a.kind).get("drops", []):
		inv.add(l[0], l[1])
	if a.team == 2:
		for l in Items.roll_loot(lt[0], rng.randi_range(lt[1], lt[2]), rng):
			inv.add(l.id, l.n, l.get("data", {}))
	else:
		if a.weapon:
			var wd := {"ammo": a.weapon.ammo, "cond": float(rng.randi_range(30, 80))}
			var wm: Dictionary = a.weapon.def.get("mods", {})
			if not wm.is_empty():
				wd["mods"] = wm.duplicate()
			inv.add(a.weapon.id, 1, wd)
			var cal: String = a.weapon.def.get("caliber", "")
			for id in Items.db:
				var d: Dictionary = Items.db[id]
				if d.type == "ammo" and d.caliber == cal:
					inv.add(id, rng.randi_range(6, 24))
		for l in Items.roll_loot(lt[0], rng.randi_range(lt[1], lt[2]), rng):
			inv.add(l.id, l.n, l.get("data", {}))
		if not a.armor.is_empty():
			if a.armor.durability > 0.0:
				inv.add(a.armor.id, 1, {"durability": a.armor.durability})
			else:
				# Salvage broken plates and lining instead of a working vest.
				inv.add("scrap", 1)
				inv.add("cloth", 1)
		if rng.randf() < 0.15:
			inv.add("vest_light", 1)
	var b := LootBox.new()
	b.setup("", "corpse", inv)
	b.title = "尸体"
	b.actor = a
	b.position = a.global_position
	world.add_child(b)
	boxes.append(b)


# ================================================================== interaction / inventory
var _box_frame := -1
var _box: LootBox = null


## The box he can open here (asked for several times a frame).
func nearest_box() -> LootBox:
	if _box_frame != Engine.get_process_frames():
		_box_frame = Engine.get_process_frames()
		_box = _find_box(26.0)
	return _box if is_instance_valid(_box) else null


var _boxes_near: Array = []
var _boxes_n := -1
var _boxes_f := 0
var _boxes_at := Vector2.ZERO


func _find_box(max_d: float) -> LootBox:
	var best: LootBox = null
	var bd := max_d
	var pp := player.global_position
	if boxes.size() != _boxes_n or Engine.get_process_frames() >= _boxes_f or pp.distance_squared_to(_boxes_at) > 80.0 * 80.0:
		_boxes_n = boxes.size()          # the ones near him, now and then
		_boxes_f = Engine.get_process_frames() + 10
		_boxes_at = pp
		_boxes_near = boxes.filter(func(b): return is_instance_valid(b) and b.global_position.distance_squared_to(pp) < 200.0 * 200.0)
	for b in _boxes_near:
		if not is_instance_valid(b):
			continue
		var d: float = b.reach_dist(player.global_position + Vector2(0, -4))
		if d < bd:
			bd = d
			best = b
	return best


func _update_interact_hint() -> void:
	if player == null or player.dead:
		return
	var b := nearest_box()
	if b:
		b.highlight = 0.1


func nearest_interact(max_d := 26.0) -> Dictionary:
	var best := {}
	var bd := max_d
	for it in interacts:
		if it.get("off", false):
			continue
		var d: float = it.pos.distance_to(player.global_position)
		if it.kind == "deploy" and camp_gate.has_area():
			var at := player.global_position
			if at.y > camp_gate.get_center().y or at.x < camp_gate.position.x or at.x > camp_gate.end.x:
				continue
			d = camp_gate.get_center().y - at.y
		if d < bd:
			bd = d
			best = it
	return best


func try_interact() -> void:
	if player.riding() or ui_open or state != "play":
		return
	var it := nearest_interact()
	if not it.is_empty():
		if is_hub():
			hud.hub_interact(it)
		else:
			ops.use(it)
		return
	var b := nearest_box()
	if b:
		open_loot(b)


func open_loot(b: LootBox) -> void:
	if b.key_id != "":
		var has := false
		for inv in Game.carried_invs():
			if inv.count(b.key_id) > 0:
				has = true
		if not has:
			hud.toast("锁着的。需要 " + Items.name_of(b.key_id))
			Sfx.ui("ui_error")
			return
		b.key_id = ""
		Sfx.play("click", b.global_position, 0.0)
		hud.toast("用钥匙打开了" + b.title)
	if hud.has_method("open_inventory"):
		hud.open_inventory(b)


func drop_to_ground(it: Dictionary) -> void:
	var b: LootBox = null
	for o in boxes:
		if is_instance_valid(o) and o.kind == "ground" and o.global_position.distance_to(player.global_position) < 20.0:
			b = o
	if b == null:
		b = LootBox.new()
		b.setup("", "ground", Inventory.new(6, 6, "地上"))
		b.title = "地上的物品"
		b.searched = true
		b.position = player.global_position + Vector2(player.facing * 6, 2)
		b.draw.connect(func():
			b.draw_rect(Rect2(-4, -3, 8, 5), Color8(70, 62, 46))
			b.draw_rect(Rect2(-4, -3, 8, 5), Color8(20, 20, 20), false, 1.0))
		world.add_child(b)
		boxes.append(b)
	if not b.inv.add_item(it):
		b.inv.w += 2
		b.inv.h += 2
		b.inv.auto_place(it)
	b.queue_redraw()


const QUICK := {
	"quick_1": ["bandage"],
	"quick_2": ["medkit", "painkiller"],
	"quick_3": ["splint", "antirad"],
	"quick_4": ["water", "kvass", "canned_meat", "crackers"],
}


func quick_use(action: String) -> void:
	if player.use_timer > 0.0 or player.dead:
		return
	for id in QUICK.get(action, []):
		for inv in Game.carried_invs():
			for it in inv.items:
				if it.id == id:
					var d := Items.get_def(id)
					var target_inv: Inventory = inv
					var item: Dictionary = it
					player.start_use(id, d.get("use_time", 2.0), func(): Game.apply_consumable(item, target_inv, player))
					return
	hud.toast("没有可用的物品")


func inv_count_caliber(cal: String) -> int:
	var n := 0
	for inv in Game.carried_invs():
		for it in inv.items:
			var d := Items.get_def(it.id)
			if d.get("type", "") == "ammo" and d.get("caliber", "") == cal:
				n += it.n
	return n


func inv_take_caliber(cal: String, need: int) -> int:
	var got := 0
	for inv in Game.carried_invs():
		for it in inv.items.duplicate():
			var d := Items.get_def(it.id)
			if d.get("type", "") == "ammo" and d.get("caliber", "") == cal:
				var t: int = min(need - got, it.n)
				it.n -= t
				got += t
				if it.n <= 0:
					inv.items.erase(it)
				if got >= need:
					inv.changed.emit()
					return got
		inv.changed.emit()
	return got


func carried_weight() -> float:
	var w := 0.0
	for inv in Game.carried_invs():
		w += inv.weight()
	return w + Game.gear_weight()


var weight_t := 0.0
var rad_dose := 0.0
var geiger_t := 0.0
var mote_t := 0.0


## Glowing motes drifting up in radiation zones near the player.
func _rad_motes(delta: float) -> void:
	mote_t -= delta
	if mote_t > 0.0:
		return
	mote_t = 0.03
	fx.cur_h = 0.0
	for z in map.rad_zones:
		if z.pos.distance_to(player.global_position) > 600.0:
			continue
		var q: Vector2 = z.pos + Vector2.from_angle(randf() * TAU) * z.r * sqrt(randf())
		fx._add(q, Vector2(randf_range(-3, 3), randf_range(-3, 3)), randf_range(0.0, 8.0), randf_range(6.0, 14.0),
			randf_range(2.0, 3.4), Color(0.85, 1.9, 0.5, 0.9), 1.6, Fx.F_FADE | Fx.F_GLOW | Fx.F_RISE)
	fx.cur_h = 10.0


func _survival(delta: float) -> void:
	if player == null or player.dead or state != "play":
		return
	if is_hub():
		player.carry_weight = carried_weight()
		if Game.rad_hp_cap() < Skills.max_hp() - 0.01:
			player.hp = min(player.hp, Game.rad_hp_cap())
		return
	Game.food = max(0.0, Game.food - delta * 0.035)
	Game.water = max(0.0, Game.water - delta * 0.05)
	# radiation hotspots
	rad_dose = 0.0
	var pp := player.global_position
	var near_zone := false
	for z in map.rad_zones:
		var dz: float = pp.distance_to(z.pos)
		if dz < z.r:
			rad_dose += z.power * pow(1.0 - dz / z.r, 1.3) + 0.4
			if not z.seen:
				z.seen = true
				hud.toast("盖革计数器响了！这里有辐射。", 3.0)
		elif dz < z.r + 60.0:
			near_zone = true
	var suit: Dictionary = Items.get_def(str(player.armor.get("id", ""))) if not player.armor.is_empty() else {}
	rad_dose *= float(suit.get("rad_mul", 1.0))
	Game.rad = min(200.0, Game.rad + rad_dose * delta)
	geiger_t -= delta
	if geiger_t <= 0.0 and (rad_dose > 0.0 or near_zone):
		Sfx.ui("geiger", -10.0 + min(rad_dose, 6.0))
		geiger_t = randf_range(0.04, 0.18) / (0.15 + rad_dose * 0.5) if rad_dose > 0.0 else randf_range(0.4, 1.4)
	var cap := Game.rad_hp_cap()
	if cap < Skills.max_hp() - 0.01 and player.hp > cap:
		player.hp = cap
	_rad_motes(delta)
	if Game.food <= 0.0 or Game.water <= 0.0:
		player.hp -= delta * 0.4
		if player.hp <= 0.0:
			player.die(null)
	weight_t -= delta
	if weight_t <= 0.0:
		weight_t = 0.2
		player.carry_weight = carried_weight()
	if player.hp < player.max_hp and player.bleed <= 0.0 and Game.food > 50 and Game.water > 50:
		player.hp = min(player.max_hp, player.hp + delta * 0.15)
