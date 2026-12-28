extends Node
## Model lab: puts models on a small stage under the game's light and camera and takes pictures.
##   tools/run_test.ps1 -Scenario lab -UserArgs "--start=none --lab=props"

var root: Node3D
var cam: Camera3D
var day: Daylight3D


func arg(name_: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name_):
			return a.get_slice("=", 1)
	return def


func run() -> void:
	await AutoTest.frames(2)
	for c in get_tree().root.get_children():
		if c is Main:
			c.queue_free()
	await AutoTest.frames(2)
	root = Node3D.new()
	add_child(root)
	day = Daylight3D.new()
	root.add_child(day)
	day.setup(arg("tod", "morning"), false, false)
	cam = Camera3D.new()
	cam.fov = 27.0
	cam.near = 1.0
	cam.far = 90.0
	root.add_child(cam)
	cam.make_current()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	RenderingServer.global_shader_parameter_set("gp_env", Vector4(0, 0, 0, 1.0))
	RenderingServer.global_shader_parameter_set("gp_hole", Vector4(0.5, 0.5, 0.0, 0.0))
	look(Vector3.ZERO, 30.0)
	floor_(Vector2(60, 60))
	await call("lab_" + arg("lab", "props"))
	AutoTest.finish(0)


func look(at: Vector3, dist: float, pitch := -47.0, yaw := 45.0) -> void:
	cam.rotation_degrees = Vector3(pitch, yaw, 0)
	cam.position = at + cam.basis.z * dist


func floor_(size: Vector2) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hd/ground.gdshader")
	m.set_shader_parameter("mat_a", Mats.tex("mat_a"))
	m.set_shader_parameter("mat_n", Mats.tex("mat_n"))
	m.set_shader_parameter("noise_tex", Mats.tex("noise"))
	var w := int(size.x) * 2
	var h := int(size.y) * 2
	var img := Image.create(w, h, false, Image.FORMAT_R8)
	for y in h:
		for x in w:
			var t := 0
			var p := Vector2(x, y) * 0.5 - size * 0.5
			if absf(p.x + p.y * 0.4 + sin(p.y * 0.4) * 2.0) < 2.0:
				t = 1
			if Rect2(8, -14, 10, 9).has_point(p):
				t = 2
			if Rect2(-18, 6, 9, 8).has_point(p):
				t = 5
			if Vector2(p.x + 14, p.y + 12).length() < 4.0:
				t = 4
			if Rect2(8, 6, 10, 9).has_point(p):
				t = 3
			img.set_pixel(x, y, Color8(t * 32, 0, 0))
	m.set_shader_parameter("terrain", ImageTexture.create_from_image(img))
	var cv := Image.create(8, 8, false, Image.FORMAT_RGB8)
	cv.fill(Color(0.15, 0, 0))
	m.set_shader_parameter("cover", ImageTexture.create_from_image(cv))
	m.set_shader_parameter("map_m", size)
	var pm := PlaneMesh.new()
	pm.size = size
	# the shader works in map metres: the stage is centred, so the plane sits at half the size
	root.position = Vector3.ZERO
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.position = Vector3(size.x * 0.5, 0, size.y * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	off = Vector3(size.x * 0.5, 0, size.y * 0.5)


var off := Vector3.ZERO


func lab_props() -> void:
	var b := MB.new()
	var cols := [Color(0.33, 0.42, 0.33), Color(0.5, 0.3, 0.2), Color(0.5, 0.5, 0.5), Color(0.46, 0.34, 0.23)]
	var lays := [MB.PAINT, MB.RUST, MB.CONCRETE, MB.WOOD, MB.BRICK, MB.PLASTER, MB.FABRIC, MB.CARD, MB.CORR, MB.PLANKS, MB.PANEL, MB.RUBBER]
	for i in lays.size():
		b.m(lays[i])
		b.at(-5.5 + (i % 6) * 2.2, 0, -2.0 + (i / 6) * 2.4, 0.3)
		b.box(0, 0, 0, 1.2, 1.0, 1.0, cols[i % 4] if lays[i] in [MB.PAINT, MB.FABRIC, MB.CARD, MB.CORR, MB.WOOD, MB.RUBBER] else MB.RAW)
	b.home().m(MB.PAINT)
	b.cyl(-5.5, 0, 3.0, 0.3, 0.3, 0.9, Color(0.3, 0.38, 0.5))
	b.ball(-4.2, 0.4, 3.0, 0.4, Color(0.6, 0.25, 0.2))
	b.lathe(Vector3(-3.0, 0, 3.0), [Vector2(0.0, 0.0), Vector2(0.28, 0.0), Vector2(0.3, 0.03), Vector2(0.3, 0.3), Vector2(0.32, 0.31), Vector2(0.32, 0.34), Vector2(0.3, 0.35), Vector2(0.3, 0.6), Vector2(0.32, 0.61), Vector2(0.32, 0.64), Vector2(0.3, 0.65), Vector2(0.3, 0.88), Vector2(0.28, 0.9), Vector2(0.0, 0.88)], Color(0.3, 0.38, 0.5))
	b.pipe([Vector3(-2, 0.05, 2.4), Vector3(-1.6, 0.05, 2.9), Vector3(-1.0, 0.06, 2.7), Vector3(-0.6, 0.05, 3.3)], 0.04, Color(0.1, 0.1, 0.1))
	b.gable(1.2, 0, 3.2, 1.8, 1.1, 1.4, Color(0.4, 0.43, 0.3), true)
	b.m(MB.WOOD)
	b.rod(Vector3(3, 0, 3), Vector3(4.2, 1.6, 2.6), 0.1, Color(0.46, 0.34, 0.23))
	Mats.put(root, b.commit(), Mats.prop(), off)
	look(off + Vector3(0, 0.5, 0.5), 30.0)
	await AutoTest.seconds(1.0)
	await AutoTest.shot("far")
	look(off + Vector3(-2.5, 0.5, 0.5), 13.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("near")


## Plants, every shape of each kind, two kinds per picture. --pick=spruce2,pine2 (default: all), --snow=1,
## --det=1: the meshes for weak graphics cards, --zoom=14: distance of the camera.
func lab_trees() -> void:
	var cold := float(arg("snow", "0"))
	var det := int(arg("det", "0"))
	var pre := "snow" if cold > 0.0 else ""
	var names: Array = Flora3D.SHAPES.keys().filter(func(n: String) -> bool: return n != "snowbush")
	if arg("pick", "") != "":
		names = Array(arg("pick", "").split(","))
	var wood := Flora3D.bark_mat(0.0 if cold > 0.0 else 0.55, cold, 0.0)
	var leaf := Flora3D.leaf_mat(cold, 0.0)
	var right := Vector3(0.707, 0, -0.707)
	var down := Vector3(0.707, 0, 0.707)
	RenderingServer.global_shader_parameter_set("gp_time", 3.0)
	for k in range(0, names.size(), 2):
		var made: Array = []
		var tris := ""
		for row in mini(2, names.size() - k):
			var nm: String = names[k + row]
			var tall := nm in Flora3D.TREES
			var full := pre + nm if tall or nm == "bush" else nm
			var cnt := Flora3D.shapes(full)
			for i in cnt:
				var at := off + right * (i - (cnt - 1) * 0.5) * (4.6 if tall else 2.3) + down * (row * (9.0 if tall else 2.6) - (0.5 if tall else 1.3))
				var am := Flora3D.mesh(full, i, det)
				Flora3D.dress(am, wood, leaf)
				var mi := Mats.put(root, am, null, at, i * 1.3, false)
				made.append(mi)
				var sn := Flora3D.shade(full)
				var n := 0
				if sn != "":
					var sm := Mats.put(root, Flora3D.mesh(sn, i, Flora3D.SHADE), Flora3D.shade_mat(), at, i * 1.3)
					sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					made.append(sm)
					n = _tris(sm.mesh)
				tris += "%s/%d %d+%d  " % [full, i, _tris(am), n]
		AutoTest.log_msg("triangles + shadow: " + tris)
		var t: bool = names[k] in Flora3D.TREES
		look(off + Vector3(0, 1.6 if t else 0.4, 0), float(arg("zoom", "33" if t else "16")))
		await AutoTest.seconds(0.6)
		await AutoTest.shot(names[k])
		for m in made:
			m.queue_free()


func _tris(am: Mesh) -> int:
	var n := 0
	for i in am.get_surface_count():
		n += (am as ArrayMesh).surface_get_array_index_len(i) / 3
	return n


func _mannequin(kind: String, at: Vector3, yaw: float, gun := "", mods := {}) -> Rig3D:
	var r := Rig3D.new()
	root.add_child(r)
	r.position = off + at
	r.setup(kind)
	r.set_gun(gun, mods)
	r.face = yaw
	return r


## Everybody in two rows: the kinds, then one person in all poses.
func lab_men() -> void:
	var kinds := ["player", "raider_a", "raider_b", "raider_c", "raider_elite", "raider_sniper", "deserter", "guard", "trader", "scientist", "tower_guard", "tower_officer", "tower_sniper", "boss_badger", "boss_crow"]
	var guns := ["kr7", "kr7", "vsk", "toz12", "rl75", "mr3", "kr5", "kr7", "", "", "kr5", "pm9", "dr10", "bk41", "vk9"]
	var all: Array = []
	for i in kinds.size():
		var row := i / 8
		var p := Vector3(0.707, 0, -0.707) * ((i % 8) - 3.5) * 1.5 + Vector3(0.707, 0, 0.707) * (row * 2.4 - 2.2)
		var r := _mannequin(kinds[i], p, 0.785 + 0.35, guns[i])
		r.stance = [Rig3D.READY, Rig3D.AIM, Rig3D.RELAX][i % 3] if i > 0 else Rig3D.READY
		all.append(r)
	var beasts := ["mutant_0", "mutant_1", "mutant_2", "screamer", "brute"]
	for i in beasts.size():
		var p := Vector3(0.707, 0, -0.707) * (i - 2.0) * 2.0 + Vector3(0.707, 0, 0.707) * 3.0
		var r := _mannequin(beasts[i], p, 0.785 + 0.35)
		r.act = ["", "chase", "listen", "roar", ""][i]
		r.act_t = 0.9
		all.append(r)
	look(off + Vector3(0, 0.6, 0), 24.0)
	for k in 40:
		for r: Rig3D in all:
			r.update(1.0 / 30.0)
			r.paint(0.0)
		await AutoTest.frames(1)
	await AutoTest.shot("far")
	look(off + Vector3(-1.4, 1.0, 1.4) - Vector3(1.5, 0, 1.5), 9.5, -38.0)
	await AutoTest.seconds(0.3)
	await AutoTest.shot("near")
	look(off + Vector3(2.6, 1.0, -2.6) - Vector3(1.5, 0, 1.5), 9.5, -38.0)
	await AutoTest.seconds(0.3)
	await AutoTest.shot("near2")
	look(off + Vector3(0.0, 1.0, 0.0) + Vector3(0.3, 0, 0.3), 9.5, -38.0)
	await AutoTest.seconds(0.3)
	await AutoTest.shot("near3")
	look(off + Vector3(0.0, 1.0, 0.0) + Vector3(2.1, 0, 2.1), 11.0, -38.0)
	await AutoTest.seconds(0.3)
	await AutoTest.shot("beasts")


## One person doing everything, stills side by side.
func lab_moves() -> void:
	var list := [["run", {"v": Vector2(0, 4.6)}], ["sprint", {"v": Vector2(0, 7.2), "s": Rig3D.SPRINT}], ["walk", {"v": Vector2(0, 1.5), "s": Rig3D.RELAX}], ["strafe", {"v": Vector2(4.0, 0)}], ["back", {"v": Vector2(0, -3.0), "s": Rig3D.AIM}],
		["aim", {"s": Rig3D.AIM}], ["crouch", {"s": Rig3D.AIM, "c": 0.8}], ["reload1", {"r": 0.22}], ["reload2", {"r": 0.5}], ["reload3", {"r": 0.84}], ["use", {"u": 0.5}], ["strike", {"k": 0.3}], ["throw", {"t": 0.28}], ["pistol", {"g": "pm9", "s": Rig3D.AIM}], ["pistol2", {"g": "rv44", "s": Rig3D.READY}], ["pump", {"g": "toz12", "p": 0.5}], ["bolt", {"g": "mr3", "p": 0.5, "s": Rig3D.AIM}], ["none", {"g": "", "v": Vector2(0, 3.0)}]]
	var all: Array = []
	for i in list.size():
		var row := i / 6
		var p := Vector3(0.707, 0, -0.707) * ((i % 6) - 2.5) * 1.7 + Vector3(0.707, 0, 0.707) * (row * 2.5 - 2.5)
		var o: Dictionary = list[i][1]
		var r := _mannequin("player", p, 0.785 + 0.9, o.get("g", "kr7"))
		r.vel = Rig3D._rot2(o.get("v", Vector2.ZERO), -r.face)
		r.stance = o.get("s", Rig3D.READY)
		r.crouch = o.get("c", 0.0)
		all.append([r, o])
	look(off + Vector3(0, 0.6, 0), 17.0, -42.0)
	for k in 64:
		for q in all:
			var r: Rig3D = q[0]
			var o: Dictionary = q[1]
			r.reload = o.get("r", -1.0)
			r.use = o.get("u", -1.0)
			r.use_item = "bandage"
			r.strike = o.get("k", -1.0)
			r.throwing = o.get("t", -1.0)
			r.pump = o.get("p", 0.0)
			r.update(1.0 / 30.0)
			r.paint(0.0)
		await AutoTest.frames(1)
		if k in [40, 46, 52]:
			await AutoTest.shot("moves%d" % k)
	for q in all:
		(q[0] as Rig3D).die(Vector2(randf_range(-3, 3), randf_range(-3, 3)))
	for k in 80:
		for q in all:
			(q[0] as Rig3D).update(1.0 / 60.0)
		await AutoTest.frames(1)
		if k == 16:
			await AutoTest.shot("falling")
	await AutoTest.shot("dead")


func lab_guns() -> void:
	var ids := ["pm9", "rv44", "vsk", "bk41", "toz12", "db12", "mr3", "kr7", "kr5", "dr10", "vk9", "rl75"]
	var mat := Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.22, "line": 0.004})
	for i in ids.size() * 2:
		var id: String = ids[i % ids.size()]
		var mods := {}
		if i >= ids.size():
			mods = {"optic": "opt_rd" if i % 2 else "opt_4x", "muzzle": ["muz_sup762", "muz_brake"][i % 2], "grip": ["grip_v", "grip_a", "grip_bi"][i % 3], "stock": "stock_tac", "mag": "x"}
			if id in ["pm9", "rv44", "db12", "toz12", "bk41"]:
				mods = {"muzzle": "muz_choke" if id in ["db12", "toz12"] else "muz_sup9", "mag": "x"}
		var gun := Guns3D.make(id, mods)
		var n := Node3D.new()
		root.add_child(n)
		var k := i % ids.size()
		n.position = off + Vector3(-1.65 + (k % 3) * 1.15 + (3.6 if i >= ids.size() else 0.0), 1.0, -0.75 + (k / 3) * 0.42)
		n.rotation = Vector3(0, PI * 0.5, PI * 0.5 - 0.35)
		for m in [gun.mesh, gun.mag_mesh, gun.slide_mesh]:
			if m:
				Mats.put(n, m, mat)
	look(off + Vector3(-0.5, 1.0, 0), 7.0, -80.0, 0.0)
	await AutoTest.seconds(0.6)
	await AutoTest.shot("plain")
	look(off + Vector3(3.1, 1.0, 0), 7.0, -80.0, 0.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("fitted")


func lab_camp() -> void:
	var mat := Mats.prop({"moss": 0.2})
	var fid := ["generator", "workbench", "radio", "medbay", "water", "smokehouse", "tent", "storage"]
	for i in fid.size():
		for lv in [0, 1, 3]:
			var lamps: Array = []
			var am := Camp3D.build(fid[i], lv, 3.4, 2.6, lv > 0, lamps)
			Mats.put(root, am, mat, off + Vector3((i % 4) * 4.6 - 7.0 , 0, (i / 4) * 10.0 - 8.0 + [0, 1, 0, 2][lv] * 3.2))
	look(off + Vector3(0, 0.5, 0), 38.0)
	await AutoTest.seconds(1.0)
	await AutoTest.shot("far")
	look(off + Vector3(-3, 0.5, -4), 20.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("near")
	look(off + Vector3(0, 0.5, 5), 20.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("near2")


func lab_things() -> void:
	var mat := Mats.prop({"moss": 0.3})
	var names := ["crate", "crate1", "ammo_box", "ammo_box1", "safe", "leadbox", "barrel", "barrel1", "sandbags", "logpile", "fuel_pump", "campfire", "log", "hay", "radsign", "relaybox", "rubble", "airdrop", "flare", "cache", "probe", "finder", "lantern"]
	for i in names.size():
		var n: String = names[i]
		var v := 1 if n.ends_with("1") else 0
		Mats.put(root, Props3D.mesh(n.trim_suffix("1"), v), mat, off + Vector3(-6.0 + (i % 6) * 2.4, 0, -4.0 + (i / 6) * 2.2), 0.3)
	var big := ["car_wreck", "tractor", "truck", "watertower", "mast"]
	for i in big.size():
		Mats.put(root, Props3D.mesh(big[i]), mat, off + Vector3(-11.0 + i * 5.6, 0, 7.0 if i < 3 else -8.0), 0.4)
	Mats.put(root, Props3D.rails(14.0), mat, off + Vector3(-9, 0, 11.5))
	Mats.put(root, Props3D.boxcar(7.0, Color(0.5, 0.28, 0.2), true), mat, off + Vector3(0, 0, 11.5))
	look(off + Vector3(0, 0.5, 1.5), 36.0)
	await AutoTest.seconds(1.0)
	await AutoTest.shot("far")
	look(off + Vector3(0, 0.5, -1), 18.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("near")
	look(off + Vector3(0, 0.8, 8.5), 20.0)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("cars")


## Every model of the town, a dozen per picture (--pick=statue,bench for a few, --snow=1).
func lab_town() -> void:
	var names: Array = Models3D.INFO.keys()
	if arg("pick", "") != "":
		names = Array(arg("pick", "").split(","))
	var mat := Mats.prop({"moss": 0.1, "snow": float(arg("snow", "0"))})
	var row: Array = []
	var w := 0.0
	var h := 0.0
	var rows: Array = []
	for n: String in names:
		var i: Array = Models3D.INFO.get(n, [2, 2])
		var s := maxf(i[0], i[1]) + 0.9
		if w + s > 17.0:
			rows.append([row, w, h])
			row = []
			w = 0.0
			h = 0.0
		row.append([n, s])
		w += s
		h = maxf(h, s)
	rows.append([row, w, h])
	var right := Vector3(0.707, 0, -0.707)
	var down := Vector3(0.707, 0, 0.707)
	var k := 0
	var sheet := 0
	while k < rows.size():
		var made: Array = []
		var y := 0.0
		var text := ""
		while k < rows.size() and (y == 0.0 or y + rows[k][2] < 9.0):
			var x: float = -rows[k][1] * 0.5
			for q in rows[k][0]:
				x += q[1] * 0.5
				made.append(Mats.put(root, Models3D.mesh(q[0]), mat, off + right * x + down * (y + rows[k][2] * 0.5 - 4.2), 0.0))
				text += q[0] + " "
				x += q[1] * 0.5
			text += "| "
			y += rows[k][2]
			k += 1
		look(off + Vector3(0, 0.4, 0), 19.0)
		await AutoTest.seconds(0.5)
		AutoTest.log_msg("sheet: " + text)
		await AutoTest.shot("town%d" % sheet)      # the pictures of one run keep apart
		sheet += 1
		for m in made:
			m.queue_free()


func lab_beasts() -> void:
	var list := [["idle", 0.0, ""], ["walk", 1.0, ""], ["trot", 2.9, ""], ["gallop", 8.0, "chase"], ["windup", 0.0, "windup"], ["lunge", 15.0, "lunge"], ["run2", 8.0, "chase"], ["idle2", 0.0, ""]]
	var all: Array = []
	for i in list.size():
		var b := Beast3D.new()
		root.add_child(b)
		b.position = off + Vector3(0.707, 0, -0.707) * ((i % 4) - 1.5) * 2.2 + Vector3(0.707, 0, 0.707) * ((i / 4) * 2.2 - 1.2)
		b.setup()
		b.face = 0.785 + 1.2
		b.vel = Vector2(sin(b.face), cos(b.face)) * float(list[i][1])
		b.act = list[i][2]
		all.append(b)
	var fl := Beast3D.Flock.new()
	root.add_child(fl)
	var birds: Array = []
	for i in 12:
		var q := Vector2((off.x + 2.0 + (i % 4) * 0.8) * 16.0, (off.z + 2.0 + (i / 4) * 0.8) * 16.0)
		birds.append({"pos": q, "z": 0.0 if i < 6 else 26.0, "vel": Vector2.ZERO if i < 6 else Vector2(60, -40), "vz": 0.0, "fly": i >= 6, "delay": 0.0, "phase": i * 1.1, "face": 1.0 if i % 2 else -1.0, "peck": 0.15 if i % 3 == 0 else 0.0, "cruise": 60.0})
	look(off + Vector3(0.4, 0.4, 0.4), 11.0, -42.0)
	for k in 44:
		for b: Beast3D in all:
			b.act_t = 0.14
			b.update(1.0 / 30.0)
			b.paint(0.0)
		fl.update(birds, birds[0].pos)
		await AutoTest.frames(1)
		if k in [30, 33, 36]:
			await AutoTest.shot("beast%d" % k)
	for b: Beast3D in all:
		b.die(Vector2(randf_range(-3, 3), randf_range(-3, 3)))
	for k in 90:
		for b: Beast3D in all:
			b.update(1.0 / 60.0)
		await AutoTest.frames(1)
	await AutoTest.shot("dead")
