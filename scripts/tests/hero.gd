extends "res://scripts/tests/lab.gd"
## The player's own figure on the stage of the model lab.
##   tools/run_test.ps1 -Scenario hero -UserArgs "--start=none --lab=turn"
##   turn   from eight sides, close    game   at the size of the game beside other people    moves   states and cloth
##   gear   every armour and pack      face   head and chest                                  frames  cloth at 20..240 frames a second

const RIGHT := Vector3(0.7071, 0, -0.7071)      # on the screen
const NEAR := Vector3(0.7071, 0, 0.7071)        # toward the viewer


func settle(all: Array, n := 60, dt := 1.0 / 60.0) -> void:
	for k in n:
		for r: Rig3D in all:
			r.update(dt)
			r.paint(0.0)
	await AutoTest.frames(2)


func man(p: Vector3, yaw: float, opt := {}, gun := "kr7", stance := Rig3D.READY) -> Rig3D:
	var r := _mannequin("player", p, yaw, gun)
	r.wear(opt)
	r.stance = stance
	return r


func gear() -> Dictionary:
	return {"armor": arg("armor", ""), "pack": arg("pack", "big")}


func lab_turn() -> void:
	var all: Array = []
	for i in 8:
		all.append(man(RIGHT * ((i % 4) - 1.5) * 1.35 + NEAR * ((i / 4) * 2.6 - 1.3), 0.785 + i * PI / 4.0, gear(), arg("gun", "kr7")))
	await settle(all)
	look(off + Vector3(0, 0.75, 0), 15.0, -47.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("all")
	for row in 2:
		for half in 2:
			look(off + Vector3(0, 0.95, 0) + NEAR * (row * 2.6 - 1.3) + RIGHT * (half * 2.7 - 1.35), 5.6, -18.0)
			await AutoTest.seconds(0.2)
			await AutoTest.shot("side%d" % (row * 2 + half))


func lab_face() -> void:
	var r := man(Vector3.ZERO, 0.785 + 0.35, gear(), arg("gun", "kr7"))
	await settle([r])
	cam.near = 0.2
	for i in 4:
		r.face = 0.785 + [0.3, -0.75, 1.9, 3.4][i]
		await settle([r], 40)
		look(off + Vector3(0, 1.42, 0), 2.3, -14.0)
		await AutoTest.frames(4)
		await AutoTest.shot("head%d" % i)
		look(off + Vector3(0, 0.75, 0), 3.2, -16.0)
		await AutoTest.frames(4)
		await AutoTest.shot("body%d" % i)


func lab_game() -> void:
	var kinds := ["raider_a", "raider_elite", "deserter", "guard", "trader", "raider_c", "boss_crow", "scientist"]
	var all: Array = []
	for i in kinds.size():
		var r := _mannequin(kinds[i], RIGHT * ((i % 4) * 1.9 - 1.9 * 1.5 + (0.95 if i > 3 else 0.0)) + NEAR * ((i / 4) * 3.4 - 1.7), 0.785 + 0.5 * i, "kr7" if i != 4 else "")
		r.stance = Rig3D.READY
		all.append(r)
	for i in 4:
		all.append(man(RIGHT * (i * 1.6 - 2.4) + NEAR * 0.1, 0.785 + [0.5, 2.1, 3.9, 5.4][i], gear()))
	await settle(all)
	look(off + Vector3(0, 0.6, 0), 33.0)
	await AutoTest.seconds(0.5)
	await AutoTest.shot("far")
	look(off + Vector3(0, 0.8, 0), 13.0, -40.0)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("near")


func lab_gear() -> void:
	var sets := [["", ""], ["", "small"], ["", "big"], ["vest_light", "big"], ["vest_heavy", "small"], ["vest_plate", "big"], ["suit_haz", "big"], ["suit_haz", ""]]
	var all: Array = []
	for i in sets.size() * 2:
		var s: Array = sets[i % 8]
		all.append(man(RIGHT * ((i % 8) - 3.5) * 1.3 + NEAR * ((i / 8) * 2.6 - 1.3), 0.785 + (0.4 if i < 8 else 3.7), {"armor": s[0], "pack": s[1]}))
	await settle(all)
	look(off + Vector3(0, 0.75, 0), 23.0, -40.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("all")
	for row in 2:
		for q in 3:
			look(off + Vector3(0, 0.95, 0) + NEAR * (row * 2.6 - 1.3) + RIGHT * (q - 1) * 3.4, 6.6, -18.0)
			await AutoTest.seconds(0.2)
			await AutoTest.shot("row%d%d" % [row, q])


func lab_states() -> void:
	var list := [["run", {"v": Vector2(0, 4.6)}], ["sprint", {"v": Vector2(0, 7.2), "s": Rig3D.SPRINT}], ["walk", {"v": Vector2(0, 1.5), "s": Rig3D.RELAX}], ["strafe", {"v": Vector2(4.0, 0)}], ["back", {"v": Vector2(0, -3.0), "s": Rig3D.AIM}],
		["aim", {"s": Rig3D.AIM}], ["crouch", {"s": Rig3D.AIM, "c": 0.8}], ["reload1", {"r": 0.22}], ["reload3", {"r": 0.84}], ["use", {"u": 0.5}], ["strike", {"k": 0.3}], ["throw", {"t": 0.28}], ["pistol", {"g": "pm9", "s": Rig3D.AIM}], ["none", {"g": "", "v": Vector2(0, 3.0)}], ["relax", {"g": "", "s": Rig3D.RELAX}]]
	var all: Array = []
	var yaw := float(arg("yaw", "0.9"))
	for i in list.size():
		var o: Dictionary = list[i][1]
		var r := man(RIGHT * ((i % 5) - 2.0) * 1.6 + NEAR * ((i / 5) * 2.6 - 2.6), 0.785 + yaw, gear(), o.get("g", "kr7"), o.get("s", Rig3D.READY))
		r.vel = Rig3D._rot2(o.get("v", Vector2.ZERO), -r.face)
		r.crouch = o.get("c", 0.0)
		all.append([r, o])
	look(off + Vector3(0, 0.6, 0), 14.5, -42.0)
	var home: Array = []
	for q in all:
		home.append((q[0] as Rig3D).position)
	for k in 110:
		for j in all.size():
			var r: Rig3D = all[j][0]
			var o: Dictionary = all[j][1]
			r.reload = o.get("r", -1.0)
			r.use = o.get("u", -1.0)
			r.use_item = "bandage"
			r.strike = o.get("k", -1.0)
			r.throwing = o.get("t", -1.0)
			# really moves through the world: that is what the cloth feels
			r.position += Vector3(r.vel.x, 0, r.vel.y) / 60.0
			r.update(1.0 / 60.0)
			r.paint(0.0)
		if k in [70, 78, 86, 94]:
			# back in their places for the picture, cloth and all
			for j in all.size():
				(all[j][0] as Rig3D).position = home[j]
			await AutoTest.frames(1)
			await AutoTest.shot("moves%d" % k)
			for j in all.size():
				var r: Rig3D = all[j][0]
				r.position = home[j] + Vector3(r.vel.x, 0, r.vel.y) / 60.0 * (k + 1)
	for j in all.size():
		var r: Rig3D = all[j][0]
		r.position = home[j]
		r.vel = Vector2.ZERO
		r.hero.fresh = true
		r.update(1.0 / 60.0)
		r.die(Vector2(randf_range(-3, 3), randf_range(-3, 3)))
	for k in 90:
		for q in all:
			(q[0] as Rig3D).update(1.0 / 60.0)
			(q[0] as Rig3D).paint(0.0, 0.5, 0.8)
		await AutoTest.frames(1)
		if k in [14, 30]:
			await AutoTest.shot("fall%d" % k)
	await AutoTest.shot("dead")


## The same run and stop with frames of different length: the cloth must end alike and never jump.
func lab_frames() -> void:
	for fps: float in [20.0, 30.0, 60.0, 144.0, 240.0]:
		var r := man(Vector3.ZERO, 0.8, gear())
		var most := 0.0
		var sum := 0.0
		var us := 0
		var steps := int(fps * 7.0)
		var was := PackedVector3Array()
		var prev := PackedVector3Array()
		var worst := -1
		var shake := 0.0                                  # the longest step that turned back on the one before, mm
		var shaker := -1
		for k in steps:
			var tm := k / fps
			var sp := 5.5 if tm > 0.5 and tm < 2.0 else 0.0
			r.vel = Vector2(sin(0.8), cos(0.8)) * sp
			r.position += Vector3(r.vel.x, 0, r.vel.y) / fps
			prev = was
			was = r.hero.x.duplicate()
			var t0 := Time.get_ticks_usec()
			r.update(1.0 / fps)
			us += Time.get_ticks_usec() - t0
			if tm > 6.0:
				for i in was.size():
					var q := was[i].distance_to(r.hero.x[i]) * fps
					if q > most:
						most = q
						worst = i
					sum += q
					var now := r.hero.x[i] - was[i]
					if now.dot(was[i] - prev[i]) < 0.0 and now.length() * 1000.0 > shake:
						shake = now.length() * 1000.0
						shaker = i
		var hem := r.hero.x[2] - r.global_position
		print("[hero] %3d fps: %.0f us a frame, at rest: fastest knot %.3f m/s, mean %.4f, knot %d; turning back %.2f mm, knot %d; hem at %s" % [int(fps), us / float(steps), most, sum / (fps * was.size()), worst, shake, shaker, hem])
		r.queue_free()


## Where the knots of the mantle come to rest, against where the cloth was sewn (cm, in the frame of the chest).
func lab_knots() -> void:
	for st in [Rig3D.READY, Rig3D.AIM, Rig3D.RELAX]:
		var r := man(Vector3.ZERO, 0.0, gear(), arg("gun", "kr7"), st)
		await settle([r], 120)
		var h := r.hero
		var ch := r.global_transform * r.sk.get_bone_pose(2)
		var ci := ch.affine_inverse()
		var ps: Array = r._pose
		print("[hero] stance %d  arm L %s -> %s  R %s -> %s" % [st, ci * (r.global_transform * ps[4]) * 100.0, ci * (r.global_transform * ps[5]) * 100.0, ci * (r.global_transform * ps[7]) * 100.0, ci * (r.global_transform * ps[8]) * 100.0])
		for c in 12:
			var i := Hero3D.B_MANTLE - Hero3D.B_SKIRT + c * 2
			print("   col %2d  top %s | %s hold %d sewn %s | %s hold %d sewn %s" % [c, (h.col_loc[12 + c] * 100.0).snapped(Vector3.ONE * 0.1), (ci * h.x[i] * 100.0).snapped(Vector3.ONE * 0.1), h.hold[i], (h.loc[i] * 100.0).snapped(Vector3.ONE * 0.1),
					(ci * h.x[i + 1] * 100.0).snapped(Vector3.ONE * 0.1), h.hold[i + 1], (h.loc[i + 1] * 100.0).snapped(Vector3.ONE * 0.1)])
		r.queue_free()
