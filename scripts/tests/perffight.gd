extends Node
## Frame time in a fight: raiders around the player, he fires without a pause. Parts are switched off one after the other.
## --region=forest|town --n=10 (men)  --hub=1 (the camp with everything built instead)  --quiet=1 (only walks about)
## --short=1: does not switch off parts. With Godot's profiler: -Extra "-d --profiling"
## --parts=1: what the parts of the picture cost (shadows, lamps, trees, effects)

var r: Raid
# where the time of a frame goes: marks set by the engine's own signals
var m_phys := 0          # first physics tick of this frame
var m_ticks := 0
var m_proc := 0
var m_pre := 0
var m_post := 0
var split: Array = []    # [whole, physics, process, draw, rest, ticks]


func _ready() -> void:
	get_tree().physics_frame.connect(func():
		if m_ticks == 0:
			m_phys = Time.get_ticks_usec()
		m_ticks += 1)
	get_tree().process_frame.connect(func(): m_proc = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func(): m_pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func():
		var t := Time.get_ticks_usec()
		var from := m_phys if m_ticks > 0 else m_proc
		split.append([(t - m_post) / 1000.0, (m_proc - from) / 1000.0, (m_pre - m_proc) / 1000.0, (t - m_pre) / 1000.0, (from - m_post) / 1000.0, m_ticks])
		m_post = t
		m_ticks = 0)


func _split(nm: String) -> void:
	split.sort_custom(func(a, b): return a[0] < b[0])
	var n := split.size()
	for part in [["middle", int(n * 0.4), int(n * 0.6)], ["slow 10%", int(n * 0.9), n]]:
		var s := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for i in range(part[1], part[2]):
			for k in 6:
				s[k] += split[i][k]
		var c := maxf(1.0, part[2] - part[1])
		AutoTest.log_msg("    %-9s frame %5.1f = physics %4.1f (%.1f ticks) + process %5.1f + draw %4.1f + rest %4.1f" % [part[0], s[0] / c, s[1] / c, s[5] / c, s[2] / c, s[3] / c, s[4] / c])


## How fast this computer is right now (other programs share it): ms for a fixed calculation, the best of five.
func _probe() -> float:
	var best := 1e9
	for k in 5:
		var t := Time.get_ticks_usec()
		var x := 0.0
		for i in 60000:
			x = fmod(x * 1.01 + i, 1000.0)
		best = minf(best, (Time.get_ticks_usec() - t) / 1000.0)
	return best


func _measure(nm: String, sec := 2.0) -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var speed := _probe()
	await AutoTest.seconds(0.4)
	split.clear()
	var n := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	var cpu := 0.0
	var gpu := 0.0
	var view := 0.0
	var worst := 0.0
	var ft: Array[float] = []
	while Time.get_ticks_usec() - t0 < sec * 1e6:
		await get_tree().process_frame
		n += 1
		var now := Time.get_ticks_usec()
		ft.append((now - last) / 1000.0)
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		if is_instance_valid(r) and r.view3d:
			view += r.view3d.ms
	ft.sort()
	var dt := (Time.get_ticks_usec() - t0) / 1000.0
	AutoTest.log_msg("%-16s fps %4.0f  frame %5.1f ms  95%% %5.1f  worst %5.1f  render cpu %5.2f  gpu %5.2f  view %4.2f  physics max %4.1f  calls %d  prims %.2fM  fx %d" % [nm, n * 1000.0 / dt, dt / n,
		ft[int(ft.size() * 0.95)], worst, cpu / n, gpu / n, view / n, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, r.fx.p_pos.size()])
	AutoTest.log_msg("    speed of the computer: %.2f ms for the fixed calculation before, %.2f after" % [speed, _probe()])
	_split(nm)
	if nm in ["quiet", "all"] or nm.begins_with("p "):
		var inf := func(t: int, w: int) -> int: return RenderingServer.viewport_get_render_info(vp, t, w)
		AutoTest.log_msg("    picture: %d things, %d calls, %.2fM triangles   shadows: %d things, %d calls, %.2fM triangles   2D: %d calls" % [
			inf.call(0, 0), inf.call(0, 2), inf.call(0, 1) / 1e6, inf.call(1, 0), inf.call(1, 2), inf.call(1, 1) / 1e6, inf.call(2, 2)])


func _all(n: Node, kind: String, out: Array) -> Array:
	for c in n.get_children():
		if c.is_class(kind):
			out.append(c)
		_all(c, kind, out)
	return out


func _calls(nm: String) -> void:
	await AutoTest.frames(12)
	var vp := get_viewport().get_viewport_rid()
	var n := 0
	for i in 8:
		await AutoTest.frames(1)
		n += RenderingServer.viewport_get_render_info(vp, 1, 2)
	AutoTest.log_msg("    shadow calls %4d  %s" % [n / 8, nm])


## Who makes the lamps draw their shadows anew?
func _who() -> void:
	var v := r.view3d
	await _calls("as it is")
	v.flock.visible = false
	await _calls("- crows")
	for e in v.actors:
		if e.rig:
			e.rig.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await _calls("- people")
	v.fx.visible = false
	await _calls("- fx")
	v.set_process(false)
	await _calls("- view process")
	r.process_mode = Node.PROCESS_MODE_DISABLED
	await _calls("- raid, all")
	for c in v.get_children():
		if c is Node3D and c.visible and not (c is Light3D) and c != v.cam:
			c.visible = false
			await _calls("- %s %s" % [c.name, c.get_class()])
	AutoTest.finish(0)


func _parts() -> void:
	var v := r.view3d
	r.player.test_fire = false
	await _measure("p everything")
	var lamps: Array = _all(v, "OmniLight3D", []) + _all(v, "SpotLight3D", [])
	var shd := lamps.filter(func(l): return l.shadow_enabled)
	AutoTest.log_msg("    lamps %d, lit %d, with shadow %d, lit with shadow %d" % [lamps.size(), lamps.filter(func(l): return l.is_visible_in_tree()).size(), shd.size(),
		shd.filter(func(l): return l.is_visible_in_tree()).size()])
	for l in shd:
		if l.is_visible_in_tree():
			AutoTest.log_msg("      %s at %.0f m, range %.1f, energy %.1f, parent %s" % [l.get_class(), l.global_position.distance_to(v.mid), l.omni_range if l is OmniLight3D else l.spot_range, l.light_energy, l.get_parent().name])
	for l in shd:
		l.shadow_enabled = false
	await _measure("p - lamp shadows")
	v.day.sun.shadow_enabled = false
	await _measure("p - sun shadow")
	for l in lamps:
		l.process_mode = Node.PROCESS_MODE_DISABLED
		l.light_energy = 0.0
	v.day.env.ssao_enabled = false
	v.day.env.glow_enabled = false
	await _measure("p - ssao, glow")
	v.scenery.visible = false
	await _measure("p - scenery")
	AutoTest.finish(0)


func run() -> void:
	AutoTest.log_msg("graphics: %s, kind %d (1 built in, 2 a card), quality %s" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_type(), Game.quality_name()])
	var arg := {"region": "forest", "n": "10", "hub": "", "tod": "dusk", "short": "", "quiet": "", "parts": "", "caps": "", "duration": "6"}
	for a in OS.get_cmdline_user_args():
		for k: String in arg:
			if a.begins_with("--%s=" % k):
				arg[k] = a.get_slice("=", 1)
	Game.flags["town"] = true
	Game.raid_region = arg.region
	Game.raid_seed = 1037
	Game.raid_tod = arg.tod
	Game.raid_rain = false
	Game.raid_fog = false
	if arg.hub != "":
		for k in Base.FAC:
			Game.base[k] = 3
	load("res://scripts/main.gd").next = "hub" if arg.hub != "" else "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.5)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if arg.caps == "":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var p := r.player
	p.max_hp = 1e6
	p.hp = 1e6
	if arg.hub == "":
		r.events.set_process(false)
		var rc: Rect2i = r.map.pois[0].rect
		var at := Vector2(rc.position.x + rc.size.x * 0.5, rc.end.y + 3) * MapData.CELL
		if arg.region == "town":
			at = r.map.cell_center(Vector2i(86, 64))
		p.global_position = r.free_pos_near(at)
		p.test_aim = at + Vector2(40, -120)
		await AutoTest.seconds(0.5)
		await _measure("quiet", 14.0 if arg.quiet == "1" else 2.0)
		if arg.quiet == "2":
			await _who()
			return
		if arg.quiet != "":
			AutoTest.finish(0)
			return
		for k in int(arg.n):
			var q := r.free_pos_near(p.global_position + Vector2.from_angle(k * TAU / int(arg.n)) * (130.0 + 22.0 * (k % 4)))
			var a := r.spawn_ai(["raider_a", "raider_b", "raider_c"][k % 3], q, 300 + k % 2)
			a.max_hp = 1e6
			a.hp = 1e6
			if a is Raider:
				a.alerted(p.global_position)
		await AutoTest.seconds(1.0)
		await _measure("fight, he waits")
		p.test_fire = true
		var reload := func():
			if p.weapon and p.weapon.ammo <= 1:
				p.weapon.ammo = 30
		get_tree().process_frame.connect(reload)
	if arg.caps != "":
		await preload("res://scripts/tests/frame_window.gd").compare("fight", arg.caps, float(arg.duration))
		AutoTest.finish(0)
		return
	if arg.parts != "":
		await _parts()
		return
	await _measure("all", 4.0)
	if arg.short == "":
		r.hud.visible = false
		await _measure("- hud")
		r.hud.set_process(false)
		await _measure("- hud process")
		for e in r.enemies:
			if is_instance_valid(e) and not e.dead:
				e.process_mode = Node.PROCESS_MODE_DISABLED
		await _measure("- enemies")
		r.fx.set_process(false)
		await _measure("- fx process")
		r.view3d.set_process(false)
		await _measure("- view")
		r.set_process(false)
		r.set_physics_process(false)
		await _measure("- raid")
		p.process_mode = Node.PROCESS_MODE_DISABLED
		await _measure("- player")
		r.view3d.visible = false
		await _measure("- 3d drawing")
	AutoTest.finish(0)
