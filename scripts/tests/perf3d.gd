extends Node
## Where a frame of the 3D view goes: CPU and GPU time of the renderer, script time of the view, with parts switched off
## one after the other.  --tod=morning|dusk|night  --region=forest|town

var r: Raid


func _measure(nm: String) -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await AutoTest.seconds(0.6)
	var n := 0
	var t0 := Time.get_ticks_usec()
	var cpu := 0.0
	var gpu := 0.0
	var pr := 0.0
	var ph := 0.0
	var view := 0.0
	while Time.get_ticks_usec() - t0 < 1500000:
		await get_tree().process_frame
		n += 1
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		pr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		view += r.view3d.ms
	var dt := (Time.get_ticks_usec() - t0) / 1000.0
	AutoTest.log_msg("%-14s fps %5.0f  frame %5.1f ms  render cpu %5.2f  gpu %5.2f  process %5.1f  physics %4.1f  view %4.2f  calls %d  prims %.2fM" % [nm, n * 1000.0 / dt, dt / n,
		cpu / n, gpu / n, pr / n, ph / n, view / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])


func run() -> void:
	var tod := "dusk"
	var region := "forest"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tod="):
			tod = a.get_slice("=", 1)
		elif a.begins_with("--region="):
			region = a.get_slice("=", 1)
	Game.flags["town"] = true
	Game.raid_region = region
	Game.raid_seed = 1037
	Game.raid_tod = tod
	Game.raid_rain = false
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.5)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	r.events.set_process(false)
	var p := r.player
	var rc: Rect2i = r.map.pois[0].rect
	var at := Vector2(rc.position.x + rc.size.x * 0.5, rc.end.y + 3) * MapData.CELL
	if region == "town":
		at = r.map.cell_center(Vector2i(86, 64))
	p.global_position = at
	p.test_aim = at + Vector2(40, -120)
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var v: View3D = r.view3d
	await _measure("all")
	v.env.volumetric_fog_enabled = false
	await _measure("no mist")
	v.env.volumetric_fog_enabled = true
	v.lamps.visible = false
	await _measure("no Lamps3D")
	v.lamps.visible = true
	v.scenery.grass_node.visible = false
	await _measure("no grass")
	v.scenery.grass_node.visible = true
	v.sun.shadow_enabled = false
	await _measure("no sun shadow")
	v.sun.shadow_enabled = true
	for lp in v.light_pairs:
		lp[1].shadow_enabled = false
	await _measure("no lamp shadow")
	v.env.ssao_enabled = false
	await _measure("+no ssao")
	v.env.glow_enabled = false
	v.cam.attributes = null
	await _measure("+no glow, dof")
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	await _measure("+no msaa")
	v.set_process(false)
	await _measure("+view frozen")
	r.set_process(false)
	r.set_physics_process(false)
	await _measure("+raid frozen")
	AutoTest.finish(0)
