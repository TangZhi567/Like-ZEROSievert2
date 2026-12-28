class_name WorldEvents
extends Node
## Runs today's world state (see World) inside a raid. Every map gets roaming patrols on the roads; on top of
## that the day's events: raider reinforcements, a migrating hound pack, a friendly warden squad, a supply
## drop (plane, parachute crate, red smoke, raiders converge) and a weather turn.

const RED_MARK := Color8(220, 84, 64)
const ORANGE := Color8(236, 150, 60)
const GREEN_MARK := Color8(120, 214, 140)
const RAIDERS := ["raider_a", "raider_b", "raider_c"]
const GUNS := ["kr7", "pm9", "vsk", "toz12", "kr7", "bk41", "db12"]

var raid: Raid
var town := false
var rng := RandomNumberGenerator.new()
var t := 0.0
var next_group := 300
var drop := {}          # {at, state, pos, h, model, smoke_t}
var storm_at := -1.0
var reinf := {}         # {at, pos, name, done}
var packs: Array = []   # [{hounds, from, dest}]
var pack_t := 0.0
var intro_done := false
var log_lines: Array = []   # for tests
var howl_t := 25.0
var bird_t := 6.0
var gust_t := 30.0
var time_warned := 0
var fly_t := 2.0     # 1 = five-minute call done, 2 = one-minute call done
var thunder_t := 14.0
var flare := {}         # {pos, t, state: burning/waiting/arrived/gone, model, truck, ext, smoke_t, noise_t}
const FLARE_WAIT := 50.0
const TRUCK_STAY := 100.0


func setup(r: Raid) -> void:
	raid = r
	town = raid.map.snowy()
	rng.seed = hash(Game.raid_seed) + 17


func start() -> void:
	_threat_extras()
	_deserters()
	var n := 1 + (1 if World.has("patrol") else 0)
	for i in n:
		_spawn_patrol()
	if World.has("reinforce"):
		_reinforce_setup()
	if World.has("hounds"):
		_migration()
	if World.has("wardens"):
		_wardens()
	if World.has("airdrop"):
		drop = {"at": rng.randf_range(60.0, 170.0), "state": "wait"}
	if World.has("storm"):
		storm_at = rng.randf_range(100.0, 260.0)


func _process(delta: float) -> void:
	if raid == null or raid.state != "play":
		return
	t += delta
	if not intro_done and t > 4.6:
		intro_done = true
		if World.has("wardens"):
			_say("无线电：守林人小队正在%s里巡逻——别误伤自己人。" % ("镇子" if town else "林子"), GREEN_MARK)
		elif World.threat() == 3:
			_say("%s里今天格外不太平。" % ("镇子" if town else "林子"), RED_MARK)
	if not drop.is_empty():
		_update_drop(delta)
	if not flare.is_empty():
		_update_flare(delta)
	# rain: thunderstorm (lightning flash first, thunder after a distance delay)
	if Game.raid_rain and not town:
		thunder_t -= delta
		if thunder_t <= 0.0:
			thunder_t = rng.randf_range(26.0, 64.0)
			lightning(rng.randf())
	# dry mornings: a woodpecker drums or a songbird calls somewhere in the trees
	if Game.raid_tod == "morning" and not Game.raid_rain and raid.player and not town:
		bird_t -= delta
		if bird_t <= 0.0:
			bird_t = rng.randf_range(12.0, 30.0)
			var ba := rng.randf() * TAU
			var bn: String = ["bird_peck", "bird_song", "bird_song"][rng.randi() % 3]
			Sfx.play(bn, raid.player.global_position + Vector2.from_angle(ba) * rng.randf_range(220.0, 420.0), -9.0, 0.1)
	# flies buzz over corpses that have lain a while
	fly_t -= delta
	if fly_t <= 0.0 and raid.player:
		fly_t = 2.4
		var fp0: Vector2 = raid.player.global_position
		for e in raid.enemies:
			if is_instance_valid(e) and e.dead and Game.ms() - e.died_ms > 20000 and e.global_position.distance_to(fp0) < 70.0:
				Sfx.play("flies", e.global_position, -15.0, 0.1)
				break
	# radio calls as the raid clock runs out
	var left: float = raid.time_limit - raid.raid_time
	if time_warned < 1 and left <= 300.0 and left > 60.0:
		time_warned = 1
		Sfx.ui("radio", -6.0)
		_say("无线电：还剩五分钟。天一过点，%s就不是人待的地方了——往撤离点走。" % ("镇子" if town else "林子"), Color8(230, 190, 110))
	elif time_warned < 2 and left <= 60.0:
		time_warned = 2
		Sfx.ui("radio", -4.0)
		_say("无线电：最后一分钟！再不撤就回不来了！", RED_MARK)
	# now and then a gust of wind sweeps through: a rising roar, needles and leaves blown across
	gust_t -= delta
	if gust_t <= 0.0:
		gust_t = rng.randf_range(25.0, 50.0) if Game.raid_rain else rng.randf_range(45.0, 95.0)
		if raid.view3d and raid.player:
			raid.view3d.gust()
			Sfx.ui("wind_gust", -13.0 if raid.indoor_k < 0.5 else -20.0)
	# dusk / night: hounds howl somewhere far off
	howl_t -= delta
	if howl_t <= 0.0:
		howl_t = rng.randf_range(35.0, 80.0)
		if Game.raid_tod != "morning" and raid.player:
			var ha := rng.randf() * TAU
			Sfx.play_far("mut_scream" if town and rng.randf() < 0.7 else "howl", raid.player.global_position + Vector2.from_angle(ha) * rng.randf_range(900.0, 1400.0), -9.0)
	if storm_at > 0.0 and t >= storm_at:
		storm_at = -1.0
		if Game.raid_rain:
			raid.set_rain(false)
			_say("雪停了。" if town else "雨停了。", Color8(200, 200, 190))
		else:
			raid.set_rain(true)
			_say("起风了，雪越下越大。雪会吞掉一部分声音。" if town else "天色骤变，下起了大雨。雨声会掩盖脚步和枪声。", Color8(150, 190, 230))
	if not reinf.is_empty() and not reinf.get("done", true) and t >= reinf.at:
		reinf.done = true
		_reinforce_arrive()
	pack_t -= delta
	if pack_t <= 0.0 and not packs.is_empty():
		pack_t = 5.0
		_update_packs()


# ---------------------------------------------------------------- signal flare -> warden truck extraction
## Player lit a signal flare: red smoke, noise that pulls raiders in, and a truck that arrives at the
## nearest road after FLARE_WAIT seconds and opens a temporary extraction for TRUCK_STAY seconds.
func use_flare(it: Dictionary, inv: Inventory) -> void:
	if not flare.is_empty() or raid.state != "play":
		return
	it.n -= 1
	if it.n <= 0:
		inv.remove(it)
	else:
		inv.changed.emit()
	var p: Vector2 = raid.player.global_position
	flare = {"pos": p, "t": 0.0, "state": "burning", "smoke_t": 0.0, "noise_t": 0.0}
	Sfx.play("flare", p, 0.0, 0.0)
	raid.fx.dust(p, 6, Color(0.95, 0.35, 0.25, 0.5))
	if raid.view3d:
		flare.model = raid.view3d.flare_model(p)
	raid.add_marker(p, "信号", RED_MARK, "dot")
	_say("信号棒点燃了。守林人的卡车大约 %d 秒后到——守住这里！" % int(FLARE_WAIT), GREEN_MARK)
	_attract(p, 1000.0, 4)
	log_lines.append("flare lit")


func _attract(p: Vector2, radius: float, n: int) -> int:
	var cands: Array = []
	for e in raid.enemies:
		if e is Raider and e.team == 1 and not e.dead and e.leader == null and e.state != Raider.S.COMBAT:
			if e.global_position.distance_to(p) < radius:
				cands.append(e)
	cands.sort_custom(func(a, b): return a.global_position.distance_to(p) < b.global_position.distance_to(p))
	for e in cands.slice(0, n):
		e.home = raid.free_pos_near(p + Vector2(rng.randf_range(-90, 90), rng.randf_range(-70, 70)))
		e.route = []
		e.alerted(e.home)
	return mini(n, cands.size())


## dist01: 0 = right overhead (bright flash, sharp crack at once), 1 = far off (dim, late rumble).
func lightning(dist01: float) -> void:
	if raid.view3d:
		raid.view3d.lightning(1.0 - dist01 * 0.65)
	var close := dist01 < 0.3
	get_tree().create_timer(0.15 + dist01 * 3.0, false).timeout.connect(func():
		Sfx.ui("thunder_close" if close else "thunder", -2.0 - dist01 * 8.0)
		if close and raid.player and is_instance_valid(raid.player):
			raid.player.add_trauma(0.3))


func _update_flare(delta: float) -> void:
	flare.t += delta
	var p: Vector2 = flare.pos
	if flare.state == "burning" or flare.state == "waiting":
		var burning: bool = flare.t < 40.0
		if burning:
			flare.smoke_t -= delta
			if flare.smoke_t <= 0.0:
				flare.smoke_t = 0.13
				var wind := Vector2(randf_range(6.0, 16.0), randf_range(-24.0, -34.0))
				raid.fx.smoke(p + Vector2(2, 2), Color(0.92, 0.3, 0.22, 0.42), 1, wind, 1.5)
			flare.noise_t -= delta
			if flare.noise_t <= 0.0:
				flare.noise_t = 9.0
				raid.make_noise(p, 600.0, raid.player)
		elif flare.state == "burning":
			flare.state = "waiting"
			if flare.has("model") and is_instance_valid(flare.model):
				raid.view3d.flare_out(flare.model)
		if flare.has("model") and is_instance_valid(flare.model) and burning:
			raid.view3d.flare_flicker(flare.model, flare.t)
		if flare.t >= FLARE_WAIT:
			_truck_arrive()
	elif flare.state == "arrived":
		var left: float = FLARE_WAIT + TRUCK_STAY - flare.t
		if left <= 20.0 and not flare.get("warned", false):
			flare.warned = true
			_say("卡车司机：再等二十秒，我们就走了！", ORANGE)
		if left <= 0.0:
			flare.state = "gone"
			raid.extracts.erase(flare.ext)
			raid.drive_off(flare.truck)
			_say("卡车开走了。", Color8(200, 200, 190))


func _truck_arrive() -> void:
	var p: Vector2 = flare.pos
	var rp := _road_point_near(p)
	var at: Vector2 = rp if rp.distance_to(p) < 260.0 else p
	var dir: Vector2 = (at - p).normalized() if at.distance_to(p) > 8.0 else Vector2.RIGHT
	var ang := snappedf(dir.angle(), PI / 8.0)
	var tp := _parking(at, ang)
	flare.state = "arrived"
	flare.ext = {"pos": tp, "name": "守林人卡车", "r": 72.0}
	raid.extracts.append(flare.ext)
	raid.add_marker(tp, "卡车", GREEN_MARK)
	Sfx.play("truck", tp, 2.0, 0.0)
	flare.ang = ang
	flare.truck = raid.park_truck(tp, ang)
	_say("卡车到了！上车就能撤离——它不会等太久。", GREEN_MARK)
	log_lines.append("truck at %s" % str(Vector2i(tp)))


## Room for the whole truck near p (7 x 3 m along ang, nobody in the way), if possible without trees that hide it
## from the camera: those are on its +x +y side.
func _parking(p: Vector2, ang: float) -> Vector2:
	var m := raid.map
	var c0 := m.cell_of(p)
	var u := Vector2.from_angle(ang)
	var spots: Array[Vector2] = [raid.player.global_position]
	for e in raid.enemies:
		if is_instance_valid(e) and not e.dead and e.global_position.distance_squared_to(p) < 320.0 * 320.0:
			spots.append(e.global_position)
	var best := Vector2.INF
	var bs := INF
	for dy in range(-13, 14):
		for dx in range(-13, 14):
			var far := Vector2(dx, dy).length()
			if far > 13.0 or far >= bs:
				continue
			var at := m.cell_center(c0 + Vector2i(dx, dy))
			var ok := true
			for k in 21:
				var q := m.cell_of(at + (u * (k % 7 - 3) + u.orthogonal() * (floori(k / 7.0) - 1)) * 16.0)
				if not m.in_bounds(q) or m.is_solid(q) or m.wall_at(q) >= 0:
					ok = false
					break
			for s in spots:
				var v := (s - at).rotated(-ang)
				ok = ok and not (absf(v.x) < 62.0 and absf(v.y) < 26.0)
			if not ok:
				continue
			var sc := far
			for k in 30:
				var q := m.cell_of(at) + Vector2i(1, 1) * (floori(k / 5.0) + 2) + Vector2i(1, -1) * (k % 5 - 2)
				if m.in_bounds(q) and m.is_solid(q):
					sc += 1.5
			if sc < bs:
				bs = sc
				best = at
	return best if bs < INF else raid.free_pos_near(p)


func _say(text: String, col: Color) -> void:
	log_lines.append(text)
	if raid.hud and raid.hud.has_method("notify"):
		raid.hud.notify(text, col)


# ------------------------------------------------------------------ helpers
func _road_point_near(p: Vector2) -> Vector2:
	var best := p
	var bd := INF
	for pts in raid.map.roads:
		for i in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
			var d := q.distance_to(p)
			if d < bd:
				bd = d
				best = q
	return best


func _inside(p: Vector2, margin := 64.0) -> Vector2:
	var sz := raid.map.px_size()
	return p.clamp(Vector2(margin, margin), sz - Vector2(margin, margin))


func _poi_road_points() -> Array:
	var cands: Array = []
	for poi in _pois():
		var rc: Rect2i = poi.rect
		var c := Vector2(rc.get_center()) * MapData.CELL
		var q := _road_point_near(c)
		cands.append(_inside(q if q.distance_to(c) < 360.0 else c + (q - c).normalized() * 40.0))
	return cands


## Road points next to POIs, chained nearest-first; the first point is far from `away`.
func _route(n: int, away: Vector2) -> Array:
	var cands := _poi_road_points()
	if cands.size() < 2:
		return []
	cands.sort_custom(func(a, b): return a.distance_to(away) > b.distance_to(away))
	var first: Vector2 = cands[rng.randi() % mini(3, cands.size())]
	cands.erase(first)
	return _chain(raid.free_pos_near(first), cands, n)


func _chain(first: Vector2, cands: Array, n: int) -> Array:
	var route: Array = [first]
	var left: Array = cands.duplicate()
	while route.size() < n and not left.is_empty():
		var last: Vector2 = route[-1]
		left.sort_custom(func(a, b): return a.distance_to(last) < b.distance_to(last))
		var nx: Vector2 = left[rng.randi() % mini(2, left.size())]
		left.erase(nx)
		route.append(raid.free_pos_near(nx))
	return route


## Institute deserters (gas masks, heavy vests, a faction of their own) guard some radiation zones,
## walking a slow loop around the edge.
func _deserters() -> void:
	if town:
		return      # the garrison looks after its own hot spot
	for z in raid.map.rad_zones:
		if z.get("rail_hazard", false):
			continue # keep the radiation and local guards, not a second armoured squad
		if rng.randf() > 0.6 + 0.15 * (World.threat() - 1):
			continue
		var c: Vector2 = z.pos
		var rr: float = z.r + 34.0
		var a0 := rng.randf() * TAU
		var route: Array = []
		for k in 5:
			route.append(raid.free_pos_near(c + Vector2.from_angle(a0 + k * TAU / 5.0) * rr))
		var sq := _squad(["deserter", "deserter"] if rng.randf() < 0.65 else ["deserter", "deserter", "deserter"], route[0], route)
		for i in sq.size():
			sq[i].equip(["kr7", "vsk", "toz12"][i % 3], true, raid._enemy_mods(["kr7", "vsk", "toz12"][i % 3], "deserter"))
		log_lines.append("deserters at zone %s: %d" % [str(Vector2i(c)), sq.size()])


func _squad(kinds: Array, at: Vector2, route: Array) -> Array:
	var g := next_group
	next_group += 1
	var out: Array = []
	var lead: Raider = null
	for i in kinds.size():
		var kind: String = kinds[i]
		var wid: String = GUNS[rng.randi() % GUNS.size()]
		if kind == "warden":
			wid = ["kr7", "vsk", "mr3", "toz12"][i % 4]
		elif kind == "raider_elite":
			wid = "kr7"
		var a: Raider = raid.spawn_ai(kind, raid.free_pos_near(at + Vector2(i * 14 - 14, (i % 2) * 14 - 7)), g, wid)
		a.route = route
		a.route_i = 0
		if lead == null:
			lead = a
			a.idle_wait = rng.randf_range(0.5, 2.5)
		else:
			a.leader = lead
			a.follow_off = Vector2(-22.0 * ((i + 1) / 2), 15.0 if i % 2 == 1 else -15.0)
		out.append(a)
	return out


# ------------------------------------------------------------------ events
## Places a squad may walk to. In the town nobody strolls into the institute.
func _pois() -> Array:
	if not town:
		return raid.map.pois
	var inst := Rect2i()
	for p in raid.map.pois:
		if p.name == "白塔研究所":
			inst = p.rect
	return raid.map.pois.filter(func(p): return not inst.grow(2).intersects(p.rect))


func _threat_extras() -> void:
	if town and Story.ending() != "":      # the streets are quieter now: looters come for what is left
		for poi in _pois():
			if rng.randf() < 0.4:
				var q := raid.free_pos_near(Vector2(poi.rect.get_center()) * MapData.CELL)
				var g := next_group
				next_group += 1
				for i in rng.randi_range(2, 3):
					raid.spawn_ai("raider_elite" if i == 2 else RAIDERS[rng.randi() % 3], raid.free_pos_near(q + Vector2(i * 18 - 18, 12)), g,
						GUNS[rng.randi() % GUNS.size()])
	if World.threat() < 3:
		return
	if town:
		for poi in _pois():
			if rng.randf() < 0.5:
				for i in 2:
					raid.spawn_ai("mutant", raid.free_pos_near(Vector2(poi.rect.get_center()) * MapData.CELL + Vector2(i * 20, 8)), 400 + raid.map.pois.find(poi))
		return
	for poi in raid.map.pois:
		if rng.randf() < 0.5:
			var rc: Rect2i = poi.rect
			var c := Vector2(rc.get_center()) * MapData.CELL
			raid.spawn_ai(RAIDERS[rng.randi() % 3], raid.free_pos_near(c), 400 + raid.map.pois.find(poi),
				GUNS[rng.randi() % GUNS.size()])


func _spawn_patrol() -> void:
	var route := _route(rng.randi_range(3, 4), raid.player.global_position)
	if route.size() < 2:
		return
	var kinds: Array = []
	for i in rng.randi_range(2, 3):
		kinds.append(RAIDERS[rng.randi() % 3])
	_squad(kinds, route[0], route)
	if Base.level("radio") >= 2 and World.has("patrol"):
		for p in route:
			raid.add_marker(p, "", Color8(200, 110, 90), "dot")


func _reinforce_setup() -> void:
	var pois: Array = _pois().duplicate()
	if pois.is_empty():
		return
	var pp := raid.player.global_position
	pois.sort_custom(func(a, b): return Vector2(a.rect.get_center()).distance_to(pp / 16.0) > Vector2(b.rect.get_center()).distance_to(pp / 16.0))
	var poi: Dictionary = pois[rng.randi() % mini(3, pois.size())]
	var rc: Rect2i = poi.rect
	var c := raid.free_pos_near(Vector2(rc.get_center()) * MapData.CELL)
	var g := next_group
	next_group += 1
	raid.spawn_ai("raider_elite", c, g, "kr7")
	for i in 2:
		raid.spawn_ai(RAIDERS[rng.randi() % 3], raid.free_pos_near(c + Vector2(20 - i * 40, 16)), g, GUNS[rng.randi() % GUNS.size()])
	reinf = {"at": rng.randf_range(170.0, 300.0), "pos": c, "name": poi.name, "done": false}
	if Base.level("radio") >= 2:
		raid.add_marker(c, "集结点", RED_MARK)


func _reinforce_arrive() -> void:
	var sz := raid.map.px_size()
	var c: Vector2 = reinf.pos
	var edges := [Vector2(c.x, 70), Vector2(c.x, sz.y - 70), Vector2(70, c.y), Vector2(sz.x - 70, c.y)]
	edges.sort_custom(func(a, b): return a.distance_to(c) < b.distance_to(c))
	var from: Vector2 = edges[0]
	if from.distance_to(raid.player.global_position) < 400.0:
		from = edges[1]
	_squad(["raider_elite", RAIDERS[rng.randi() % 3], RAIDERS[rng.randi() % 3]], from, [raid.free_pos_near(from), c])
	_say("无线电：掠夺者的增援正在赶往%s。" % reinf.name, RED_MARK)
	Sfx.ui("radio", -6.0)


func _migration() -> void:
	var sz := raid.map.px_size()
	var pp := raid.player.global_position
	var horiz := rng.randf() < 0.5
	var a := Vector2(140, rng.randf_range(sz.y * 0.25, sz.y * 0.75)) if horiz else Vector2(rng.randf_range(sz.x * 0.25, sz.x * 0.75), 140)
	var b := Vector2(sz.x - 140, rng.randf_range(sz.y * 0.25, sz.y * 0.75)) if horiz else Vector2(rng.randf_range(sz.x * 0.25, sz.x * 0.75), sz.y - 140)
	if a.distance_to(pp) < b.distance_to(pp):
		var tmp := a
		a = b
		b = tmp
	for k in 2:
		var g := 600 + k
		var base := raid.free_pos_near(a + Vector2(rng.randf_range(-160, 160), rng.randf_range(-160, 160)))
		var hs: Array = []
		for i in 5 if town else 3:
			var h: Hound = raid.spawn_ai("mutant" if town else "hound", raid.free_pos_near(base + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))), g)
			h.errand = true
			hs.append(h)
		packs.append({"hounds": hs, "from": a, "dest": b + Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200))})
	if Base.level("radio") >= 2:
		raid.add_marker(a, "游荡者群" if town else "兽群", ORANGE)


func _update_packs() -> void:
	for pk in packs:
		var alive := 0
		var ctr := Vector2.ZERO
		for h in pk.hounds:
			if is_instance_valid(h) and not h.dead:
				alive += 1
				ctr += h.home
		if alive == 0:
			continue
		ctr /= alive
		if ctr.distance_to(pk.dest) < 120.0:
			var tmp: Vector2 = pk.from
			pk.from = pk.dest
			pk.dest = tmp
		for h in pk.hounds:
			if is_instance_valid(h) and not h.dead and h.state == Hound.S.WANDER:
				h.home = raid.free_pos_near(h.home.move_toward(pk.dest, 85.0))
				h.wander_target = h.home


## A friendly squad walks in along a road from the map edge and sweeps a few POIs.
func _wardens() -> void:
	var ends: Array = []
	for pts in raid.map.roads:
		ends.append(_inside(pts[0], 90.0))
		ends.append(_inside(pts[-1], 90.0))
	if ends.is_empty():
		return
	var pp := raid.player.global_position
	ends.sort_custom(func(a, b): return a.distance_to(pp) < b.distance_to(pp))
	var start := raid.free_pos_near(ends[mini(1, ends.size() - 1)] if rng.randf() < 0.6 else ends[-1])
	var route := _chain(start, _poi_road_points(), 4)
	_squad(["warden", "warden", "warden", "warden"], start, route)


# ------------------------------------------------------------------ supply drop
## An open spot (road side or clearing) 350-1000 px from the player, so the red smoke is visible.
func _drop_spot() -> Vector2:
	var pp := raid.player.global_position
	var map: MapData = raid.map
	for i in 200:
		var a := rng.randf() * TAU
		var p := _inside(pp + Vector2.from_angle(a) * rng.randf_range(350.0, 1000.0), 160.0)
		if i < 120:
			# prefer the roadside: trees keep away from roads
			var q := _road_point_near(p)
			if q.distance_to(p) < 400.0:
				p = _inside(q + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 20.0), 160.0)
		var c := map.cell_of(p)
		var ok := true
		var rr := 3 if i < 160 else 2
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if map.is_solid(c + Vector2i(dx, dy)) or map.wall_at(c + Vector2i(dx, dy)) >= 0:
					ok = false
		if ok and map.cell_center(c).distance_to(pp) > 300.0:
			return map.cell_center(c)
	return raid.free_pos_near(_inside(pp + Vector2(500, 0)))


func _update_drop(delta: float) -> void:
	match drop.state:
		"wait":
			if t >= drop.at:
				drop.pos = _drop_spot()
				drop.h = 13.0
				drop.state = "fall"
				drop.smoke_t = 0.0
				Sfx.ui("plane", -3.0)
				_say("空投！运输机在%s上空投下了一个物资箱。" % ("镇子" if town else "林区"), ORANGE)
				raid.add_marker(drop.pos, "空投", ORANGE)
				if raid.view3d:
					drop.model = raid.view3d.airdrop_model(drop.pos, drop.h)
					var pp := raid.player.global_position
					var dir: Vector2 = (drop.pos - pp).normalized() if drop.pos.distance_to(pp) > 10.0 else Vector2.RIGHT
					raid.view3d.plane_shadow(pp - dir * 900.0, drop.pos + dir * 1600.0, 5.5)
		"fall":
			drop.h = max(0.0, drop.h - delta * 1.35)
			if drop.get("model") and is_instance_valid(drop.model):
				raid.view3d.airdrop_update(drop.model, drop.h, t)
			if drop.h <= 0.0:
				_land()
		"landed":
			drop.smoke_t -= delta
			if drop.smoke_t <= 0.0:
				drop.smoke_t = 0.09
				raid.fx.smoke(drop.pos + Vector2(10, 4), Color(0.95, 0.3, 0.22, 0.55), 1, Vector2(6, -52), 2.0)


func _land() -> void:
	drop.state = "landed"
	var pos: Vector2 = drop.pos
	Sfx.play("drop_land", pos, 2.0, 0.0)
	raid.fx.dust(pos, 14, Color(0.6, 0.55, 0.45, 0.6))
	var inv := Inventory.new(6, 4, "空投箱")
	inv.add("drop_manifest", 1)
	for l in Items.roll_loot("airdrop", rng.randi_range(4, 6), rng):
		inv.add(l.id, l.n, l.get("data", {}))
	var b := LootBox.new()
	b.setup("", "airdrop", inv)
	b.title = "空投箱"
	b.position = pos + Vector2(0, 6)
	raid.world.add_child(b)
	raid.boxes.append(b)
	var body := StaticBody2D.new()
	body.collision_layer = Actor.LAYER_SOLID | Actor.LAYER_BULLET
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(18, 14)
	cs.shape = rs
	cs.set_meta("mat", "wood")
	cs.set_meta("top", 1.1)
	body.position = pos
	body.add_child(cs)
	raid.add_child(body)
	# the closest raiders come to claim it (squad leaders bring their followers)
	var cands: Array = []
	for e in raid.enemies:
		if e is Raider and e.team == 1 and not e.dead and e.leader == null and e.state != Raider.S.COMBAT:
			if e.global_position.distance_to(pos) < 1300.0:
				cands.append(e)
	cands.sort_custom(func(a, b): return a.global_position.distance_to(pos) < b.global_position.distance_to(pos))
	var n := 0
	for e in cands.slice(0, 5):
		e.home = raid.free_pos_near(pos + Vector2(rng.randf_range(-70, 70), rng.randf_range(-50, 50)))
		e.route = []
		e.alerted(e.home)
		n += 1
	log_lines.append("drop landed, raiders converging: %d" % n)
