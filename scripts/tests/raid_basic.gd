extends Node
## Boots a raid, walks, aims, shoots; captures screenshots.


func _raid() -> Raid:
	var main := get_tree().current_scene
	for c in main.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(5)
	var r := _raid()
	if r == null:
		AutoTest.log_msg("no raid")
		AutoTest.finish(1)
		return
	var p := r.player
	# disable enemies spotting during visual test
	p.test_aim = p.global_position + Vector2(120, -20)
	await AutoTest.seconds(0.5)
	await AutoTest.shot("spawn")
	# teleport near first POI to view buildings
	if r.map.pois.size() > 0:
		var rc: Rect2i = r.map.pois[0].rect
		var c := Vector2(rc.position.x + rc.size.x * 0.5, rc.end.y + 3) * MapData.CELL
		p.global_position = c
		p.test_aim = c + Vector2(40, -120)
		await AutoTest.seconds(0.6)
		await AutoTest.shot("poi")
	p.test_move = Vector2(1, 0)
	await AutoTest.seconds(0.6)
	p.test_move = Vector2.ZERO
	p.test_fire = true
	await AutoTest.seconds(0.25)
	await AutoTest.shot("firing")
	await AutoTest.seconds(0.4)
	p.test_fire = false
	r.fog_enabled = false
	await AutoTest.seconds(0.3)
	await AutoTest.shot("nofog")
	AutoTest.log_msg("enemies=%d boxes=%d pois=%d" % [r.enemies.size(), r.boxes.size(), r.map.pois.size()])
	AutoTest.log_msg("fps=%d process=%.2fms physics=%.2fms nodes=%d draw_calls=%d" % [Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	AutoTest.finish(0)
