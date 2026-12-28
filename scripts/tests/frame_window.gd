extends RefCounted
## Wall times over a continuous stretch without screenshots. Report the
## longest run of over-budget frames and the worst moving 60-frame average.


static func measure(label: String, seconds: float) -> Dictionary:
	await AutoTest.seconds(0.8)
	var tree := Game.get_tree()
	var times := PackedInt64Array()
	await tree.process_frame
	var start := Time.get_ticks_usec()
	var last := start
	var over := 0
	var over20 := 0
	var over33 := 0
	var streak := 0
	var longest := 0
	var sum60 := 0
	var worst60 := 0
	while last - start < seconds * 1e6:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var dt := now - last
		last = now
		times.append(dt)
		sum60 += dt
		if times.size() > 60:
			sum60 -= times[-61]
		if times.size() >= 60:
			worst60 = maxi(sum60, worst60)
		if dt * 60 > 1000000:
			over += 1
			streak += 1
			longest = maxi(longest, streak)
		else:
			streak = 0
		if dt >= 20000:
			over20 += 1
		if dt >= 33333:
			over33 += 1
	times.sort()
	var n := times.size()
	var size := tree.root.size
	var fps := n * 1000000.0 / (last - start)
	var min60 := 60e6 / maxi(1, worst60)
	AutoTest.log_msg("pacing %s %dx%d cap=%d vsync=%d n=%d fps=%.2f slowest60=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f over16.67=%d longest=%d over20=%d over33=%d" % [
		label, size.x, size.y, Engine.max_fps, DisplayServer.window_get_vsync_mode(), n, fps, min60,
		times[n / 2] * 0.001, times[ceili(n * 0.95) - 1] * 0.001, times[ceili(n * 0.99) - 1] * 0.001,
		times[-1] * 0.001, over, longest, over20, over33])
	return {"fps": fps, "min60": min60, "over": over, "longest": longest}


static func compare(label: String, caps: String, seconds: float) -> void:
	for value in caps.split(","):
		if value != "default":
			Engine.max_fps = int(value)
		await measure(label, seconds)
