extends Node
## The level scenes as the editor shows them: pictures from above and from near by. --levels=camp,forest --start=none
## --at=113x55,20x30 (cells) looks at those spots only.

func run() -> void:
	var list: Array = ["camp", "forest", "town", "institute"]
	var at: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--levels="):
			list = Array(a.get_slice("=", 1).split(","))
		if a.begins_with("--at="):
			for q in a.get_slice("=", 1).split(","):
				at.append(Vector2(float(q.get_slice("x", 0)), float(q.get_slice("x", 1))))
	var cam := Camera3D.new()
	cam.far = 600.0
	add_child(cam)
	cam.current = true
	for nm: String in list:
		var t := Time.get_ticks_msec()
		var lv: Level = (load(LevelLoad.path(nm)) as PackedScene).instantiate()
		var t1 := Time.get_ticks_msec()
		add_child(lv)
		lv.add_child((load(LevelLoad.DIR + nm + "/preview/preview.scn") as PackedScene).instantiate())
		AutoTest.log_msg("%s: %s, %d x %d m, %d ms to load, %d items" % [nm, lv.名称, lv.网格.cw, lv.网格.ch, t1 - t, lv.items().size()])
		for g in lv.get_children():
			AutoTest.log_msg("   %s: %d" % [g.name, g.get_child_count()])
		var mid := Vector3(lv.网格.cw * 0.5, 0, lv.网格.ch * 0.5)
		if at.is_empty():
			cam.position = mid + Vector3(0, lv.网格.cw * 0.62, lv.网格.ch * 0.42)
			cam.look_at(mid)
			await AutoTest.seconds(1.5)
			await AutoTest.shot(nm + "_all")
			lv.显示屋顶 = false
			lv.显示树木 = false
			await AutoTest.seconds(0.4)
			await AutoTest.shot(nm + "_open")
			lv.显示屋顶 = true
			lv.显示树木 = true
			at = [Vector2(mid.x, mid.z)]
		for q: Vector2 in at:
			mid = Vector3(q.x, 0, q.y)
			cam.position = mid + Vector3(11, 15, 17)
			cam.look_at(mid)
			await AutoTest.seconds(0.6)
			await AutoTest.shot(nm + "_near")
		lv.queue_free()
		await AutoTest.frames(3)
	AutoTest.log_msg("PASS")
	AutoTest.finish(0)
