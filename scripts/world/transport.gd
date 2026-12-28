extends Node
## Raid-local transport. No edits to navigation, terrain or save format.
const Models = preload("res://scripts/view3d/transport.gd")
const C := MapData.CELL
# From the bike centre to the outside edge of a tyre, rounded up.
const BIKE_END := 1.0 * C
const NAMES := {"bike": "自行车", "boat": "木划艇", "cart": "铁路手摇车"}
const SPEED := {"bike": 160.0, "boat": 82.0, "cart": 192.0}
const SOUND := {"bike": "step_gravel", "boat": "step_water", "cart": "step_metal"}
const RANGE := {"bike": 100.0, "boat": 72.0, "cart": 350.0}
var raid: Raid
var m: MapData
var p: Player
var fleet: Array[Dictionary] = []
var active := {}
var track := Rect2()
var rail_exit := {}
var cargo_value := 0
var phase := 0.0
var reverse_steps := 0.0
var backing := false
var _old_heading := Vector2.RIGHT
var _old_phase := 0.0
var _old_steps := 0.0
var draw_heading := Vector2.RIGHT
var draw_phase := 0.0
var draw_steps := 0.0
const BACK_SPEED := 22.4  # 1.4 m/s, pushing off the ground
const STEP_CYCLE := 0.96 * C
var pulse := 0.0
var wake_distance := 0.0
var region_id := 0


func setup(r: Raid) -> void:
	raid = r
	m = r.map
	p = r.player
	region_id = raid._piece(m.cell_of(m.player_spawn))
	if not raid.is_hub():
		_waterway()
		_siding()
		return
	var start := m.cell_of(m.player_spawn)
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
		if _land(start + d) and _land(start + d * 2):
			_add("bike", m.cell_center(start + d * 2))
			break
	if fleet.is_empty():
		_add("bike", m.player_spawn)


func _land(c: Vector2i) -> bool:
	return not m.is_solid(c) and raid._piece(c) == region_id and m.get_t(c.x * 2, c.y * 2) != MapData.T.WATER


func _water(c: Vector2i) -> bool:
	return m.get_t(c.x * 2, c.y * 2) == MapData.T.WATER and m.wall_at(c) < 0


func _bank(pos: Vector2) -> Vector2:
	var c := m.cell_of(pos)
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var island := m.places.has("island") and m.cell_center(c + d).distance_to(m.places.island) < 7 * C
		if _land(c + d) or (island and not m.is_solid(c + d)):
			return m.cell_center(c + d)
	return Vector2.INF


# Select a reachable shore on the largest four-connected patch of water.
func _waterway() -> void:
	if m.places.has("boathouse"):
		_add("boat", m.places.boathouse)
		fleet.back().dir = Vector2.DOWN
		_sync(fleet.back())
		if raid.view3d:
			Models.landing(raid.view3d, m.places.boathouse, false)
			Models.landing(raid.view3d, m.places.island, true)
		raid.add_marker(m.places.island, "湖心补给", Color8(210, 226, 194), "island")
		return
	var seen := {}
	var best := 500
	var dock := Vector2.INF
	var i := m.terrain.find(MapData.T.WATER)
	while i >= 0:
		var c := Vector2i((i % (m.cw * 2)) / 2, i / (m.cw * 4))
		i = m.terrain.find(MapData.T.WATER, i + 1)
		if seen.has(c) or not _water(c):
			continue
		var cells: Array[Vector2i] = [c]
		seen[c] = true
		var k := 0
		var shore := Vector2.INF
		while k < cells.size():
			var a := cells[k]
			k += 1
			var pos := m.cell_center(a)
			if _bank(pos).is_finite() and pos.distance_to(m.player_spawn) < shore.distance_to(m.player_spawn):
				shore = pos
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				if not seen.has(a + d) and _water(a + d):
					cells.append(a + d)
					seen[a + d] = true
		if shore.is_finite() and cells.size() > best and cells.any(func(q): return m.cell_center(q).distance_to(shore) > 40 * C):
			best = cells.size()
			dock = shore
	if dock.is_finite():
		_add("boat", dock)


# A logging spur must be clear on both sides of the centre line.
func _siding() -> void:
	var yard := m.player_spawn / C
	for poi in m.pois:
		if poi.name == "货运站":
			yard = Vector2(poi.rect.get_center())
	var score := -INF
	for y in range(3, m.ch - 3):
		var begin := 3
		for x in range(3, m.cw - 2):
			var q := Vector2i(x, y)
			if x < m.cw - 3 and _land(q) and _land(q + Vector2i.UP) and _land(q + Vector2i.DOWN) and m.get_t(x * 2, y * 2) != MapData.T.WOOD:
				continue
			var length := x - begin
			var value := length - Vector2((begin + x) * 0.5, y).distance_to(yard) * 0.45
			if length >= 16 and value > score:
				score = value
				track = Rect2(m.cell_center(Vector2i(begin, y)), Vector2((length - 1) * C, 0))
			begin = x + 1
	if track.size.x > 0:
		_add("cart", track.position + Vector2(2 * C, 0))
		rail_exit = {"pos": track.end - Vector2(C, 0), "name": "林场货运线", "r": 22.0}
		raid.add_marker(rail_exit.pos, "手摇车撤离", Color8(124, 221, 147), "rail_exit")
		if raid.view3d:
			Models.track(raid.view3d, track)


func _add(kind: String, pos: Vector2) -> void:
	var box := LootBox.new()
	box.setup("", "cargo", Inventory.new(3 if kind == "bike" else 5, 2 if kind == "bike" else 3))
	box.title = NAMES[kind] + "货架"
	box.searched = true
	add_child(box)
	raid.add_marker(pos, NAMES[kind], Color8(111, 221, 205), "ride")
	var v := {"kind": kind, "pos": pos, "dir": Vector2.RIGHT, "hp": 100, "box": box, "pin": raid.markers.back()}
	fleet.append(v)
	if raid.view3d:
		v.model = Models.build(raid.view3d, kind)
	_sync(v)


func _sync(v: Dictionary, position_model := true) -> void:
	v.pin.pos = v.pos
	v.box.global_position = v.pos
	if position_model and v.has("model"):
		Models.sync(v, v.get("phase", 0.0))


func nearby() -> Dictionary:
	if not active.is_empty():
		return active
	var best := {}
	var dist := 36.0
	for v in fleet:
		var d := p.global_position.distance_to(v.pos)
		if d < dist and raid.line_of_fire(p.global_position, v.pos) and (v.kind == "boat" or raid.line_of_sight(p.global_position, v.pos)):
			best = v
			dist = d
	return best


func toggle() -> void:
	if not active.is_empty():
		if active.kind == "boat":
			var bank := _bank(active.pos)
			if not bank.is_finite():
				raid.hud.toast("请先靠岸，再按 Q 下船")
				return
			p.global_position = bank
		else:
			# Step clear of the frame if either side is reachable without crossing a collider.
			var side: Vector2 = active.dir.orthogonal() * (18.0 if active.kind == "cart" else 13.0)
			for offset: Vector2 in [side, -side]:
				if _land(m.cell_of(active.pos + offset)) and not p.move_and_collide(offset, true):
					p.global_position = active.pos + offset
					break
		if active.kind == "cart":
			raid.extract_progress = 0.0
		if not active.box.inv.items.is_empty():
			raid.hud.toast("货物留在载具里，随车撤离或取回背包")
		_sync(active)
		active = {}
		backing = false
		p._step_to = Vector2.INF
		p.velocity = Vector2.ZERO
		return
	var v := nearby()
	if v.is_empty():
		return
	if (p.weapon and p.weapon.is_reloading()) or p.use_timer > 0.0 or (raid.story and not raid.story.task.is_empty()):
		raid.hud.toast("先完成当前操作")
		return
	active = v
	p._step_to = Vector2.INF
	p.global_position = v.pos
	p.velocity = Vector2.ZERO
	p.knock = Vector2.ZERO
	p.sprinting = false
	p.aiming = false
	phase = v.get("phase", 0.0)
	_old_phase = phase
	draw_phase = phase
	reverse_steps = 0.0
	_old_steps = 0.0
	draw_steps = 0.0
	_old_heading = v.dir
	draw_heading = v.dir
	backing = false
	pulse = 0.0
	wake_distance = 0.0
	match v.kind:
		"cart": raid.hud.toast("按 D 沿轨道向右下方行驶，停在绿色标记处 6 秒可撤离")
		"boat": raid.hud.toast("沿水道往南，湖心岛有补给 · 靠岸按 Q 下船" if m.places.has("island") else "WASD 划船 · 靠岸按 Q 下船")


func repair() -> void:
	if active.is_empty() or active.hp >= 100:
		return
	for inv in Game.carried_invs():
		if inv.take("scrap", 1) > 0:
			active.hp = mini(100, active.hp + 50)
			raid.hud.toast("消耗 1 废金属，耐久恢复至 %d" % active.hp)
			return
	raid.hud.toast("维修需要背包中有 1 份废金属")


func drive(mv: Vector2, dt: float, reverse := false) -> void:
	var v := active
	var speed: float = SPEED[v.kind] * (0.4 if v.hp <= 0 else 1.0)
	_old_heading = v.dir
	_old_phase = phase
	_old_steps = reverse_steps
	if not p.input_enabled or raid.state != "play":
		p.velocity = Vector2.ZERO
		mv = Vector2.ZERO
	if v.kind == "cart":
		mv = Vector2(signf(mv.x) if absf(mv.x) > 0.1 else 0.0, 0)
	# Brake through zero before going the other way. Never steer from
	# collision slide or coasting velocity, which could flip the model.
	var along := p.velocity.dot(_old_heading)
	var drive_speed := mv.length() * speed
	var brake := 480.0 if v.kind == "bike" else 380.0
	if mv.is_zero_approx():
		drive_speed = 0.0
	elif v.kind == "bike":
		if reverse:
			drive_speed = -BACK_SPEED
		elif along >= -0.01:
			v.dir = Vector2.from_angle(rotate_toward(_old_heading.angle(), mv.angle(), dt * 4.5))
			drive_speed *= clampf(1.0 - absf(v.dir.angle_to(mv)) * 0.65, 0.1, 1.0)
	elif v.kind == "cart":
		drive_speed = mv.x * speed
	elif mv.normalized().dot(_old_heading) < -0.86:
		drive_speed = -speed * 0.55
	elif along >= -0.01:
		v.dir = Vector2.from_angle(rotate_toward(_old_heading.angle(), mv.angle(), dt * 3.4))
	if along * drive_speed < 0:
		drive_speed = 0.0
	along = move_toward(along, drive_speed, dt * (brake if drive_speed == 0.0 else 255.0))
	p.velocity = v.dir * along
	p.knock = Vector2.ZERO
	var old: Vector2 = v.pos
	if v.kind == "bike":
		p.move_and_slide()
		# The walker's foot collider stops the rider, but the wheel projects
		# another metre along the road. Leave room to turn and dismount.
		var gate := raid.camp_gate
		if gate.has_area() and absf(p.global_position.x - gate.get_center().x) <= gate.size.x * 0.5 + BIKE_END:
			if old.y < gate.position.y and p.global_position.y > gate.position.y - BIKE_END:
				p.global_position.y = gate.position.y - BIKE_END
				p.velocity.y = minf(p.velocity.y, 0.0)
		if raid.is_indoors(p.global_position) or _water(m.cell_of(p.global_position)):
			p.global_position = old
			p.velocity = Vector2.ZERO
	elif v.kind == "cart":
		p.global_position.x = clampf(old.x + p.velocity.x * dt, track.position.x + C, track.end.x - C)
	else:
		# Separate axes allow sliding along shore without cutting dry corners.
		for axis in 2:
			var next := p.global_position
			next[axis] += p.velocity[axis] * dt
			if _water(m.cell_of(next)):
				p.global_position = next
			else:
				p.velocity[axis] = 0.0
	v.pos = p.global_position
	var travel := p.global_position - old
	var signed_distance := travel.dot(v.dir)
	backing = signed_distance < -0.001
	if travel.length() > 0.001:
		if v.kind == "boat":
			wake_distance += travel.length()
			if wake_distance > 10.0:
				wake_distance -= 10.0
				_wake(v)
		phase += signed_distance / (9.0 if v.kind == "bike" else 18.0)
		if backing and v.kind == "bike":
			reverse_steps -= signed_distance / STEP_CYCLE
		pulse -= travel.length()
		if pulse <= 0:
			pulse = STEP_CYCLE * 0.5 if backing and v.kind == "bike" else (48.0 if v.kind != "boat" else 62.0)
			raid.make_noise(v.pos, RANGE[v.kind], p)
			Sfx.play(SOUND[v.kind], v.pos, -9.0 if v.kind == "cart" else -16.0, 0.08, 0.82)
	else:
		p.velocity = Vector2.ZERO
	v["phase"] = phase
	# The render pass moves bike and rider as a pair, never advance one
	# before the other during a physics tick.
	_sync(v, false)


func render(offset: Vector2) -> void:
	if active.is_empty() or not active.has("model"):
		return
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	draw_phase = lerpf(_old_phase, phase, f)
	draw_steps = lerpf(_old_steps, reverse_steps, f)
	draw_heading = _old_heading.slerp(active.dir, f)
	Models.sync(active, draw_phase, offset, draw_heading)


func _wake(v: Dictionary) -> void:
	var heading: Vector2 = -v.dir if backing else v.dir
	for side in [-1, 1]:
		var point: Vector2 = v.pos - heading * 11.0 + heading.orthogonal() * side * 8.0
		if _water(m.cell_of(point)):
			raid.fx.rings.append({"pos": point - Vector2(0, 8), "col": Color(0.70, 0.88, 0.83, 0.29), "wake": heading.orthogonal() * side,
				"r": 10.0, "t": 0.78, "max": 0.78})


func unload() -> bool:
	if active.is_empty() or active.box.inv.items.is_empty():
		return true
	var copy := Inventory.from_dict(Game.stash.to_dict())
	for it in active.box.inv.items:
		if not copy.add_item(it.duplicate(true)):
			raid.hud.toast("仓库空间不足，请取回货架物资或下车撤离")
			return false
	cargo_value = active.box.inv.value()
	Game.stash.items = copy.items
	Game.stash.changed.emit()
	active.box.inv.items.clear()
	return true
