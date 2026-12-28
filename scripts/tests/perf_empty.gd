extends Node


func _measure(n: int) -> String:
	var t0 := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
	var dt := (Time.get_ticks_usec() - t0) / 1e6
	return "fps=%.1f proc=%.2fms" % [n / dt, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0]


func run() -> void:
	await AutoTest.seconds(0.3)
	AutoTest.log_msg("with raid: " + await _measure(10))
	var r: Node = null
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	# remove subsystems one by one
	for name_ in ["hud", "post_rect", "fx", "bullets", "decals", "world"]:
		var n = r.get(name_)
		if n is Node:
			var nn: Node = n
			if name_ == "hud":
				nn = r.ui_layer
			nn.get_parent().remove_child(nn)
			AutoTest.log_msg("without %s: %s" % [name_, await _measure(10)])
	r.set_process(false)
	AutoTest.log_msg("raid process off: " + await _measure(10))
	AutoTest.finish(0)
