extends Node
## Trees and bushes in the game: what they cost and how they move. Not part of run_all. Game arguments:
## --do=fps   time of a frame in the thickest wood, at its edge and in the open, and what the parts of the picture cost
## --do=view  pictures of the same places (--grass=0 without grass)
## --do=wind  a camera that stands still over trees and bushes, gusts, somebody walks through a bush: to be recorded with
##            --write-movie --fixed-fps 60 and measured by tools/wind_check.py
## --do=still the thick wood from where the game looks at it, also to be filmed
## --seed=562  --tod=morning  --region=forest  --quality=2  --rain=1

var r: Raid


func _arg(nm: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nm):
			return a.get_slice("=", 1)
	return def


func run() -> void:
	Game.flags["town"] = true
	Game.raid_region = _arg("region", "forest")
	Game.raid_seed = int(_arg("seed", "562"))
	Game.raid_tod = _arg("tod", "morning")
	Game.raid_rain = _arg("rain", "0") == "1"
	Game.raid_fog = _arg("fog", "0") == "1"
	Game.quality = int(_arg("quality", "2"))
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r.events:
		r.events.set_process(false)
	r.ui_layer.visible = false
	for e in r.enemies:
		if is_instance_valid(e):
			e.process_mode = Node.PROCESS_MODE_DISABLED
	await call("_" + _arg("do", "fps"))
	AutoTest.finish(0)


## Places to walk on with the most, some and no trees around: [name, px].
func _places() -> Array:
	var trees: Array = []
	for q in r.map.props:
		if q.kind in ["tree", "baretree"]:
			trees.append(q.pos)
	var most := [0, Vector2.ZERO]
	var some := [1e9, Vector2.ZERO]
	var none := [1e9, Vector2.ZERO]
	for cy in range(10, r.map.ch - 10, 2):
		for cx in range(10, r.map.cw - 10, 2):
			var c := Vector2i(cx, cy)
			if r.map.is_solid(c):
				continue
			var p := r.map.cell_center(c)
			var n := 0
			var near := false
			for t: Vector2 in trees:
				var d := p.distance_squared_to(t)
				if d < 208.0 * 208.0:
					n += 1
				near = near or d < 16.0 * 16.0
			if near or r.map.inside_at(c) > 0:
				continue
			if n > most[0]:
				most = [n, p]
			if absi(n - 24) < some[0]:
				some = [absi(n - 24), p]
			if n < none[0]:
				none = [n, p]
	AutoTest.log_msg("trees within 13 m: most %d at %s" % [most[0], most[1] / 16.0])
	return [["wood", most[1]], ["edge", some[1]], ["open", none[1]]]


func _go(p: Vector2) -> void:
	r.player.global_position = p
	r.player.hp = 100.0
	r.player.test_aim = p + Vector2(60, -90)
	r.camera.reset_smoothing()


func _view() -> void:
	r.view3d.scenery.grass_node.visible = _arg("grass", "1") == "1"
	for q in _places():
		_go(q[1])
		await AutoTest.seconds(1.5)
		await AutoTest.shot(q[0])


## Middle of 90 frames: time on the graphics card, on the processor, between two frames (ms).
func _time() -> Array:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var a: Array = []
	var b: Array = []
	var c: Array = []
	await AutoTest.frames(8)
	var t := Time.get_ticks_usec()
	for i in 90:
		await get_tree().process_frame
		var u := Time.get_ticks_usec()
		c.append((u - t) / 1000.0)
		t = u
		a.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		b.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
	for l: Array in [a, b, c]:
		l.sort()
	return [a[45], b[45], c[45]]


func _fps() -> void:
	var s: Scenery3D = r.view3d.scenery
	var seen: Array = s.plants.map(func(q: Array) -> Node: return q[0])
	var dark: Array = s.get_children().filter(func(n: Node) -> bool: return n is MultiMeshInstance3D and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	for q in _places():
		_go(q[1])
		await AutoTest.seconds(1.2)
		var all: Array = await _time()
		var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		for n: Node3D in dark:
			n.visible = false
		var a: Array = await _time()
		for n: Node3D in seen:
			n.visible = false
		var b: Array = await _time()
		s.grass_node.visible = false
		var c: Array = await _time()
		for n: Node3D in seen + dark + [s.grass_node]:
			n.visible = true
		AutoTest.log_msg("fps %s: gpu %.2f ms  cpu %.2f ms  frame %.2f ms = %d fps, %d triangles | plants' shadows %.2f  plants %.2f  grass %.2f  rest %.2f ms" % [q[0], all[0], all[1], all[2], 1000.0 / all[2], prims,
			all[0] - a[0], a[0] - b[0], b[0] - c[0], c[0]])


## For a film of the thick wood as one sees it in the game: 3 s standing, 3 s walking (does anything shimmer?).
func _still() -> void:
	if _arg("sharp", "") != "":
		for m: ShaderMaterial in [r.view3d.scenery.leaf_mat, r.view3d.scenery.bush_leaf]:
			m.set_shader_parameter("sharp", float(_arg("sharp", "")))
	_go(_places()[0][1])
	await AutoTest.seconds(1.5)
	AutoTest.log_msg("still: from frame %d" % Engine.get_process_frames())
	for i in 360:
		if i >= 180:
			r.player.global_position += Vector2(1, -0.4) * 64.0 / 60.0
			r.player.test_aim = r.player.global_position + Vector2(60, -90)
		await get_tree().process_frame


## For the film: 6 s of a tree and a bush from near by. A gust rises after one second; after two somebody walks through the
## bush (--ghost=1: unseen). The log says from which frame on, and where in the picture the things to be followed are.
func _wind() -> void:
	var v: View3D = r.view3d
	var best := [1e9, Vector2.ZERO, Vector2.ZERO]
	for b in r.map.props:
		if b.kind != "bush" or r.map.wall_at(r.map.cell_of(b.pos)) >= 0:
			continue
		var n := 0
		var t0 := Vector2.ZERO
		for q in r.map.props:
			var d: float = b.pos.distance_to(q.pos)
			if q.kind == "tree" and d < 110.0:
				n += 1
				var side: Vector2 = q.pos - b.pos
				if d > 40.0 and d < 74.0 and side.x > side.y + 18.0 and q.size > 0:        # right of it in the picture
					t0 = q.pos
		if t0 != Vector2.ZERO and absf(n - 4.0) < best[0]:
			best = [absf(n - 4.0), b.pos, t0]
	var bush: Vector2 = best[1]
	var tree: Vector2 = best[2]
	var mid: Vector2 = bush.lerp(tree, 0.5) + Vector2(-34, -34)
	_go(mid)
	r.player.test_aim = mid + Vector2(1, -1)
	v.cam.fov = 13.0
	v.see_through = false
	var man := r.spawn_ai("raider_a", bush + Vector2(-64, 64), 90, "kr7")
	man.set_physics_process(false)
	await AutoTest.seconds(1.5)
	if _arg("ghost", "0") == "1":        # only what he does to the plants: he himself would be followed instead of them
		for a: Dictionary in v.actors:
			for n: GeometryInstance3D in a.rig.find_children("*", "GeometryInstance3D", true, false):
				n.layers = 0
	var box := func(p: Vector2, y0: float, y1: float, w: float) -> Rect2:
		var a := v.cam.unproject_position(View3D.to3(p, y0))
		var b := v.cam.unproject_position(View3D.to3(p, y1))
		return Rect2(a, Vector2.ZERO).expand(b).grow_individual(w, 0, w, 0)
	var px := v.cam.unproject_position(View3D.to3(bush)).distance_to(v.cam.unproject_position(View3D.to3(bush + Vector2(16, -16)))) / sqrt(2.0)
	AutoTest.log_msg("wind: from frame %d, %.1f px per m, %d px wide, bush %s, tree %s" % [Engine.get_process_frames(), px, v.get_viewport().get_visible_rect().size.x, box.call(bush, 0.0, 1.2, px * 0.8), box.call(tree, 3.0, 7.0, px * 1.2)])
	var gust := false
	for i in 360:
		var t := i / 60.0
		if t >= 1.0 and not gust:
			gust = true
			v.gust()
		man.global_position = bush + Vector2(-64, 64) + Vector2(1, -1) * 45.0 * clampf(t - 2.0, 0.0, 2.9)
		man.velocity = Vector2(1, -1) * 45.0 if t > 2.0 and t < 4.9 else Vector2.ZERO
		man.aim_dir = Vector2(1, -1).normalized()
		await get_tree().process_frame
