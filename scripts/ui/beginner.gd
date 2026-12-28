extends RefCounted
## Non-blocking assistance. Progress is scoped to the current save.
const PAGES := [
	["营地", "在营地接取第一份任务", [
		["WASD", "移动", "按住 Shift 冲刺，Z / C 转动镜头；营地和外环没有敌人。"],
		["M", "查看地图", "金色菱形标出主线。找到林博士所在的房子。"],
		["E", "与林博士对话", "选「任务」，再选「监听」并按 E 接受。"],
		["Tab", "检查背包", "带上枪、匹配的子弹和药品，去大门选「战斗行动」。"]]],
	["战斗", "活着到达目标", [
		["Ctrl", "慢走", "听到脚步先停下，利用树干和墙壁避开视线。"],
		["右键", "机瞄", "按住举枪进机瞄，准星收紧、移动变慢但单发更准；松开是腰射。"],
		["R", "换弹", "躲到掩体后换弹。用 1、2 切换武器。"],
		["V", "近战/枪托", "持枪时按 V 用枪托砸；空手是左右拳，带刀则挥刀。"]]],
	["行动", "完成「监听」", [
		["M", "查看目标", "跟随金色菱形去木屋，蓝色菱形是支线。"],
		["E", "调查物品", "靠近后操作，留在范围内，等进度条走完。"],
		["J", "查看进度", "先翻值班簿，再到中继站接监听器，最后启动录音。"],
		["30 s", "守住录音点", "录音会引来两波敌人。先补满弹匣，再找掩体防守。"]]],
	["撤离", "把物资带回营地", [
		["E", "搜索", "到箱子旁查看物资，放入背包后才能带走。"],
		["M", "找撤离点", "优先选择绿色标记。有条件的出口先看要求。"],
		["等待", "撤离", "在撤离圈内等倒计时结束。阵亡会丢失随身装备。"],
		["E", "交付任务", "返回营地找委托人。缺钱买枪时可向门口的老周申请救济。"]]]
]

var target := Vector2.INF
var waypoint := Vector2.INF
var destination := {}
var last_from := Vector2i(-1, -1)
var last_goal := Vector2.INF
var last_point := Vector2.INF
var heading := ""
var action := ""
var key := ""
var step := 0
var cooldown := 0.0
var extract_tip_at := -1.0


static func enabled() -> bool:
	return Game.hints.get("beginner", false)


func reset() -> void:
	for id in ["begin_walk", "begin_map", "begin_bag", "begin_fieldmap", "begin_outermap"]:
		Game.hints.erase(id)
	cooldown = 0.0


func navigate(pin: Dictionary) -> void:
	destination = pin.duplicate()
	heading = ""
	cooldown = 0.0


func _waypoint(r: Raid, goal: Vector2) -> Vector2:
	var from := r.player.global_position
	var cell := r.map.cell_of(from)
	if cell != last_from or last_goal != goal:
		last_from = cell
		last_goal = goal
		var path := r.find_path(from, goal)
		last_point = path[mini(3, path.size() - 1)] if path.size() > 1 else goal
	return last_point


func _show_step(n: int, name_: String, k: String, text: String) -> void:
	step = n
	heading = name_
	action = text
	key = k


func _point(r: Raid, kind: String) -> void:
	for it in r.interacts:
		if it.kind == kind and not it.get("off", false):
			target = it.pos
			return


func update(r: Raid, delta: float) -> void:
	if (not enabled() and destination.is_empty()) or r.title_mode or r.player == null or r.state != "play":
		return
	if r.hud.big_map:
		Game.hints["begin_outermap" if r.is_outskirts() else ("begin_map" if r.is_hub() else "begin_fieldmap")] = true
		cooldown = 0
		return
	if r.hud.inv_ui != null:
		cooldown = 0
		return
	cooldown -= delta
	if cooldown > 0:
		return
	cooldown = 0.12
	heading = ""
	target = Vector2.INF
	waypoint = Vector2.INF
	var p := r.player
	if not destination.is_empty():
		var goal: Vector2 = destination.pos
		var near_goal: bool = p.global_position.distance_to(goal) < 24
		if destination.kind == "ride":
			near_goal = p.riding() or not r.transport.nearby().is_empty()
		else:
			near_goal = r.nearest_interact().get("pos", Vector2.INF) == goal
		if near_goal:
			destination = {}
			return
		target = goal
		waypoint = _waypoint(r, goal)
		_show_step(0, destination.label, "M", "沿箭头前往目标，打开地图可更换或取消。")
		return
	if r.is_outskirts():
		if not Game.hints.has("begin_outermap"):
			_show_step(0, "安全外环", "M", "查看车库、猎棚和医护站。按 Q 上下车。")
		return
	if "m_listen" in Game.quests_done:
		return
	var status := Game.quest_state("m_listen")
	if not r.is_hub():
		if r.raid_time < 4.7 or not r.current_extract.is_empty():
			return
		if status == "ready":
			if extract_tip_at < 0:
				extract_tip_at = r.raid_time
			if r.raid_time - extract_tip_at < 12:
				_show_step(0, "准备撤离", "M", "找绿色撤离点，进入圈内等倒计时结束。")
			return
		var it := r.nearest_interact()
		if status == "active" and (it.get("id") == "relay_tap" or (it.get("id") == "part" and it.run.id == "m_listen")):
			if it.label == "开始录音":
				_show_step(0, "准备防守", "E", "录音持续 30 秒，会来两波敌人。先换弹，找掩体。")
			else:
				_show_step(0, it.label, "E", "按一次开始，留在附近，等进度条走完。")
		elif r.raid_time < 28 and not Game.hints.has("begin_fieldmap"):
			_show_step(0, "先看地图", "M", "金色是主线，绿色是撤离点。记住撤离方向。")
		elif r.raid_time < 17:
			_show_step(0, "警戒", "Ctrl", "慢走靠近掩体。按住右键机瞄，左键开火，R 换弹。")
		return
	var near: String = r.nearest_interact().get("kind", "")
	if status == "ready":
		_point(r, "scientist")
		_show_step(5, "返回营地", "E", "找林博士，选择「任务」并交付「监听」。")
	elif status == "active":
		_point(r, "deploy")
		if not Game.hints.has("begin_bag") and near != "deploy":
			_show_step(4, "出发准备", "Tab", "检查武器、备弹和药品，然后前往营地大门。")
		else:
			_show_step(5, "前往第四林场", "E", "到大门选择「战斗行动」，确认地区后出发。")
	else:
		_point(r, "scientist")
		if p.global_position.distance_to(r.map.player_spawn) >= 18 or near == "scientist":
			Game.hints["begin_walk"] = true
		if not Game.hints.has("begin_walk"):
			_show_step(1, "熟悉营地", "WASD", "移动几步，Z / C 转动镜头，按住 Shift 冲刺。")
		elif not Game.hints.has("begin_map") and near != "scientist":
			_show_step(2, "找到林博士", "M", "打开地图看金色菱形，再按 M 收起地图。")
		else:
			_show_step(3, "接取主线", "E", "靠近林博士，选「任务」，再接受「监听」。")
	if p.riding():
		heading = ""
	elif near == "" and target.is_finite():
		waypoint = _waypoint(r, target)


func draw(h, r: Raid) -> void:
	var manual := not destination.is_empty()
	if (not enabled() and not manual) or heading == "" or r.state != "play" or h.report_t > 0 or not h.notes.is_empty():
		return
	if not r.is_hub() and (h.boss_t > 0 or not r.current_extract.is_empty() or (r.story and not r.story.task.is_empty())):
		return
	var vs := Game.view_size()
	var action_lines: Array = Kit.wrap(action, 218.0, Kit.S)
	var label := "新手引导" + ("  %d/5" % step if step > 0 else "")
	if manual:
		label = "地图指路"
	var distance := ceili(r.player.global_position.distance_to(target) / MapData.CELL) if manual else 0
	var hint_w := Kit.width("%d 米" % distance, Kit.S) if manual else (maxf(Kit.width("F1", Kit.S) + 5.0, 10.0) + 3.0 + Kit.width("指南", Kit.S))
	var head_w := 18.0 + Kit.width(label, Kit.S, true) + 6.0 + Kit.width(heading, Kit.S, true) + hint_w + 10.0
	var cap_w := maxf(Kit.width(key, Kit.S) + 5.0, 10.0)
	var line_w := 0.0
	for l in action_lines:
		line_w = maxf(line_w, Kit.width(l, Kit.S))
	var w := clampf(maxf(head_w, 13.0 + cap_w + line_w + 9.0), 140.0, 286.0)
	var x := clampf((vs.x - w) * 0.5, 184.0, vs.x - 94.0 - w)
	var y := 8.0
	var box := Rect2(x, y, w, 22.0 + (action_lines.size() - 1) * 9.2)
	Kit.plate(h, box, 1.0, Color(Kit.GOLD, 0.42))
	h.draw_rect(Rect2(x, y, 2, box.size.y), Kit.GOLD)
	Kit.text(h, Vector2(x + 9, y + 8.7), label, Kit.GOLD, Kit.S, 0, true)
	Kit.text(h, Vector2(x + 9 + Kit.width(label, Kit.S, true) + 6.0, y + 8.7), heading, Kit.TXT, Kit.S, 0, true)
	if manual:
		Kit.text(h, Vector2(box.end.x - 9, y + 8.7), "%d 米" % distance, Kit.GOLD, Kit.S, 1)
	else:
		Kit.keys(h, Vector2(box.end.x - 9, y + 8.7), [["F1", "指南"]], 1.0, Kit.DIM)
	Kit.cap(h, Vector2(x + 9, y + 18.4), key, Kit.ACC)
	for i in action_lines.size():
		Kit.text(h, Vector2(x + 9 + cap_w + 3.0, y + 18.4 + i * 9.2), action_lines[i], Kit.TXT, Kit.S)
	if not waypoint.is_finite() or (r.player.riding() and not manual):
		return
	var at: Vector2 = h._to_screen(waypoint)
	var feet: Vector2 = h._to_screen(r.player.global_position)
	if feet.distance_to(at) < 12:
		return
	var d := feet.direction_to(at)
	var pos := feet + d * 43.0
	Kit.disc(h, pos, 7.0, Color(0.05, 0.05, 0.04, 0.84))
	Kit.arrow(h, pos, d, 4.5, Kit.GOLD)
