extends CanvasLayer
## Optional local measurements for playtests. Wall time keeps hit-stop and
## slow frames observable independently of the simulation's time scale.

var panel := Control.new()
var samples := PackedInt64Array()
var previous_us := 0
var elapsed_us := 0
var pre_draw_us := 0
var post_draw_us := 0
var first_physics_us := 0
var first_input_us := 0
var last_input_us := 0
var input_count := 0
var last_pipelines := 0
var drawn_pipelines := 0
var was_loading := false
var peak_us := 0
var peak_info := ""
var last_quality := -1
var last_scene_id := 0
var over_budget := 0
var streak := 0
var longest := 0
const SLOW_US := 25000
var line := "帧时间采样中…"
var detail := "F3 关闭"
var tint := Kit.TXT


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.draw.connect(_draw_stats)
	add_child(panel)
	last_quality = Game.quality
	get_tree().process_frame.connect(_sample)
	get_tree().physics_frame.connect(_physics_mark)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)
	get_tree().root.size_changed.connect(panel.queue_redraw)
	print("[frames] version=%s graphics=%s driver=%s" % [ProjectSettings.get_setting("application/config/version"),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()])


func _before_draw() -> void:
	pre_draw_us = Time.get_ticks_usec()


func _after_draw() -> void:
	post_draw_us = Time.get_ticks_usec()
	drawn_pipelines = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)


func _input(_event: InputEvent) -> void:
	# Timing only. Never record key codes, mouse coordinates or text.
	last_input_us = Time.get_ticks_usec()
	if first_input_us < post_draw_us:
		first_input_us = last_input_us
	input_count += 1


func _physics_mark() -> void:
	if first_physics_us == 0:
		first_physics_us = Time.get_ticks_usec()


func _sample() -> void:
	var now := Time.get_ticks_usec()
	var scene := get_tree().current_scene
	var scene_id := scene.get_instance_id() if scene else 0
	if previous_us != 0:
		var duration := now - previous_us
		samples.append(duration)
		elapsed_us += duration
		if duration * 60 > 1000000:
			over_budget += 1
			streak += 1
			longest = maxi(longest, streak)
		else:
			streak = 0
		if duration * 60 > 1000000 and duration > peak_us:
			peak_us = duration
			peak_info = _slow_frame(now, scene_id != last_scene_id)
		if elapsed_us >= 1000000 or was_loading != Game.entering:
			_report()
			if was_loading != Game.entering:
				streak = 0
	last_quality = Game.quality
	last_scene_id = scene_id
	last_pipelines = drawn_pipelines
	was_loading = Game.entering
	input_count = 0
	first_physics_us = 0
	previous_us = now


## Wall-clock intervals, not GPU timestamps. The last interval includes
## pacing, input, synchronization and the next frame's physics ticks.
func _slow_frame(now: int, changed: bool) -> String:
	var phases := "draw=unavailable"
	if previous_us <= pre_draw_us and pre_draw_us <= post_draw_us and post_draw_us <= now:
		phases = "process_ms=%.2f draw_ms=%.2f next_ms=%.2f" % [
			(pre_draw_us - previous_us) * 0.001, (post_draw_us - pre_draw_us) * 0.001, (now - post_draw_us) * 0.001]
		var first := first_physics_us if first_physics_us >= post_draw_us else now
		phases += " before_physics_ms=%.2f physics_window_ms=%.2f" % [(first - post_draw_us) * 0.001, (now - first) * 0.001]
		if first_input_us >= post_draw_us and input_count > 0:
			phases += " input_first_ms=%.2f input_last_ms=%.2f" % [
				(first_input_us - post_draw_us) * 0.001, (last_input_us - post_draw_us) * 0.001]
	phases += " events=%d draw_compiles=%d loading=%s" % [input_count, drawn_pipelines - last_pipelines, Game.entering or was_loading]
	phases += " audio_pending=%d icons_pending=%d" % [Sfx._coming.size(), Icons._jobs.size()]
	var scene := get_tree().current_scene
	var where := "loading"
	var ui := "none"
	if scene:
		for child in scene.get_children():
			if not child is Raid:
				continue
			where = "title" if child.title_mode else child.mode
			if child.player and child.player.riding():
				phases += " riding=" + str(child.transport.active.kind)
			if child.mode == "raid" and child.map:
				where += "/" + child.map.region
			if child.hud:
				var modal: Control = child.hud.inv_ui
				if is_instance_valid(modal) and modal.get_script():
					ui = modal.get_script().resource_path.get_file().get_basename()
					if "page" in modal:
						ui += "/" + str(modal.get("page"))
					elif modal is InvUI and modal.other:
						ui += "/container"
				elif child.hud.big_map:
					ui = "map"
			break
	return "at_ms=%d scene=%s ui=%s paused=%s q=%d->%d scene_change=%s focus=%s %s" % [
		now / 1000, where, ui, get_tree().paused, last_quality, Game.quality, changed, get_window().has_focus(), phases]


func _flush_peak() -> void:
	if peak_us:
		print("[frames-slow] ms=%.2f %s" % [peak_us * 0.001, peak_info])
		peak_us = 0
		peak_info = ""


func _exit_tree() -> void:
	_flush_peak()


func _report() -> void:
	samples.sort()
	var n := samples.size()
	var fps := n * 1000000.0 / elapsed_us
	var p95 := samples[ceili(n * 0.95) - 1] / 1000.0
	var worst := samples[n - 1] / 1000.0
	var size := get_viewport().get_window().size
	line = "帧时间采样中…" if was_loading else "%.0f FPS   最慢 %.1f ms" % [fps, worst]
	detail = "%d × %d   %s画质" % [size.x, size.y, Game.quality_name()]
	tint = Kit.ACC if peak_us >= SLOW_US and not was_loading else Kit.GREEN
	panel.queue_redraw()
	print("[frames] n=%d fps=%.1f p95_ms=%.2f max_ms=%.2f size=%dx%d quality=%d cap=%d over_60hz=%d streak=%d fine=%s loading=%s" % [
		n, fps, p95, worst, size.x, size.y, Game.quality, Engine.max_fps, over_budget, longest, Game.fine_shadows, was_loading])
	_flush_peak()
	samples.clear()
	elapsed_us = 0
	over_budget = 0
	longest = 0


func _draw_stats() -> void:
	var w := maxf(118.0, Kit.width(line, Kit.M) + 12.0)
	var vw := Game.view_size().x
	Kit.plate(panel, Rect2(vw - 8.0 - w, 74, w, 30))
	Kit.text(panel, Vector2(vw - 14.0, 86), line, tint, Kit.M, 1.0)
	Kit.text(panel, Vector2(vw - 14.0, 98), detail, Kit.TXT, Kit.S, 1.0)
