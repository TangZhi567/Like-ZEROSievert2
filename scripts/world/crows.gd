class_name Crows
extends Node
## Crow flocks in clearings and along roads. They peck about until something comes close (anyone
## walking up, the player sprinting from further off) or a loud noise goes off nearby; then the flock
## takes off cawing - and the racket makes raiders close by come and look. A scared flock settles
## somewhere else a minute later, out of the player's sight. Drawn by View3D._draw_crows().

const SCARE_R := 64.0        # walking / sneaking up
const SCARE_RUN := 120.0     # sprinting
const ALERT_R := 260.0       # the racket draws raiders within this radius

var raid: Node
var rng := RandomNumberGenerator.new()
var flocks: Array = []       # {pos: Vector2, state: "ground" / "gone", t}
var birds: Array = []        # {flock, pos, z (px above ground), vel, vz, fly, phase, face, peck, hop, t, delay, cruise, dead}
var spots: Array = []        # clearings a flock can settle in
var check_t := 0.0
var busy: Array = []         # the birds somebody could see move


func spawn(seed_: int) -> void:
	rng.seed = seed_ + 913
	var m: MapData = raid.map
	var cell := 64.0
	var trees := {}
	for pr in m.props:
		if str(pr.kind) == "tree":
			var k := Vector2i((pr.pos as Vector2) / cell)
			trees[k] = int(trees.get(k, 0)) + 1
	var size: Vector2 = m.px_size()
	for i in 500:
		var p := Vector2(rng.randf_range(160.0, size.x - 160.0), rng.randf_range(160.0, size.y - 160.0))
		if m.is_solid(m.cell_of(p)):
			continue
		var k := Vector2i(p / cell)
		var n := 0
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				n += int(trees.get(k + Vector2i(dx, dy), 0))
		if n > 1:
			continue
		var ok := true
		for s in spots:
			if (s as Vector2).distance_to(p) < 260.0:
				ok = false
				break
		if ok:
			spots.append(p)
	var placed := 0
	for s in spots:
		if placed >= 8:
			break
		if (s as Vector2).distance_to(m.player_spawn) < 450.0:
			continue
		_land(s)
		placed += 1


func _land(p: Vector2) -> Dictionary:
	var f := {"pos": p, "state": "ground", "t": 0.0}
	flocks.append(f)
	for i in rng.randi_range(4, 8):
		birds.append({"flock": f, "pos": p + Vector2(rng.randf_range(-28, 28), rng.randf_range(-18, 18)),
			"z": 0.0, "vel": Vector2.ZERO, "vz": 0.0, "fly": false, "phase": rng.randf() * TAU,
			"face": 1.0 if rng.randf() < 0.5 else -1.0, "peck": 0.0, "hop": 0.0, "t": rng.randf_range(0.2, 2.0),
			"delay": 0.0, "cruise": 0.0, "dead": false})
	return f


## Loud noise (shots, explosions): every flock within the radius takes off.
func on_noise(pos: Vector2, radius: float) -> void:
	if radius < 60.0:
		return
	for f in flocks:
		if f.state == "ground" and (f.pos as Vector2).distance_to(pos) < radius * 0.8:
			scare(f, pos, false)


## alert: the racket draws raiders nearby (not when a louder noise scared them anyway).
func scare(f: Dictionary, from: Vector2, alert := true) -> void:
	if f.state != "ground":
		return
	f.state = "gone"
	f.t = rng.randf_range(45.0, 80.0)
	var fp: Vector2 = f.pos
	var away := (fp - from).normalized()
	if away == Vector2.ZERO:
		away = Vector2.from_angle(rng.randf() * TAU)
	for b in birds:
		if b.flock != f:
			continue
		b.fly = true
		b.delay = rng.randf() * 0.3
		b.vel = away.rotated(rng.randf_range(-0.7, 0.7)) * rng.randf_range(60.0, 95.0)
		b.vz = rng.randf_range(40.0, 65.0)
		b.cruise = rng.randf_range(60.0, 110.0)
		b.t = 0.0
	_pick()
	Sfx.play("wings", fp, -3.0, 0.1)
	for i in 3:
		get_tree().create_timer(0.08 + i * rng.randf_range(0.2, 0.45), false).timeout.connect(func():
			Sfx.play("crow", fp + Vector2(rng.randf_range(-40, 40), -30), -5.0, 0.12))
	if alert:
		raid.make_noise(fp, ALERT_R, self)


func _resettle(f: Dictionary) -> void:
	var p: Player = raid.player
	var opts: Array = []
	for s in spots:
		var sp: Vector2 = s
		if p and sp.distance_to(p.global_position) < 520.0:
			continue
		var taken := false
		for g in flocks:
			if g != f and g.state == "ground" and (g.pos as Vector2).distance_to(sp) < 200.0:
				taken = true
				break
		if not taken:
			opts.append(sp)
	if opts.is_empty():
		f.t = 20.0
		return
	f.state = "done"
	_land(opts[rng.randi() % opts.size()])


func _physics_process(delta: float) -> void:
	if raid == null or raid.state != "play":
		return
	check_t -= delta
	if check_t <= 0.0:
		check_t = 0.1
		_check_threats()
	for f in flocks:
		if f.state == "gone":
			f.t -= delta
			if f.t <= 0.0:
				_resettle(f)
	for b in busy:
		if b.fly:
			if b.delay > 0.0:
				b.delay -= delta
				continue
			b.t += delta
			b.phase += delta * (26.0 if b.z < b.cruise * 0.8 else 15.0)
			b.pos += b.vel * delta
			b.vel = (b.vel as Vector2).move_toward((b.vel as Vector2).normalized() * 150.0, 40.0 * delta)
			b.z = minf(b.z + b.vz * delta, b.cruise)
			if b.t > 9.0:
				b.dead = true
		else:
			b.t -= delta
			b.peck = maxf(0.0, b.peck - delta)
			b.hop = maxf(0.0, b.hop - delta)
			if b.hop > 0.0:
				b.pos += b.vel * delta
				b.z = sin(b.hop / 0.22 * PI) * 3.0
			else:
				b.z = 0.0
			if b.t <= 0.0:
				b.t = rng.randf_range(0.4, 2.2)
				if rng.randf() < 0.35:
					b.hop = 0.22
					var home: Vector2 = b.flock.pos
					var v := Vector2.from_angle(rng.randf() * TAU) * 40.0 + (home - (b.pos as Vector2)) * 0.8
					b.vel = v.limit_length(60.0)
					if absf(v.x) > 1.0:
						b.face = signf(v.x)
				else:
					b.peck = 0.3
	for b in busy:
		if b.dead:
			birds = birds.filter(func(x): return not x.dead)
			_pick()
			break
	for f in flocks:
		if f.state == "done":
			flocks = flocks.filter(func(x): return x.state != "done")
			break


func _pick() -> void:
	var pp: Vector2 = raid.player.global_position if raid.player else Vector2.INF
	busy = birds.filter(func(b): return b.fly or (b.pos as Vector2).distance_squared_to(pp) < 500.0 * 500.0)


func _check_threats() -> void:
	_pick()
	var p: Player = raid.player
	for f in flocks:
		if f.state != "ground":
			continue
		var fp: Vector2 = f.pos
		if p and not p.dead and not p.process_mode == Node.PROCESS_MODE_DISABLED:
			var d := p.global_position.distance_to(fp)
			if d < (SCARE_RUN if p.sprinting else SCARE_R):
				scare(f, p.global_position)
				raid.hint("crows", "乌鸦被你惊飞了——附近的人会过来看看。慢慢走，别冲过去。")
				continue
		for e in raid.around(fp):
			if is_instance_valid(e) and not e.dead and (e.global_position as Vector2).distance_to(fp) < 56.0:
				scare(f, e.global_position, false)
				break
