extends Control
## In-raid HUD (style A): vitals, weapon, zone, minimap, crosshair, prompts, end screens.

const TXT := Kit.TXT
const DIM := Kit.DIM
const ACC := Kit.ACC
const GREEN := Kit.GREEN
const RED := Color8(204, 62, 50)
const GOLD := Kit.GOLD
const Reticle := preload("res://scripts/ui/reticle.gd")
const MONEY := Color8(240, 214, 146)
const MAP_PAD := 70                # dark wood around the map picture (cells)
const SQUASH := 0.731              # the camera looks down at 47 degrees: sin

var raid: Node
var minimap_tex: ImageTexture
var barks: Array = []
var inv_ui: Control = null
var big_map := false
var guide := preload("res://scripts/ui/beginner.gd").new()
var map_hits: Array[Dictionary] = []
var _camp_map_stamp := 0
var _camp_pins: Array = []
var _map_cursor := Control.new()
var _map_xform := Transform2D.IDENTITY
var _map_covers_world := false
const MAP_CLOSE := Rect2(574, 5, 61, 23)
var msg := ""
var msg_t := 0.0
var xp_pops: Array = []   # {text, t}
var report: Array = []    # camp report lines
var report_t := 0.0
var report_title := ""
var notes: Array = []     # in-raid event notices {text, col, t}


## Event notice (radio chatter, weather, supply drops...): stacks under the zone panel.
func notify(text: String, col := Color8(220, 214, 192)) -> void:
	notes.append({"text": text, "col": col, "t": 7.0})
	if notes.size() > 3:
		notes.pop_front()
	Sfx.ui("radio", -8.0)


var _view_seen := Vector2.ZERO


func _corner_offset(kind: int) -> Vector2:
	var vs := Game.view_size()
	match kind:
		0:
			return Vector2.ZERO
		1:
			return Vector2(vs.x - Game.VIEW.x, 0.0)
		2:
			return Vector2(0.0, vs.y - Game.VIEW.y)
		_:
			return vs - Game.VIEW


func _corners() -> Array:
	var out: Array = []
	for i in 4:
		var r: Rect2 = CORNERS[i]
		r.position += _corner_offset(i)
		out.append(r)
	return out


func _layout_plates() -> void:
	_view_seen = Game.view_size()
	for k in 4:
		var q: Control = plates[k]
		q.position = _corner_offset(k)
		q.size = Game.VIEW
		q.queue_redraw()
	_map_cursor.position = Vector2.ZERO
	_map_cursor.size = _view_seen
	_map_cursor.queue_redraw()
	_camp_map_stamp = 0
	queue_redraw()


## Center of the free strip between the top-left panel and the minimap.
func _top_center(w: float) -> float:
	var vs := Game.view_size()
	var lo := 184.0 + w * 0.5
	var hi := vs.x - 94.0 - w * 0.5
	if lo > hi:
		return vs.x * 0.5
	return clampf(vs.x * 0.5, lo, hi)


## Bottom edge of the compact top-left panel, for keeping world markers clear of it.
func _top_left_bottom() -> float:
	if raid.is_hub():
		return 21.0 if top_rows.is_empty() else 27.0 + top_rows.size() * 9.5
	var n := goal_lines.size()
	return 31.0 if n == 0 else 8.0 + 26.5 + n * 9.5


func _map_close_rect() -> Rect2:
	return Rect2(Game.view_size().x - 66.0, 5.0, 61.0, 23.0)


func _ready() -> void:
	Game.fit_full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 4:
		var q := Plates.new()
		plates.append(q)
		q.kind = k
		q.hud = self
		q.anchor_left = 0.0
		q.anchor_top = 0.0
		q.anchor_right = 0.0
		q.anchor_bottom = 0.0
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		q.show_behind_parent = true
		add_child(q)
	_build_minimap()
	_map_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_cursor.visible = false
	_map_cursor.draw.connect(_draw_map_cursor)
	add_child(_map_cursor)
	_layout_plates()
	if not get_viewport().size_changed.is_connected(_layout_plates):
		get_viewport().size_changed.connect(_layout_plates)      # keep corners pinned even while the tree is paused
	Game.xp_gained.connect(_on_xp)
	Game.leveled_up.connect(_on_level)
	Game.quest_changed.connect(_on_quest)
	if raid.is_hub() and not raid.title_mode:
		show_camp_report.call_deferred()


## Show what the camp produced since the player last looked (production goes to the stash).
func show_camp_report() -> void:
	if raid.is_outskirts():
		if guide.enabled():
			return
		report_title = "营地外环 · 安全区"
		report = Kit.wrap("外环没有敌人和倒计时。按 M 看长路和水面，骑自行车前往远端车库、猎棚和医护站。入口处按 E 回营地。", 316.0)
		report_t = 10.0
		return
	if Game.raids == 0 and Story.active().is_empty() and Story.index() == 0 and Game.base_log.is_empty():
		if guide.enabled():
			return
		report_title = "守林人营地 · 安全区"
		report = Kit.wrap("按 M 找金色菱形标出的林博士，按 E 对话，选「任务」接取「监听」。去大门按 E 选「战斗行动」前往第四林场。", 316.0)
		report_t = 10.0
		return
	if Game.can_claim_relief():
		report_title = "营地救济"
		report = Kit.wrap("买不起枪和配套子弹？在出口旁找哨兵老周按 E 领应急装备。受伤可以先去篝火休息。", 316.0)
		report_t = 10.0
		return
	var award := Game.service_award()
	if award.get("ready", false) and Game.base_log.is_empty():
		report_title = "守林人嘉奖"
		report = Kit.wrap("找出口旁的哨兵老周领取%s。领取后到仓库装备，每份只能领一次。" % Items.name_of(award.id), 316.0)
		report_t = 9.0
		return
	if Game.base_log.is_empty():
		var built := false
		for f in Base.FAC:
			if Base.level(f) > 0:
				built = true
		if not built and Game.day <= 3 and not guide.enabled():
			report = Kit.wrap("营地里有几块用木桩围起来的空地，走近按 E 就能建造设施：工作台、净水器、医疗站……", 316.0)
			report_title = "提示"
			report_t = 9.0
		return
	report_title = "营地报告（物资已放入仓库）"
	report = []
	for l in Game.base_log.slice(-3):
		report.append_array(Kit.wrap(l, 316.0))
	Game.base_log.clear()
	report_t = 8.0


func _exit_tree() -> void:
	_cover_world(false)
	if Game.xp_gained.is_connected(_on_xp):
		Game.xp_gained.disconnect(_on_xp)
		Game.leveled_up.disconnect(_on_level)
		Game.quest_changed.disconnect(_on_quest)


## A quest the player has taken moved on.
func _on_quest(id: String, ready_: bool) -> void:
	var d := Quests.get_def(id)
	if d.is_empty() or raid.title_mode:
		return
	if ready_:
		notify(("主线达成：%s" if Quests.is_main(id) else "支线达成：%s") % d.name, GOLD if Quests.is_main(id) else GREEN)
	elif Game.quest_progress(id) != "":
		toast(("主线 · " if Quests.is_main(id) else "支线 · ") + "%s  %s" % [d.name, Game.quest_progress(id)])


func _on_xp(n: int, reason: String) -> void:
	xp_pops.append({"text": "+%d 经验 %s" % [n, reason], "t": 1.6})
	if xp_pops.size() > 4:
		xp_pops.pop_front()


func _on_level(lv: int) -> void:
	toast("升级！等级 %d · 技能点 +1（K 打开技能）" % lv, 3.5)
	Sfx.ui("ui_buy")


func _build_minimap() -> void:
	var m: MapData = raid.map
	var img := Image.create(m.cw + MAP_PAD * 2, m.ch + MAP_PAD * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color8(24, 32, 25) if not m.snowy() else Color8(58, 64, 72))
	var cols := {0: Color8(46, 60, 40), 1: Color8(96, 82, 60), 2: Color8(92, 94, 92), 3: Color8(70, 72, 76),
		4: Color8(40, 56, 72), 5: Color8(96, 74, 52), 6: Color8(128, 138, 152), 7: Color8(104, 116, 118)}
	var snowy := m.snowy()
	if snowy:
		cols[2] = Color8(100, 102, 104)
		cols[3] = Color8(58, 61, 66)
	for cy in m.ch:
		for cx in m.cw:
			var c: Color = cols.get(m.get_t(cx * 2, cy * 2), cols[0])
			if m.wall_at(Vector2i(cx, cy)) >= 0:
				c = Color8(180, 176, 166) if not snowy else (Color8(34, 36, 42) if not m.windows.has(Vector2i(cx, cy)) else Color8(70, 92, 110))
			elif snowy and m.is_solid(Vector2i(cx, cy)):
				c = c.darkened(0.3)
			elif m.is_solid(Vector2i(cx, cy)) and m.get_t(cx * 2, cy * 2) == 0:
				c = Color8(30, 42, 30)
			img.set_pixel(cx + MAP_PAD, cy + MAP_PAD, c)
	img.generate_mipmaps()
	minimap_tex = ImageTexture.create_from_image(img)


## Camera yaw used by the map, minimap and compass (same angle as View3D).
func _view_yaw() -> float:
	if raid != null and raid.view3d != null:
		return raid.view3d.camera_yaw()
	return PI * 0.25


## Cells of the map -> screen, turned the way the camera looks: up on the map is up in the picture.
func _map_xf(at: Vector2, scale_: float, focus: Vector2) -> Transform2D:
	var c := cos(_view_yaw())
	var s := sin(_view_yaw())
	var t := Transform2D(Vector2(scale_ * c, scale_ * s * SQUASH), Vector2(-scale_ * s, scale_ * c * SQUASH), Vector2.ZERO)
	t.origin = at - t * focus
	return t


## Direction on the ground -> direction on the screen.
func _dir_on_screen(d: Vector2) -> Vector2:
	var c := cos(_view_yaw())
	var s := sin(_view_yaw())
	return Vector2(d.x * c - d.y * s, (d.x * s + d.y * c) * SQUASH).normalized()


func _arrow(at: Vector2, d: Vector2, r: float, col: Color) -> void:
	Kit.arrow(cv, at, d, r, col)


func _process(delta: float) -> void:
	if Game.view_size() != _view_seen:
		_layout_plates()
	for b in barks:
		b.t -= delta
	barks = barks.filter(func(b): return b.t > 0.0 and is_instance_valid(b.who) and (b.late or not b.who.get("dead")))
	msg_t -= delta
	report_t -= delta
	for n in notes:
		n.t -= delta
	notes = notes.filter(func(n): return n.t > 0.0)
	for x in xp_pops:
		x.t -= delta
	xp_pops = xp_pops.filter(func(x): return x.t > 0.0)
	if Input.is_action_just_pressed("map") and inv_ui == null:
		_show_map(not big_map)
	guide.update(raid, delta)
	if raid.state != "play" and raid.state_t > 1.5:
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("fire") or (AutoTest.active and raid.state_t > 2.5 and false):
			_leave()
	var on := inv_ui == null and not big_map
	if on:
		_look_behind(delta)
	for q in plates:
		q.visible = on
		q.due -= delta
		q.modulate.a = move_toward(q.modulate.a, 0.28 if q.over else 1.0, delta * 5.0)
	if on and raid.player:
		_refresh_plates()
	var camp_map: bool = big_map and raid.is_hub() and inv_ui == null
	_cover_world(camp_map)
	_map_cursor.visible = camp_map
	if camp_map:
		# Cache the chart and its labels. The cursor follows the player
		# independently, including while steering or reversing.
		_map_cursor.queue_redraw()
		var mouse := get_local_mouse_position()
		var hover := -2 if _map_close_rect().has_point(mouse) else -1
		for i in map_hits.size():
			var hit := map_hits[i]
			if hit.box.has_point(mouse) or mouse.distance_squared_to(hit.at) < 64:
				hover = i
				break
		var stamp := [hover, guide.destination.get("pos"), Game.ui_scale, raid.player.riding()].hash()
		if stamp == _camp_map_stamp and not map_hits.is_empty():
			return
		_camp_map_stamp = stamp
	else:
		_camp_map_stamp = 0
		_camp_pins.clear()
	queue_redraw()


var behind_t := 0.0


## A plate lets the world through while the player aims at something under it or an enemy he sees stands there.
func _look_behind(delta: float) -> void:
	behind_t -= delta
	if behind_t > 0.0 or raid.player == null:
		return
	behind_t = 0.12
	for q in plates:
		q.over = false
	if raid.is_hub() or raid.state != "play" or raid.view3d == null:
		return
	var pts: Array[Vector2] = [get_local_mouse_position()]
	for m in raid.view3d.shown:
		if is_instance_valid(m.a) and not m.a.dead and m.a != raid.player and m.a.modulate.a > 0.5 and m.a.hostile_to(raid.player):
			pts.append(_to_screen(m.a.global_position, 12.0))
	var corners := _corners()
	for i in 4:
		var c: Rect2 = corners[i].grow(8.0)
		for s in pts:
			if c.has_point(s):
				plates[i].over = true
				break


## Draws a plate anew when what it shows has changed, one in a frame at the most.
func _refresh_plates() -> void:
	plates_i += 1
	for k in 4:
		var q := plates[(plates_i + k) % 4]
		if q.due > 0.0:
			continue
		q.due = 0.1 if q.kind == 0 else 0.05
		var s := _shows(q.kind)
		if s != q.sig or s == 0:
			q.sig = s
			q.queue_redraw()
			return


## A number for what a plate would show now; 0: it moves all the time.
func _shows(kind: int) -> int:
	var p: Player = raid.player
	match kind:
		1:
			var v := [(p.global_position / 5.0).round(), int(p.aim_dir.angle() * 16.0), _nav_marks(), raid.extracts.size()]
			for e in raid.friends:
				if is_instance_valid(e):
					v.append((e.global_position / 16.0).round())
			return v.hash()
		2:
			if not xp_pops.is_empty() or p.use_timer > 0.0:
				return 0
			return [ceili(p.hp), int(p.max_hp), int(p.stamina / p.max_stamina * 210.0), p.stamina_lock > 0.0, int(Game.food), int(Game.water),
				int(raid.carried_weight() * 10.0), Game.level, Game.xp, Game.skill_points, p.bleed > 0.0, p.fracture, int(Game.rad),
				raid.rad_dose > 0.0, int(p.armor.get("durability", -1.0)), int(Game.rad_hp_cap())].hash()
		3:
			if raid.is_hub():
				return 2 if p.riding() else 1
			if p.riding():
				return 0
			if p.weapon == null:
				return [2, p.stones, ceili(p.stone_cd)].hash()
			var git: Dictionary = Game.gear.get("w%d" % p.slot_i, {})
			return [p.weapon.id, p.weapon.ammo, p.weapon.mode_i, p.weapon.jammed, p.weapon.is_reloading(), p.weapon.clearing, p.slot_i, git.get("id", ""),
				raid.inv_count_caliber(p.weapon.def.get("caliber", "")), int(Items.cond_of(git)) if not git.is_empty() else -1, p.grenade_count(), p.stones, ceili(p.stone_cd), git.get("data", {}).get("mods", {}), Icons.made].hash()
	return 0


func _cover_world(covered: bool) -> void:
	# Only the opaque safe-zone map covers all of the 3D view. Keep
	# simulation and the camera running, and restore on every exit path.
	if covered == _map_covers_world:
		return
	var vp := get_viewport()
	if covered and (not raid.view3d or vp.disable_3d):
		return
	vp.disable_3d = covered
	_map_covers_world = covered


func _draw_map_cursor() -> void:
	var pp: Vector2 = _map_xform * (raid.player.global_position / MapData.CELL)
	var dir := _dir_on_screen(raid.player.aim_dir)
	Kit.arrow(_map_cursor, pp, dir, 7.4, Color(0, 0, 0, 0.8))
	Kit.arrow(_map_cursor, pp, dir, 5.8, Kit.BLUE if raid.player.riding() else Color.WHITE)


func _show_map(show: bool) -> void:
	big_map = show
	if not show:
		_cover_world(false)
		_map_cursor.hide()
		queue_redraw()
	map_hits.clear()
	_camp_pins.clear()
	_camp_map_stamp = 0
	if raid.is_hub():
		Game.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if show else Input.MOUSE_MODE_CONFINED_HIDDEN)


func _map_click(ev: InputEventMouseButton) -> void:
	var at := get_global_transform_with_canvas().affine_inverse() * ev.position
	if ev.button_index == MOUSE_BUTTON_RIGHT:
		guide.navigate({})
		Sfx.ui("ui_close")
		_show_map(false)
	elif ev.button_index == MOUSE_BUTTON_LEFT:
		if _map_close_rect().has_point(at):
			_show_map(false)
			return
		var best := INF
		var chosen := {}
		for hit in map_hits:
			var d: float = hit.at.distance_to(at)
			if hit.box.has_point(at):
				d = 0
			if d < 9 and d < best:
				chosen = hit.pin
				best = d
		if not chosen.is_empty():
			guide.navigate(chosen)
			report_t = 0
			Sfx.ui("click")
			_show_map(false)


func _unhandled_input(event: InputEvent) -> void:
	if raid.state != "play" or raid.player.dead:
		return
	if big_map and inv_ui == null:
		if raid.is_hub() and event is InputEventMouseButton and event.pressed:
			_map_click(event)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("pause"):
			_show_map(false)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("inventory") or event.is_action_pressed("journal") or event.is_action_pressed("skills") or (event is InputEventKey and event.physical_keycode == KEY_F1):
			_show_map(false)
		elif event.is_action_pressed("interact") or event.is_action_pressed("ride"):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F1 and inv_ui == null:
		_pause_menu(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory") and inv_ui == null:
		open_inventory(raid.transport.active.box if raid.player.riding() and not raid.is_hub() else null)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("skills") and inv_ui == null:
		open_skills()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal") and inv_ui == null:
		open_quests()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") and inv_ui == null:
		_pause_menu()
		get_viewport().set_input_as_handled()


func _pause_menu(open_guide := false) -> void:
	if inv_ui:
		return
	var d := preload("res://scripts/ui/pause_menu.gd").new()
	d.raid = raid
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	d.closed.connect(func(): get_tree().paused = false)
	_open_modal(d)
	if open_guide:
		d.open_guide(true)


func open_inventory(box: Node) -> void:
	if inv_ui != null:
		return
	if guide.enabled() and raid.mode == "hub" and box == null:
		Game.hints["begin_bag"] = true
	raid.sync_gear_from_player()
	var ui := InvUI.new()
	ui.raid = raid
	if box:
		ui.other = box.inv
		ui.other_box = box
		ui.other_title = box.title
	inv_ui = ui
	raid.ui_open = true
	raid.player.input_enabled = false
	raid.player.test_fire = false
	ui.closed.connect(_on_inv_closed)
	get_parent().add_child(ui)


func open_skills() -> void:
	var ui := SkillUI.new()
	_open_modal(ui)


func _open_modal(ui: Control) -> void:
	raid.sync_gear_from_player()
	inv_ui = ui
	raid.ui_open = true
	raid.player.input_enabled = false
	ui.closed.connect(_on_inv_closed)
	get_parent().add_child(ui)


func hub_interact(it: Dictionary) -> void:
	match it.kind:
		"stash":
			var ui := InvUI.new()
			ui.raid = raid
			ui.other = Game.stash
			ui.other_title = "仓库"
			ui.closed.connect(Game.save_game)
			_open_modal(ui)
		"trader", "scientist", "hunter", "mechanic", "medic":
			_npc_dialog(it.kind)
		"rest":
			_rest_dialog()
		"deploy":
			_gate_dialog()
		"return_camp":
			_return_camp()
		"plot":
			plot_dialog(it.fac)
		"range_table":
			range_table_dialog()
		"guard":
			_guard_dialog()


## Build / upgrade a camp facility (and its actions).
func plot_dialog(fac: String) -> void:
	var d := Dialog.new()
	d.rect = Rect2(150, 50, 340, 260)
	var fd: Dictionary = Base.FAC[fac]
	var lv := Base.level(fac)
	var body: String = fd.desc + "\n"
	if lv > 0:
		body += "+当前 Lv%d：%s\n" % [lv, fd.levels[lv - 1].text]
	var nd := Base.next_def(fac)
	if nd.is_empty():
		body += "~已经是最高等级。\n"
	else:
		body += "%s Lv%d：%s\n" % ["建造" if lv == 0 else "升级到", lv + 1, nd.text]
		for r in nd.req:
			var ok: bool = Base.level(r) >= int(nd.req[r])
			body += "%s需要 %s Lv%d\n" % ["+" if ok else "!", Base.FAC[r].name, int(nd.req[r])]
		body += "%s资金 %d（现有 %d）\n" % ["~" if Game.money >= int(nd.money) else "!", int(nd.money), Game.money]
		for m in nd.mats:
			var hv := Base.have(m[0])
			body += "%s%s ×%d（现有 %d）\n" % ["~" if hv >= int(m[1]) else "!", Items.name_of(m[0]), int(m[1]), hv]
	var opts: Array = []
	if not nd.is_empty():
		var cb: Array = Base.can_build(fac)
		var lbl := ("建造" if lv == 0 else "升级") + ("" if cb[0] else "（%s）" % cb[1])
		opts.append([lbl, func():
			if Base.build(fac):
				Sfx.ui("build")
				raid.on_facility_built(fac)
				toast("%s 已%s到 Lv%d" % [fd.name, "建造" if lv == 0 else "升级", Base.level(fac)])
				Game.save_game()
			d.close(), cb[0], ACC])
	if fac == "workbench" and lv >= 1:
		opts.append(["制作物品", func():
			d.close()
			_open_modal(CraftUI.new()), true])
		opts.append(["维修武器和护甲", func():
			d.close()
			_repair_dialog(), true])
	if fac == "radio" and lv >= 1:
		opts.append(["收听今日情报", func():
			d.close()
			_intel_dialog(), true])
	if not nd.is_empty():
		var pinned := Base.plan() == fac
		opts.append(["取消追踪" if pinned else "追踪建造材料 · 按 M 查看", func():
			Base.track("" if pinned else fac)
			Game.save_game()
			d.close()
			toast("已取消追踪" if pinned else "已追踪%s Lv%d · 按 M 查看材料" % [fd.name, lv + 1]), true, GOLD])
	opts.append(["离开", d.close, true])
	d.set_content(fd.name + (" Lv%d" % lv if lv > 0 else "（未建造）"), body, opts)
	_open_modal(d)


## Range table: try any firearm for free; the test gun is taken back when the
## player leaves the range zone (Raid.clear_range_test_weapon).
func range_table_dialog() -> void:
	var d := Dialog.new()
	d.rect = Rect2(120, 36, 400, 300)
	var cur := "空手"
	if raid.range_test_weapon != "":
		cur = Items.name_of(raid.range_test_weapon)
	var body := "免费试用各种枪械，营地里子弹无限。\n离开靶场区域后测试武器自动收回，不会带走，也不会动你自己的装备。\n~当前测试武器：%s" % cur
	var opts: Array = []
	for id in Items.db:
		if not Items.is_firearm(id):
			continue
		var def: Dictionary = Items.get_def(id)
		var gid: String = id
		var label := "%s   伤害 %d · 弹匣 %d · 弹种 %s" % [def.name, int(def.get("damage", 0)), int(def.get("mag", 0)), str(def.get("caliber", ""))]
		opts.append([label, func():
			if raid.equip_range_test_weapon(gid):
				d.close()
				toast("已装备测试武器：%s（离开靶场自动收回）" % Items.name_of(gid), 2.0)
				Sfx.ui("click"), true])
	if raid.range_test_weapon != "":
		opts.append(["收回测试武器（还原自己的装备）", func():
			raid.clear_range_test_weapon(true)
			d.close()
			toast("已收回测试武器", 1.5), true, GOLD])
	opts.append(["离开", d.close, true])
	d.set_content("靶场武器台", body, opts)
	_open_modal(d)


## Workbench: restore weapon condition (cap depends on the bench level).
func _repair_dialog() -> void:
	var d := Dialog.new()
	d.rect = Rect2(130, 60, 380, 250)
	var cap := Base.repair_cap()
	var opts := []
	var armor: Dictionary = Game.gear.armor
	var armor_note := "~穿上护甲后可用废金属和布料修补。"
	if not armor.is_empty():
		var hp := float(armor.data.get("durability", 0))
		var next := Base.patch_target()
		if next > hp:
			armor_note = "~每次各用 1 份废金属和布料，最多恢复 20 耐久。修补不增加回收价。"
			opts.append(["修补%s  %d → %d   废金属 %d/1 · 布料 %d/1" % [Items.name_of(armor.id), int(hp), int(next), Base.have("scrap"), Base.have("cloth")], func():
				if Base.patch_armor():
					raid.sync_player_from_gear()
					Sfx.ui("build")
					Game.save_game()
					d.close()
					_repair_dialog(), Base.have("scrap") > 0 and Base.have("cloth") > 0, GREEN])
		else:
			armor_note = "+当前护甲已达到本级维修上限。"
	for it in Base.weapons_owned():
		var c := Items.cond_of(it)
		if c >= cap - 0.5:
			continue
		var cost := Base.repair_cost(it)
		var target: Dictionary = it
		opts.append(["%s   %d%% → %d%%   %d" % [Items.name_of(it.id), int(c), int(cap), cost], func():
			if Base.repair(target):
				Sfx.ui("build")
				Game.save_game()
				d.close()
				_repair_dialog(), Game.money >= cost])
		if opts.size() >= 7:
			break
	var body := "工作台 Lv%d 最多能把装备修到 %d%%。\n~状态低于 75%% 的武器开火时可能卡壳。\n" % [Base.level("workbench"), int(cap)]
	if opts.is_empty():
		body += "+没有需要维修的武器。"
	body += "\n" + armor_note + "\n~资金 %d" % Game.money
	opts.append(["离开", d.close, true])
	d.set_content("维修武器和护甲", body, opts)
	_open_modal(d)


## The gate guard shares rumours: today's threat, and what the wardens know.
func _guard_dialog() -> void:
	var d := Dialog.new()
	d.portrait = "guard"
	d.rect = Rect2(140, 78, 360, 186)
	var lines := {1: "今天林子里挺安静。不过安静的时候最容易大意。",
		2: "掠夺者最近活动频繁，路上小心点。",
		3: "昨晚枪声就没停过。今天别逞强，能撤就撤。"}
	var body: String = Game.npc_greeting("guard") + "\n" + lines.get(World.threat(), lines[2]) + "\n"
	if Story.ending() != "":
		body += "镇上的东西少了一大半，掠夺者倒是听见风声全来了。老样子，哪儿都不太平。\n"
	elif Game.flags.get("town", false):
		body += ["~进镇子记住三条：脚步放轻，别在路灯底下停，听见尖叫就换地方。\n", "~巨怪冲起来停不住。站在墙前面，等它冲过来再闪开。\n",
			"~它们看不清，但听得见。按住 Ctrl 慢走，能从背后绕过去。\n"][Game.day % 3]
	if World.has("wardens"):
		body += "+我们今天有一队人进林子巡逻，遇到了别开枪。\n"
	if World.has("storm"):
		body += "~看这云，说不准会变天。\n"
	body += "~检查站和中继站常有狙击手蹲着。远处一闪一闪的反光就是他在瞄你——马上找掩体。\n"
	if Base.level("radio") == 0:
		body += "~营地要是有台无线电，就能提前知道林子里的动静了。"
	var ready_n := Game.contracts.filter(func(c): return Game.quest_ready(c.id)).size()
	var choices := [
		["悬赏板" + (" (可交付 %d)" % ready_n if ready_n > 0 else "（每天 %d 张新的）" % Contracts.per_day()), func():
			d.close()
			open_quests("guard"), true, GREEN if ready_n > 0 else ACC],
		["知道了", d.close, true]]
	if Game.can_claim_relief():
		d.rect = Rect2(140, 62, 360, 236)
		var worn := Game.worn_vest_available()
		var rifle := Game.rifle_relief()
		var kit := "领取应急装备 · 另配旧轻甲（耐久 20）" if worn else "领取应急装备 · BK-41、子弹、绷带和口粮"
		if rifle:
			kit = "研究所支援 · 领用 KR-7、步枪弹和口粮"
		choices.insert(1, [kit, func():
			var ok := Game.claim_relief()
			d.close()
			var aid := Game.pockets.items.any(func(it): return it.id == "medkit" and it.data.get("relief", false))
			var msg := "已装备救济枪，口袋里有一次急救（按 4）" if aid else "已装备救济枪（不可折现），物资在口袋里"
			if rifle:
				msg = "已装备支援步枪，不能折现，阵亡仍会丢失。"
			elif worn:
				msg = "已装备旧轻甲和救济枪，物资在口袋里"
			toast(msg if ok else "先在口袋里腾出空间"), true, GREEN])
	var award := Game.service_award()
	if not award.is_empty():
		d.rect = Rect2(130, 45, 380, 270)
		var label := Items.name_of(award.id) + (" + 60 发子弹" if award.id == "kr7" else "")
		if award.ready:
			choices.insert(choices.size() - 1, ["领取嘉奖 · " + label + "（一次）", func():
				var ok := Game.claim_service_award(award.id)
				d.close()
				toast("嘉奖已入库，请到仓库装备" if ok else "仓库空间不足，腾出位置后再来"), true, GREEN])
		else:
			body += "\n~嘉奖：守林人声望 %d/30 · 林场熟练度 %d/%d → %s" % [mini(30, Game.rep.wardens), mini(award.need, Raid.Fieldwork.points("forest")), award.need, label]
	var supply := Game.post_supply()
	if not supply.is_empty():
		d.rect = Rect2(120, 26, 400, 308)
		var contents := "急救包、修补材料" if supply.stage == 1 else "轻甲、绷带、9×18 弹×60"
		body += "\n+岗哨补给含瓶装水和压缩饼干各 1。"
		if Base.level("workbench") > 0:
			body += "工作台加配废金属和布料各 1。"
		if Base.level("medbay") > 0:
			body += "医疗站加配急救包 1 个。"
		choices.insert(choices.size()-1, ["岗哨补给 %d/2 · " % supply.stage + contents, func():
			var ok := Game.claim_post_supply(supply.stage)
			d.close()
			toast("岗哨补给已入库，到仓库取用" if ok else "仓库空间不足，腾出位置后再来"), true, GREEN])
	var leave = choices.pop_back()
	_neighbor_choices(d, "guard", choices)
	choices.append(leave)
	d.set_content("哨兵老周", body, choices)
	_open_modal(d)


func _intel_dialog() -> void:
	Sfx.ui("radio")
	var d := Dialog.new()
	d.rect = Rect2(150, 80, 340, 200)
	var body := "第 %d 天 · %s\n" % [Game.day, Game.weather_text()]
	for l in World.intel_lines():
		body += l + "\n"
	if Base.level("radio") >= 2:
		body += "+事件地点会标在你的地图上。"
	d.set_content("无线电台", body, [["关掉电台", d.close, true]])
	_open_modal(d)


func _neighbor_choices(d: Dialog, giver: String, opts: Array) -> void:
	var affinity := Game.npc_affinity(giver)
	var name_ := Game.npc_name(giver)
	var gift_id := Game.npc_gift_item(giver)
	if gift_id != "" and int(Game.npc_relations[giver].get("gift_day", 0)) != Game.day:
		var have := Game.count_owned(gift_id) > 0
		opts.append(["赠送" + Items.name_of(gift_id) + (" ×1" if have else "（缺少物品）"), func():
			if Game.npc_gift(giver, gift_id):
				d.set_content(name_, Game.Neighbors.reply(giver, "gift", Game.npc_affinity(giver)), [["再见", d.close, true]])
			else:
				toast("今天送过了，或已经没有这件东西。"), have, TXT if have else DIM])
	if affinity >= 50:
		var escort := str(Game.flags.get("npc_support_next", ""))
		opts.append(["请求随行支援（下一局）" if escort == "" else "随行已安排 · " + Game.npc_name(escort), func():
			var ok := Game.npc_request(giver, "support")
			d.close()
			toast("%s 会在下一局加入战斗" % name_ if ok else "已有支援安排"), escort == "", GREEN])
	if affinity >= 75:
		var drop := str(Game.flags.get("npc_drop_next", ""))
		opts.append(["请求投放物资（下一局）" if drop == "" else "空投已安排 · " + Game.npc_name(drop), func():
			var ok := Game.npc_request(giver, "drop")
			d.close()
			toast("%s 会在下一局投放补给箱" % name_ if ok else "已有空投安排"), drop == "", GREEN])
	var special := Game.npc_special_reward(giver)
	if affinity >= 100 and not Game.flags.get("npc_reward_" + giver, false):
		opts.append(["领取专属装备 · " + Items.name_of(special), func():
			var ok := Game.claim_npc_reward(giver)
			d.close()
			toast("已收到%s的专属装备" % name_ if ok else "仓库空间不足"), true, GREEN])


func _npc_dialog(giver: String) -> void:
	var d := Dialog.new()
	var name_ := Game.npc_name(giver)
	d.portrait = {"hunter": "guard", "mechanic": "trader", "medic": "scientist"}.get(giver, giver)
	var greet := Game.npc_greeting(giver)
	var body := ""
	if giver in ["scientist", "trader"] and Game.npc_affinity(giver) >= 0:
		if Story.ending() != "":
			body += "\n~塔那边的事，营地里都听说了。" if giver == "trader" else "\n~昨天夜里三点，我还是醒了。收音机里什么也没有。"
		elif Game.flags.get("town", false):
			body += "\n~镇上带出来的东西我都收。" if giver == "trader" else "\n~镇上要是有新线索，记得来找我。"
	var ready_n := 0
	for q in Game.quests:
		if Quests.get_def(q.id).giver == giver and Game.quest_ready(q.id):
			ready_n += 1
	var opts: Array = []
	if giver in ["trader", "scientist"]:
		opts.append(["交易", func():
			d.close()
			var t := TraderUI.new()
			t.raid = raid
			t.giver = giver
			t.trader_name = name_
			t.closed.connect(Game.save_game)
			_open_modal(t), true])
	opts.append(["任务" + (" (可交付 %d)" % ready_n if ready_n > 0 else ""), func():
		d.close()
		open_quests(giver), true, GREEN if ready_n > 0 else (GOLD if Story.step().get("giver", "") == giver and Game.quest_state(Story.step().id) == "open" else TXT)])
	_neighbor_choices(d, giver, opts)
	if giver == "scientist" or giver == "medic":
		var cost := 2500 + int(Game.rad) * 25
		var need := Game.hp < Skills.max_hp() or Game.rad > 0.0
		opts.append(["治疗（恢复生命、清除辐射）  %d" % cost, func():
			if Game.money >= cost:
				Game.money -= cost
				Game.hp = Skills.max_hp()
				Game.rad = 0.0
				raid.player.hp = Skills.max_hp()
				raid.player.bleed = 0.0
				raid.player.fracture = false
				Sfx.ui("use_med")
				d.close(), Game.money >= cost and need])
		if Game.needs_access_card():
			opts.append(["补办任务门禁卡（不可出售）", func():
				if Game.replace_access_card():
					Game.save_game()
					toast("已补办一张门禁卡，机房读卡器会收走它。")
				else:
					toast("请先腾出一格随身空间。")
				d.close(), true, GREEN])
	opts.append(["离开", d.close, true])
	d.set_content(name_, greet + "\n~%s声望 %d · 资金 %d" % ["守林人" if Quests.rep_key(giver) == "wardens" else "研究所", Game.rep_of(giver), Game.money] + body, opts)
	if giver == "scientist" and guide.enabled() and Game.quest_state("m_listen") in ["open", "ready"]:
		d.cursor = 1
	_open_modal(d)


func open_quests(giver := "") -> void:
	var ui := QuestUI.new()
	ui.giver = giver
	ui.in_camp = raid.is_hub()
	ui.closed.connect(func(): top_ms = -10000)
	if giver != "":
		ui.closed.connect(func():
			if report_title == "守林人营地 · 安全区" and Game.quest_active("m_listen"):
				report_t = 0.0)
	_open_modal(ui)


func _rest_dialog() -> void:
	var d := Dialog.new()
	d.rect = Rect2(170, 90, 300, 170)
	var body := "篝火噼啪作响。\n休息到第二天：恢复全部生命，消耗 %d 饱食、%d 水分。\n~饱食 %d · 水分 %d · 生命 %d" % [int(20 * Base.rest_cost_mul()), int(25 * Base.rest_cost_mul()), int(Game.food), int(Game.water), int(Game.hp)]
	d.set_content("篝火", body, [
		["休息", func():
			Game.food = max(0.0, Game.food - 20.0 * Base.rest_cost_mul())
			Game.water = max(0.0, Game.water - 25.0 * Base.rest_cost_mul())
			Game.next_day()
			Game.hp = Skills.max_hp()
			show_camp_report()
			raid.player.hp = Skills.max_hp()
			Game.save_game()
			d.close()
			toast("第 %d 天。你感觉好多了。" % Game.day), Game.hp < Skills.max_hp()],
		["离开", d.close, true]])
	_open_modal(d)


func _gate_dialog() -> void:
	var d := Dialog.new()
	var st := Story.step()
	var goal := "选择行动地区，检查装备后出发。"
	if not st.is_empty():
		match Game.quest_state(st.id):
			"open": goal = "还没接取「%s」，可先找%s。" % [st.name, Quests.GIVERS[st.giver]]
			"active": goal = "主线「%s」在%s。" % [st.name, Regions.info(st.region).name]
			"ready": goal = "「%s」已完成，先找%s交付。" % [st.name, Quests.GIVERS[st.giver]]
	d.set_content("营地大门", "*" + goal + "\n外环可以骑车走访车库、猎棚和医护站。\n~进入战区后需要撤离，阵亡会丢失随身装备。", [
		["战斗行动    选择地区，检查装备", func():
			d.close()
			_deploy_dialog(), true, GOLD],
		["安全外环    无敌人，往返营地不限时", func():
			d.close()
			_go_outskirts(), true, GREEN],
		["留在营地", d.close, true]])
	d.cursor = 0 if Game.quest_active("m_listen") else 2
	_open_modal(d)


func _deploy_dialog() -> void:
	var d := Dialog.new()
	d.rect = Rect2(130, 14, 380, 332)
	var warn := []
	var gun: Dictionary = {}
	for equipped in [Game.gear.w0, Game.gear.w1]:
		if not equipped.is_empty() and Items.is_firearm(equipped.id):
			gun = equipped
			break
	if gun.is_empty():
		if Game.gear.w0.is_empty() and Game.gear.w1.is_empty():
			warn.append("没有枪，找老周领应急装备。" if Game.can_claim_relief() else "你没有携带武器！")
		else:
			warn.append("只带了近战武器。" + ("可找老周领应急装备。" if Game.can_claim_relief() else "建议带一把枪。"))
	else:
		var ammo := "a_" + str(Items.get_def(gun.id).caliber)
		if not Game.carried_invs().any(func(inv): return inv.count(ammo) > 0):
			warn.append("%s没有备弹，记得带%s。" % [Items.name_of(gun.id), Items.name_of(ammo)])
	if not Game.gear.armor.is_empty() and float(Game.gear.armor.data.get("durability", 0)) <= 0:
		var spare := Game.stash.items.any(func(it): return Items.get_def(it.id).get("type") == "armor" and float(it.data.get("durability",0)) > 0)
		warn.append("护甲已损坏，仓库有可用护甲。" if spare else "护甲已损坏，请到工作台修补。")
	if Game.food < 30:
		warn.append("你很饿。")
	if Game.water < 30:
		warn.append("你很渴。")
	if Game.hp < 60:
		warn.append("你的伤还没好。")
	if not Regions.unlocked(Game.raid_region):
		Game.raid_region = "forest"
	var reg: Dictionary = Regions.info(Game.raid_region)
	if Game.raid_region == "institute" and not Game.carried_invs().any(func(inv): return inv.count("lab_card") > 0):
		warn.append("没有门禁卡，找林博士补办。" if Game.needs_access_card() else "记得从仓库取门禁卡。")
	var body := str(reg.desc) + "\n+天色：%s\n" % Game.weather_text()
	body += "+地区熟练度 " + Raid.Fieldwork.goal(Game.raid_region) + (" · 已调整入口" if Game.route_retries(Game.raid_region) > 0 else "") + "\n"
	var act := Story.active()
	var award := Game.service_award()
	if Game.raid_region == "institute" and act.get("region") == "institute" and "m_card" in Game.quests_done:
		body = ("+假命令生效 · 门岗护卫已调走，军官仍在。\n" if Game.flags.get("false_order",false) else "+换岗表 · 趁交班入场，门口仅留军官和至多一名护卫。\n") + body
	var escorts := Game.escort_count(Game.raid_region)
	if escorts:
		body = "+守林人支援 · %d 人随行，交火时等队友跟上。北线补给不随行。\n" % escorts + body
	if not Game.post_supply().is_empty():
		body = "+老周处有未领的岗哨补给，领取后到仓库取用。\n" + body
	if act.get("id") == "m_badger" and Game.raid_region == "forest" and Game.quest_part("m_badger") == 0 and Raid.Fieldwork.points("forest") >= 5:
		body = "+熟练度 5 · 可在金色「断线」标点按 E，守住 12 秒切断岗哨通讯。守卫仍会开火。\n" + body
	if act.get("id") == "m_badger" and Game.raid_region == "forest" and Game.gear.armor.is_empty() and award.get("id") == "kr7" and not award.ready:
		body = "~缺装备可先搜 3 个箱子再撤离。林场熟练度 %d/5，守林人声望 30 可领 KR-7。\n" % Raid.Fieldwork.points("forest") + body
	if award.get("ready", false):
		body = "+老周处可领%s，领取后到仓库装备。\n" % Items.name_of(award.id) + body
	if act.is_empty() and Story.index() == 0:
		body = "*尚未接取主线「监听」，可先找林博士。\n" + body
	if not act.is_empty() and not Game.quest_ready(act.id):
		body = ("*主线：%s\n" % Game.quest_goal(act.id) if act.region == Game.raid_region else "*主线目标在%s：%s\n" % [Regions.info(act.region).name, Game.quest_goal(act.id)]) + body
	if Game.raid_tod == "night":
		body += "~夜里视野很短，但敌人也看不远。掠夺者会打手电：远远就能看见光束，被照到也会很快暴露。\n"
	elif Game.raid_tod == "dusk":
		body += "~黄昏出发：待得越久天越黑，十几分钟后就入夜了。\n"
	if Game.raid_rain:
		body += "~在下雪：雪会吞掉一部分声音，也遮住视线。\n" if Game.raid_region != "forest" else "~雨声会掩盖你的脚步和枪声。\n"
	if Game.raid_fog:
		body += "~大雾：谁都看不远，但枪声照样传得很远。\n"
	if Base.level("radio") >= 1:
		for l in World.intel_lines(Game.raid_region):
			body += "+" + l + "\n"
	else:
		body += "~（建一座无线电台，出发前就能知道林子里的动静）\n"
	if not warn.is_empty():
		body = "!" + "".join(warn) + "\n" + body
	var opts: Array = []
	for rid in Regions.LIST:
		if rid == Game.raid_region or not Regions.unlocked(rid):
			continue
		opts.append(["改去 %s" % Regions.LIST[rid].name, func():
			Game.raid_region = rid
			d.close()
			_deploy_dialog.call_deferred(), true])
	var depart := func(supply: bool, solo: bool):
		raid.sync_gear_from_player()
		Game.hp = raid.player.hp
		Game.supply_entry = supply
		Game.solo_entry = solo
		Game.raid_seed = randi() % 1000000 + 1
		Game.save_game()
		Main.next = "raid"
		d.close()
		Game.change_scene("res://scenes/main.tscn")
	if Game.raid_region == "forest" and "m_listen" in Game.quests_done and not ModelLib.off and LevelLoad.has("forest"):
		opts.append(["北线补给 · 废墟 → 铁皮棚 → 信号烟撤离", depart.bind(true,true), true, Color8(104, 222, 202)])
	if escorts:
		opts.append(["独自潜入 · 本次不带守林人", depart.bind(false,true), true])
	d.set_content("出发 —— %s" % reg.name, body, [
		["前往 %s" % reg.name, depart.bind(false,false), true]] + opts + [
		["取消", d.close, true]])
	_open_modal(d)


func _on_inv_closed() -> void:
	inv_ui = null
	raid.ui_open = false
	raid.player.input_enabled = true
	Game.set_mouse_mode(Input.MOUSE_MODE_CONFINED_HIDDEN)
	raid.sync_player_from_gear()
	var p: Player = raid.player
	p.max_hp = Skills.max_hp()
	p.max_stamina = Skills.max_stamina()
	p.refresh_weapon()


func _leave() -> void:
	Game.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Main.next = "hub"
	Game.change_scene("res://scenes/main.tscn")


func _go_outskirts() -> void:
	Game.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Main.next = "outskirts"
	Game.change_scene("res://scenes/main.tscn")


func _return_camp() -> void:
	Game.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Main.next = "hub"
	Game.change_scene("res://scenes/main.tscn")


func bark(who: Node2D, text: String) -> void:
	barks.append({"who": who, "text": text, "t": 2.2, "late": who.get("dead") == true})


func toast(text: String, t := 2.5) -> void:
	msg = text
	msg_t = t


func _t(pos: Vector2, s: String, col := TXT, size_ := Kit.M) -> void:
	Kit.text(cv, pos, s, col, size_)


## Ground point -> screen, raised by `up` screen px.
func _to_screen(world: Vector2, up := 0.0) -> Vector2:
	if raid.view3d:
		return raid.view3d.screen_of(world) - Vector2(0, up)
	return world - Vector2(0, up) - (raid.camera.get_screen_center_position() - Game.view_size() * 0.5).round()


## Point on the bullet plane (logic point with the gun height baked in) -> screen.
func _aim_screen(p: Vector2) -> Vector2:
	if raid.view3d:
		return raid.view3d.screen_of(p, View3D.GUN_H)
	return _to_screen(p)


var cv: CanvasItem = self      # what the functions below draw on: the HUD itself, or its plates
var plates: Array[Plates] = []      # place and clock, map, health, weapon
var plates_i := 0
var knife: Actor = null             # whom the knife would reach now


## Everything with a frame around it is drawn anew only when it has changed. What sits on things in the world (prompts,
## crosshair, marks) is drawn by the HUD every frame, above them.
class Plates:
	extends Control
	var hud: Control
	var kind := 0
	var due := 0.0           # s until it is looked at again
	var sig := -1            # what it showed then
	var over := false        # something the player has to see is under it

	func _draw() -> void:
		hud.draw_plates(self)


func draw_plates(q: Plates) -> void:
	var p: Player = raid.player
	if p == null:
		return
	cv = q
	match q.kind:
		0:
			if raid.is_hub():
				_draw_hub_top()
			else:
				_draw_zone()
		1:
			_draw_minimap()
		2:
			_draw_vitals(p)
		3:
			if raid.is_hub():
				var keys := [["Tab", "背包"], ["K", "技能"], ["J", "任务"], ["Esc", "菜单"]]
				if not p.riding():
					keys.push_front(["E", "互动"])
				Kit.keys(cv, Vector2(632, 350), keys, 1.0, Color(TXT, 0.8))
			else:
				_draw_weapon(p)
	cv = self


func _draw() -> void:
	var p: Player = raid.player
	if p == null:
		return
	if inv_ui != null:
		return
	if big_map:
		_draw_big_map()
		return
	if raid.is_hub():
		_draw_marks()
	knife = p.melee_target() if not p.riding() and not raid.is_hub() and not p.dead else null
	_draw_world_text(p)
	_draw_hit_marks(p)
	_draw_detect(p)
	_draw_boss(p)
	_draw_task()
	_draw_grenade_warnings(p)
	if p.stone_aiming and raid.state == "play" and not raid.ui_open:
		var landing := p.stone_landing(p.aim_point)
		var at := _to_screen(landing)
		var valid := landing.distance_to(p.global_position) >= 32
		var tint := GOLD if valid else RED
		cv.draw_dashed_line(_to_screen(p.global_position,12.0), at, Color(tint,0.7), 1.0, 5.0)
		cv.draw_arc(at, 6, 0, TAU, 24, tint, 1.4, true)
		Kit.rim(cv, (at + Vector2(0,-11)).clamp(Vector2(38,14), Game.view_size() - Vector2(38,12)), "松开 T 投石" if valid else "落点过近", tint, Kit.S, 0.5)
	if p.stone_time >= 0:
		var t := minf(1.0, p.stone_time / Player.STONE_FLIGHT)
		var point := _to_screen(p.stone_origin.lerp(p.stone_goal, t), 12.0 * (1.0 - t) + 90.0 * t * (1.0 - t))
		if t < 1.0:
			Kit.disc(cv, point, 2.2, Color.BLACK)
			Kit.disc(cv, point, 1.5, GOLD)
		else:
			var fade := clampf((p.stone_time - Player.STONE_FLIGHT) / 0.6, 0, 1)
			cv.draw_arc(point, 3.0 + 18.0 * fade, 0, TAU, 30, Color(GOLD, 1.0 - fade), 1.1, true)
	_draw_sniper_warnings(p)
	if raid.state == "play" and inv_ui == null and not p.riding() and not p.stone_aiming:
		_draw_crosshair(p)
	elif p.riding() and raid.transport.active.kind == "bike":
		# The system pointer is hidden in play. A small road marker shows
		# the steering target and dims when input is locked in reverse.
		var pointer := get_local_mouse_position()
		var center := _to_screen(p.global_position)
		var reverse: bool = raid.transport.backing or Input.is_action_pressed("move_down")
		if center.distance_squared_to(pointer) > 81:
			var heading := center.direction_to(pointer)
			_arrow(pointer, heading, 5.0, Color(0.04, 0.06, 0.06, 0.9))
			_arrow(pointer, heading, 3.7, DIM if reverse else Color8(111, 221, 205))
		if reverse:
			var back := _dir_on_screen(-raid.transport.active.dir)
			var rear := center + back * 23.0
			_arrow(rear, back, 4.8, Color(0.05, 0.04, 0.02, 0.84))
			_arrow(rear, back, 3.6, GOLD)
	if intro_card and not raid.is_hub() and raid.state == "play" and raid.raid_time < 4.6:
		_draw_intro_card(raid.raid_time)
	guide.draw(self, raid)
	if msg_t > 0.0:
		var ma := clampf(msg_t / 0.3, 0.0, 1.0)
		var w := Kit.width(msg)
		var vs := Game.view_size()
		var mcx := vs.x * 0.5
		var my := vs.y - 98.0
		Kit.plate(cv, Rect2(mcx - w / 2 - 9, my, w + 18, 17), ma)
		Kit.text(cv, Vector2(mcx, my + 11.8), msg, Color(TXT, ma), Kit.M, 0.5)
	var ny := 44.0
	if boss_t > 0.0 and raid.story and not raid.story.task.is_empty():      # two plates are in the way
		ny = 68.0
	var vw := Game.view_size().x
	for i in notes.size():
		var nt: Dictionary = notes[i]
		var na: float = clamp(nt.t, 0.0, 1.0) * clamp((7.0 - nt.t) * 4.0, 0.0, 1.0)
		var nw := Kit.width(nt.text, Kit.S)
		var nr := Rect2(vw * 0.5 - nw / 2 - 9, ny + i * 14.5, nw + 18, 13.0)
		Kit.plate(cv, nr, na)
		cv.draw_rect(Rect2(nr.position, Vector2(1.6, nr.size.y)), Color(nt.col, na))
		Kit.text(cv, Vector2(vw * 0.5, nr.position.y + 9.7), nt.text, Color(nt.col, na), Kit.S, 0.5)
	if report_t > 0.0 and not report.is_empty():
		var a: float = clamp(report_t, 0.0, 1.0)
		var rcx := _top_center(336.0)
		var rr := Rect2(rcx - 168.0, 8, 336, 18 + report.size() * 10.5)
		Kit.plate(cv, rr, a * 1.15)
		Kit.text(cv, rr.position + Vector2(8, 11.5), report_title, Color(ACC, a), Kit.S, 0.0, true)
		for i in report.size():
			Kit.text(cv, rr.position + Vector2(8, 22.0 + i * 10.5), report[i], Color(TXT, a), Kit.S)
	if raid.state == "extracted":
		_end_screen(true)
	elif raid.state == "dead":
		_end_screen(false)


func _draw_hub_top() -> void:
	Kit.plate(cv, Rect2(8, 8, 168, 13))
	Kit.text(cv, Vector2(13, 17.2), "安全区 · 第 %d 天" % Game.day, TXT, Kit.S, 0.0, true)
	Kit.text(cv, Vector2(171, 17.2), "资金 %d" % Game.money, MONEY, Kit.S, 1.0)
	if Game.ms() - top_ms > 400:      # counting the stash every frame would be a waste
		top_ms = Game.ms()
		_collect_top()
	if top_rows.is_empty():
		return
	Kit.plate(cv, Rect2(8, 23, 168, 4 + top_rows.size() * 9.5))
	for i in top_rows.size():
		Kit.text(cv, Vector2(13, 31 + i * 9.5), top_rows[i][0], top_rows[i][1], Kit.S)


var top_rows: Array = []     # [text, colour]
var top_ms := -10000
var marks := {}              # giver -> [sign, colour] over the heads in camp


func _collect_top() -> void:
	top_rows.clear()
	var st := Story.step()
	if not st.is_empty():
		var rd := Game.quest_ready(st.id)
		top_rows.append(["主线 · %s" % st.name, GOLD])
		for l in Kit.wrap(_camp_goal(st), 150.0, Kit.S):
			top_rows.append([l, GREEN if rd else TXT])
	var side_total := 0
	var side_ready := 0
	for q in Game.quests:
		if Quests.is_main(q.id):
			continue
		side_total += 1
		if Game.quest_ready(q.id):
			side_ready += 1
	if side_total > 0:
		top_rows.append(["支线 %d 项%s" % [side_total, (" · 可交付 %d" % side_ready) if side_ready > 0 else "（J 日志）"], GREEN if side_ready > 0 else ACC])
	marks.clear()
	for q in Quests.MAIN + Quests.LIST + Game.contracts:
		var g: String = q.giver
		if marks.has(g) and marks[g][1] == GOLD:
			continue
		var s := Game.quest_state(q.id)
		var main := Quests.is_main(q.id)
		if s == "ready":
			marks[g] = ["?", GOLD if main else GREEN]
		elif s == "open" and main:
			marks[g] = ["!", GOLD]
		elif s == "open" and not marks.has(g) and g != "guard":
			marks[g] = ["!", TXT]


func _camp_goal(st: Dictionary) -> String:
	if Game.quest_state(st.id) == "active":
		return "到大门按 E 选战斗行动 · %s" % Regions.info(st.region).name
	if Game.quest_state(st.id) == "locked":
		return "找%s做支线，提升声望 %d/%d" % [Quests.GIVERS[st.giver], Game.rep_of(st.giver), st.req_rep]
	return Story.line() + "（E）"


func _nav_marks() -> Array:
	if not raid.is_hub():
		return raid.markers
	if raid.is_outskirts():
		var outer: Array = raid.markers.filter(func(pin): return pin.kind == "ride")
		for it in raid.interacts:
			if it.kind in ["return_camp", "hunter", "medic", "mechanic"]:
				outer.append({"kind": "diamond", "pos": it.pos, "label": "回营地" if it.kind == "return_camp" else it.label, "col": GREEN if it.kind == "return_camp" else Kit.BLUE})
		return outer
	var st := Story.step()
	var state := Game.quest_state(st.id) if not st.is_empty() else ""
	var target: String = "deploy" if state == "active" else st.get("giver", "")
	var out: Array = raid.markers.filter(func(pin): return pin.kind == "ride")
	for it in raid.interacts:
		if it.kind != "deploy" and it.kind != target:
			if big_map:
				var services := {"stash": "仓库", "rest": "篝火", "guard": "老周", "trader": "老葛", "scientist": "林博士"}
				if it.kind in services:
					out.append({"kind": "diamond", "pos": it.pos, "label": services[it.kind], "col": Kit.BLUE})
			continue
		var main: bool = it.kind == target
		var label: String = "大门 · 行动 / 外环" if it.kind == "deploy" else Quests.GIVERS[it.kind]
		if state == "locked" and main:
			label += " · 需声望"
		if state == "active":
			label = "出口 · " + str(Regions.info(st.region).name)
		out.append({"kind": "story" if main else "diamond", "pos": it.pos, "label": label, "col": GOLD if main else GREEN})
	return out


func _draw_marks() -> void:
	for it in raid.interacts:
		if marks.has(it.kind) and it.pos.distance_to(raid.player.global_position) > 26.0:
			var m: Array = marks[it.kind]
			var at: Vector2 = it.pos
			for a in raid.npcs:           # over his head, wherever he stands
				if a.get_meta("npc_id", a.kind) == it.kind:
					at = a.global_position
			var pos := _to_screen(at, 39.0 + sin(Game.ms() * 0.004) * 1.5)
			var min_y := (_top_left_bottom() + 12.0) if pos.x < 184.0 else 64.0
			if pos.y < min_y:
				continue
			Kit.rim(cv, pos, m[0], m[1], Kit.XL, 0.5, true)


var zone_hdr := ""
var goal_src := ""
var goal_lines: Array = []


func raid_clock() -> String:
	var t := maxi(0, int(raid.time_limit - raid.raid_time))
	return "%02d:%02d" % [t / 60, t % 60]


func _draw_zone() -> void:
	var goal: String = raid.story.line() if raid.story and raid.state == "play" else goal_src
	if goal == "" and raid.state == "play":
		var st := Story.step()
		if not st.is_empty():
			if Game.quest_state(st.id) == "active":
				goal = "目标在%s，先撤离再换区" % Regions.info(st.region).name
			else:
				goal = "撤离回营地 · " + Story.line()
	if goal != goal_src:
		goal_src = goal
		goal_lines = Kit.wrap("主线：" + goal, 158.0, Kit.S) if goal != "" else []
	var gh := 23.0 if goal_lines.is_empty() else 26.5 + goal_lines.size() * 9.5
	Kit.plate(cv, Rect2(8, 8, 172, gh))
	# frozen once the raid ends (the day / weather roll over to tomorrow at that moment)
	if raid.state == "play" or zone_hdr == "":
		zone_hdr = raid.map.display_name + " · 第 %d 天 · %s" % [Game.day, Game.weather_text()]
	Kit.text(cv, Vector2(13, 17.2), zone_hdr, TXT, Kit.S, 0.0, true)
	var left: float = max(0.0, raid.time_limit - raid.raid_time)
	var col := TXT if left > 300 else (Color8(234, 194, 114) if left > 60 else RED)
	if left <= 60.0 and raid.state == "play" and int(raid.raid_time * 2.0) % 2 == 0:
		col = Color(RED, 0.45)
	Kit.text(cv, Vector2(175, 17.2), raid_clock(), col, Kit.S, 1.0, true)
	var best := {}
	var bd := INF
	for e in raid.extracts:
		var d: float = e.pos.distance_to(raid.player.global_position)
		if d < bd and raid.extract_ok(e):   # point at the nearest extract you can actually use
			bd = d
			best = e
	if not best.is_empty():
		var ec := _extract_col(best)
		var tag: String = raid.extract_tag(best)
		Kit.text(cv, Vector2(13, 26.8), "撤离", DIM, Kit.S)
		_arrow(Vector2(34, 24.2), _dir_on_screen(best.pos - raid.player.global_position), 3.4, ec)
		Kit.text(cv, Vector2(41, 26.8), best.name + (("（" + tag + "）") if tag != "" else ""), ec, Kit.S)
		Kit.text(cv, Vector2(175, 26.8), "%d 米" % int(bd / 16.0), ec, Kit.S, 1.0)
	if not goal_lines.is_empty():
		Kit.hline(cv, 13, 175, 31)
	for i in goal_lines.size():
		Kit.text(cv, Vector2(13, 39.5 + i * 9.5), goal_lines[i], Color(GOLD, 0.92), Kit.S)


## Extract colour: green = free, amber = pay, steel blue = key.
func _extract_col(e: Dictionary) -> Color:
	match str(e.get("need", "")):
		"money":
			return Color8(236, 186, 96)
		"key":
			return Color8(136, 176, 236)
	return GREEN


func _draw_minimap() -> void:
	var r := Rect2(548, 8, 84, 62)
	var m: MapData = raid.map
	var xf := _map_xf(r.get_center(), 1.25, raid.player.global_position / MapData.CELL)
	var inv := xf.affine_inverse()
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var uv := PackedVector2Array()
	var ts := Vector2(m.cw + MAP_PAD * 2, m.ch + MAP_PAD * 2)
	for q in pts:
		uv.append((inv * q + Vector2(MAP_PAD, MAP_PAD)) / ts)
	Kit.shadow(cv, r, 0.35)
	cv.draw_polygon(pts, PackedColorArray([Color(1, 1, 1, 0.92)]), uv, minimap_tex)
	var keep := r.grow(-3.5)
	for e in raid.extracts:
		var q: Vector2 = (xf * (e.pos / MapData.CELL)).clamp(keep.position, keep.end)
		Kit.disc(cv, q, 2.6, Color(0, 0, 0, 0.6))
		Kit.disc(cv, q, 1.9, _extract_col(e))
	for mk in _nav_marks():
		if mk.kind != "dot":
			var pin: Vector2 = xf * (mk.pos / MapData.CELL)
			if mk.kind in ["ride", "rail_exit"] and not keep.has_point(pin):
				continue
			if mk.kind == "story":
				var d := pin - r.get_center()
				pin = r.get_center() + d / maxf(1.0, maxf(absf(d.x) / 36.0, absf(d.y) / 25.0))
				_diamond(pin, 5.0, Color.BLACK)
				_diamond(pin, 4.0, GOLD)
			else:
				_diamond(pin.clamp(keep.position, keep.end), 2.8, mk.col)
	for e in raid.friends:             # friendly squads
		if is_instance_valid(e) and not e.dead:
			var q3: Vector2 = xf * (e.global_position / MapData.CELL)
			if keep.has_point(q3):
				Kit.disc(cv, q3, 1.3, Color8(120, 220, 150))
	var c := r.get_center()
	_arrow(c, _dir_on_screen(raid.player.aim_dir), 5.2, Color(0, 0, 0, 0.6))
	_arrow(c, _dir_on_screen(raid.player.aim_dir), 4.0, Color(0.98, 0.97, 0.92))
	Kit.frame(cv, r, Color(0.8, 0.82, 0.74, 0.45))
	# The minimap turns with the camera, so north stays a direction instead of a fixed corner.
	var np := c + _dir_on_screen(Vector2(0, -1)) * 23.0
	Kit.disc(cv, np, 5.2, Color(0.05, 0.06, 0.055, 0.72))
	Kit.text(cv, np + Vector2(-Kit.width("北", Kit.S) * 0.5, 3.0), "北", Color(TXT, 0.85), Kit.S, 0.0)
	Kit.keys(cv, Vector2(r.position.x + 3, r.end.y - 3.2), [["M", ""]], 0.0)


func _diamond(c: Vector2, r: float, col: Color) -> void:
	Kit.diamond(cv, c, r, col)


## Writes a name at the first of the places [offset, alignment] that is still free and inside the picture.
func _map_label(used: Array[Rect2], q: Vector2, s: String, col: Color, places: Array) -> void:
	var w := Kit.width(s, Kit.S)
	var best: Array = places[0]
	var room := Rect2()
	for pl: Array in places:
		var at: Vector2 = q + (pl[0] as Vector2)
		var r := Rect2(at.x - w * float(pl[1]), at.y - 7.4, w, 9.4)
		var vs := Game.view_size()
		var free := r.position.x > 4.0 and r.end.x < vs.x - 4.0 and r.position.y > 4.0 and r.end.y < vs.y - 4.0
		var hitbox := r.grow(4.1) if raid.is_hub() else r
		for u in used:
			if free and u.intersects(hitbox):
				free = false
		if free or room.size == Vector2.ZERO:
			best = pl
			room = r
		if free:
			break
	used.append(room)
	Kit.rim(cv, q + (best[0] as Vector2), s, col, Kit.S, float(best[1]))


func _draw_build_plan() -> void:
	var id := Base.plan()
	var recipe := Base.recipe_plan()
	var lines := []
	var mats := {}
	if id != "":
		var nd := Base.next_def(id)
		lines.append(["建造 · %s Lv%d" % [Base.FAC[id].name, Base.level(id) + 1], GOLD])
		for dep in nd.req:
			if Base.level(dep) < int(nd.req[dep]):
				lines.append(["需%s Lv%d" % [Base.FAC[dep].name, nd.req[dep]], TXT])
		if Game.money < int(nd.money):
			lines.append(["资金还差 %d" % (int(nd.money) - Game.money), TXT])
		for mat in nd.mats:
			mats[mat[0]] = int(mat[1])
	if not recipe.is_empty():
		lines.append(["制作 · %s" % Items.name_of(recipe.out[0]), GOLD])
		if Base.level("workbench") < int(recipe.lv):
			lines.append(["需工作台 Lv%d" % recipe.lv, TXT])
		for mat in recipe.mats:
			mats[mat[0]] = int(mats.get(mat[0], 0)) + int(mat[1])
	if id != "" and not recipe.is_empty():
		lines.append(["两项合计", DIM])
	for item in mats:
		var n := Base.have(item)
		lines.append(["%s  %d/%d" % [Items.name_of(item), n, mats[item]], GREEN if n >= mats[item] else TXT])
	var y := Game.view_size().y - 22.0 - lines.size() * 12.0
	for line in lines:
		Kit.text(cv, Vector2(14, y), line[0], line[1], Kit.S)
		y += 12.0


func _draw_big_map() -> void:
	map_hits.clear()
	var vs := Game.view_size()
	cv.draw_rect(Rect2(Vector2.ZERO, vs), Color8(11, 14, 15) if raid.is_hub() else Color(0.025, 0.029, 0.031, 0.94))
	var m: MapData = raid.map
	var c := cos(_view_yaw())
	var s := sin(_view_yaw())
	var half_w := (absf(c) * m.cw + absf(s) * m.ch) * 0.5
	var half_h := (absf(s) * m.cw + absf(c) * m.ch) * 0.5 * SQUASH
	var map_k := minf((vs.x - 24.0) / maxf(half_w * 2.0, 1.0), (vs.y - 42.0) / maxf(half_h * 2.0, 1.0))
	var map_c := Vector2(vs.x * 0.5, vs.y * 0.5 + 4.0)
	var xf := _map_xf(map_c, map_k, Vector2(m.cw, m.ch) * 0.5)
	var rim := PackedVector2Array([xf * Vector2.ZERO, xf * Vector2(m.cw, 0), xf * Vector2(m.cw, m.ch), xf * Vector2(0, m.ch), xf * Vector2.ZERO])
	cv.draw_set_transform_matrix(xf)
	cv.draw_texture_rect_region(minimap_tex, Rect2(0, 0, m.cw, m.ch), Rect2(MAP_PAD, MAP_PAD, m.cw, m.ch))
	for z in m.rad_zones:
		if z.seen:
			cv.draw_circle(z.pos / MapData.CELL, z.r / MapData.CELL, Color(0.75, 0.8, 0.2, 0.14))
			cv.draw_arc(z.pos / MapData.CELL, z.r / MapData.CELL, 0, TAU, 40, Color(0.78, 0.82, 0.25, 0.85), 0.4, true)
	cv.draw_set_transform_matrix(Transform2D.IDENTITY)
	cv.draw_polyline(rim, Color(0.8, 0.82, 0.74, 0.5), 0.5, true)
	# marks first, then the names: they keep clear of the marks and of each other
	var pp: Vector2 = xf * (raid.player.global_position / MapData.CELL)
	var used: Array[Rect2] = [Rect2(vs.x - 52.0, 8, 52, 62), Rect2(pp - Vector2(7, 7), Vector2(14, 14))]
	var beside := [[Vector2(6, 3), 0.0], [Vector2(-6, 3), 1.0], [Vector2(0, 12), 0.5], [Vector2(0, -6), 0.5], [Vector2(6, 11), 0.0], [Vector2(-6, 11), 1.0]]
	if raid.is_hub():
		beside = [[Vector2(10, 3), 0.0], [Vector2(-10, 3), 1.0], [Vector2(0, 18), 0.5], [Vector2(0, -14), 0.5], [Vector2(14, 18), 0.0], [Vector2(-14, 18), 1.0], [Vector2(0, -25), 0.5], [Vector2(0, 30), 0.5]]
	for e in raid.extracts:
		var q: Vector2 = xf * (e.pos / MapData.CELL)
		Kit.disc(cv, q, 3.6, Color(0, 0, 0, 0.6))
		Kit.disc(cv, q, 2.7, _extract_col(e))
		used.append(Rect2(q - Vector2(3.6, 3.6), Vector2(7.2, 7.2)))
	if raid.transport and raid.transport.track.size.x > 0:
		var rails: Rect2 = raid.transport.track
		cv.draw_line(xf * (rails.position / MapData.CELL), xf * (rails.end / MapData.CELL), Color8(111, 221, 205), 1.4)
	var pins: Array
	if raid.is_hub():
		_map_xform = xf
		if _camp_pins.is_empty():
			_camp_pins = _nav_marks()
		# The active bicycle and rider occupy the same point. Its blue
		# arrow replaces the parked bike label until the player dismounts.
		if raid.player.riding():
			_camp_pins.erase(raid.transport.active.pin)
		pins = _camp_pins
	else:
		pins = raid.markers
	for mk in pins:
		var q2: Vector2 = xf * (mk.pos / MapData.CELL)
		if mk.kind == "story":
			_diamond(q2, 7.0, Color.BLACK)
			_diamond(q2, 5.7, GOLD)
			used.append(Rect2(q2 - Vector2(7, 7), Vector2(14, 14)))
			continue
		if mk.kind == "dot":
			Kit.disc(cv, q2, 1.2, mk.col)
			continue
		_diamond(q2, 4.6, Color(0, 0, 0, 0.6))
		_diamond(q2, 3.6, mk.col)
		used.append(Rect2(q2 - Vector2(4, 4), Vector2(8, 8)))
	for e in raid.extracts:
		var etag: String = raid.extract_tag(e, true)
		_map_label(used, xf * (e.pos / MapData.CELL), e.name + (("（" + etag + "）") if etag != "" else ""), _extract_col(e), beside)
	for mk in pins:
		if mk.kind != "dot" and mk.label != "":
			var q3: Vector2 = xf * (mk.pos / MapData.CELL)
			if mk.kind == "story":
				_map_label(used, q3, "主线 · " + str(mk.label), GOLD, [[Vector2(9, 3), 0.0], [Vector2(-9, 3), 1.0], [Vector2(0, 16), 0.5], [Vector2(0, -10), 0.5]])
			else:
				_map_label(used, q3, ("支线 · " if mk.kind == "spot" else "") + str(mk.label), mk.col, beside)
			if raid.is_hub():
				var area: Rect2 = used.back().grow(2)
				map_hits.append({"box": area, "at": q3, "pin": mk})
				var mouse := get_local_mouse_position()
				if area.has_point(mouse) or mouse.distance_to(q3) < 8 or guide.destination.get("pos") == mk.pos:
					Kit.frame(cv, area, Color(mk.col, 0.8))
	var on := [[Vector2(0, 3), 0.5], [Vector2(0, 13), 0.5], [Vector2(0, -8), 0.5], [Vector2(0, 22), 0.5], [Vector2(0, -17), 0.5]]
	for poi in m.pois:
		_map_label(used, xf * Vector2(poi.rect.get_center()), poi.name, Color8(238, 230, 206), on)
	for z in m.rad_zones:
		if z.seen:
			var up: float = z.r / MapData.CELL * map_k * SQUASH        # above the ring or below it
			_map_label(used, xf * (z.pos / MapData.CELL), "辐射", Color8(206, 214, 84), [[Vector2(up / SQUASH + 3, 3), 0.0], [Vector2(-up / SQUASH - 3, 3), 1.0], [Vector2(0, -up - 2.5), 0.5], [Vector2(0, up + 9.0), 0.5]])
	for e in raid.friends:
		if is_instance_valid(e) and not e.dead:
			Kit.disc(cv, xf * (e.global_position / MapData.CELL), 1.4, Color8(120, 220, 150))
	if not raid.is_hub():
		_arrow(pp, _dir_on_screen(raid.player.aim_dir), 7.4, Color(0, 0, 0, 0.7))
		_arrow(pp, _dir_on_screen(raid.player.aim_dir), 5.8, Color.WHITE)
	Kit.text(cv, Vector2(14, 22), m.display_name, TXT, Kit.L, 0.0, true)
	if raid.is_hub():
		Kit.keys(cv, Vector2(14, 40), [["左键", "点标记指路"], ["右键", "取消指路"]], 0.0, TXT)
		if _map_close_rect().has_point(get_local_mouse_position()):
			Kit.frame(cv, _map_close_rect(), ACC)
	if not raid.is_hub():
		var fy := 38.0
		Kit.text(cv, Vector2(14, fy), "本局专长 · 撤离每项积 1 点", GOLD, Kit.S)
		for key in Raid.Fieldwork.TRACKS:
			var spec: Array = Raid.Fieldwork.TRACKS[key]
			fy += 12.0
			Kit.text(cv, Vector2(14, fy), "%s %d/%d   %s" % [spec[0], raid.fieldwork.progress[key], spec[1], spec[2]], GREEN if raid.fieldwork.active(key) else DIM, Kit.S)
		Kit.text(cv, Vector2(14, fy + 14), "熟练度 " + Raid.Fieldwork.goal(m.region), TXT, Kit.S)
		if Raid.Fieldwork.points(m.region) >= 2:
			Kit.text(cv, Vector2(14, fy + 28), "按住 T 瞄准 · 松开投石", GOLD, Kit.S)
			Kit.text(cv, Vector2(14, fy + 40), "每局 2 次 · 最远 15 米", DIM, Kit.S)
		else:
			Kit.text(cv, Vector2(14, fy + 28), "本区熟练度 2 解锁投石", DIM, Kit.S)
	Kit.keys(cv, Vector2(vs.x - 14.0, 22), [["M", "关闭"]], 1.0)
	var nd := _dir_on_screen(Vector2(0, -1))       # compass
	var cc := Vector2(vs.x - 34.0, 50)
	cv.draw_line(cc - nd * 9.0, cc + nd * 9.0, Color(TXT, 0.5), Kit.hair(1.5), true)
	_arrow(cc + nd * 9.0, nd, 4.0, TXT)
	Kit.text(cv, cc + nd * 19.0 + Vector2(0, 3), "北", TXT, Kit.S, 0.5)
	_draw_build_plan()
	if raid.is_outskirts():
		Kit.text(cv, Vector2(14, vs.y - 12.0), "安全外环 · Q 上下车，回入口按 E 返回营地", GREEN)
	elif raid.is_hub() and not Story.step().is_empty():
		Kit.text(cv, Vector2(14, vs.y - 12.0), "主线 · " + _camp_goal(Story.step()), GOLD)
	elif goal_src != "" and not raid.is_hub():
		Kit.text(cv, Vector2(14, vs.y - 12.0), "主线：" + goal_src, GOLD)


func _draw_vitals(p: Player) -> void:
	var r := Rect2(8, 312, 180, 40)
	Kit.plate(cv, r)
	var hpk: float = clamp(p.hp / p.max_hp, 0.0, 1.0)
	var bar := Rect2(15, 318.5, 140, 6.4)
	Kit.bar(cv, bar, hpk, RED)
	var capk: float = clamp(Game.rad_hp_cap() / p.max_hp, 0.0, 1.0)
	if capk < 0.999:               # lost to radiation sickness
		cv.draw_rect(Rect2(bar.position.x + bar.size.x * capk, bar.position.y, bar.size.x * (1.0 - capk), bar.size.y), Color8(106, 116, 38))
	Kit.text(cv, Vector2(182, 325.3), str(int(ceil(p.hp))), Color8(255, 238, 228) if hpk > 0.3 else RED, Kit.L, 1.0, true)
	Kit.bar(cv, Rect2(15, 328.4, 140, 2.3), p.stamina / p.max_stamina, Color8(142, 186, 100) if p.stamina_lock <= 0.0 else Color8(196, 134, 66))
	var x := 15.0
	var w: float = raid.carried_weight()
	for q: Array in [["饱食", str(int(Game.food)), Color8(222, 184, 104) if Game.food > 20 else RED], ["水分", str(int(Game.water)), Kit.BLUE if Game.water > 20 else RED], ["负重", "%.1f" % w, TXT if w < Skills.carry_limit() else ACC]]:
		Kit.text(cv, Vector2(x, 343.6), q[0], DIM, Kit.S)
		Kit.text(cv, Vector2(x + 18, 343.6), q[1], q[2], Kit.S)
		x += 46.0
	Kit.text(cv, Vector2(182, 343.6), "Lv %d" % Game.level, MONEY if Game.skill_points <= 0 else ACC, Kit.S, 1.0)
	cv.draw_rect(Rect2(8, 350.4, 180, 1.6), Color(0, 0, 0, 0.5))
	cv.draw_rect(Rect2(8, 350.4, 180.0 * Game.xp / Skills.xp_need(Game.level), 1.6), Color(0.88, 0.76, 0.45, 0.8))
	for i in xp_pops.size():
		var xp: Dictionary = xp_pops[i]
		var a: float = clamp(xp.t / 0.4, 0.0, 1.0)
		Kit.rim(cv, Vector2(14, 306 - (xp_pops.size() - 1 - i) * 12), xp.text, Color(0.94, 0.85, 0.55, a))
	x = 194.0
	var stat := []
	if p.bleed > 0.0:
		stat.append(["流血", Color8(176, 46, 38)])
	if p.fracture:
		stat.append(["骨折", Color8(160, 114, 48)])
	if raid.rad_dose > 0.0:
		stat.append(["辐射 %d ↑" % int(Game.rad), Color8(164, 164, 36)])
	elif Game.rad >= 10:
		stat.append(["辐射 %d" % int(Game.rad), Color8(124, 130, 44)])
	if Game.food < 15:
		stat.append(["饥饿", Color8(144, 98, 42)])
	if Game.water < 15:
		stat.append(["口渴", Color8(52, 98, 152)])
	if not p.armor.is_empty():
		stat.append(["护甲 %d" % int(p.armor.durability), Color8(76, 88, 98)])
	for s in stat:
		var ww := 9.0 + Kit.width(s[0], Kit.S)
		var sr := Rect2(x, 339.5, ww, 12.5)
		Kit.grad(cv, sr, Color(s[1], 0.92), Color((s[1] as Color).darkened(0.35), 0.92))
		Kit.frame(cv, sr, Color(1, 1, 1, 0.16))
		Kit.text(cv, Vector2(x + 4.5, 348.8), s[0], Color8(255, 244, 228), Kit.S)
		x += ww + 3.0
	if p.use_timer > 0.0:
		var k: float = 1.0 - p.use_timer / max(0.01, p.use_total)
		var ur := Rect2(Game.view_size().x * 0.5 - 64.0, 284, 128, 24)
		Kit.plate(cv, ur)
		Icons.draw(cv, Icons.tex(p.use_item), Rect2(ur.position + Vector2(4, 2.5), Vector2(24, 19)))
		Kit.text(cv, ur.position + Vector2(34, 12), "使用 " + Items.name_of(p.use_item), TXT)
		Kit.bar(cv, Rect2(ur.position + Vector2(34, 17), Vector2(88, 2.4)), k, GREEN)


func _draw_weapon(p: Player) -> void:
	var r := Rect2(468, 306, 164, 46)
	Kit.plate(cv, r)
	if p.riding():
		var v: Dictionary = raid.transport.active
		var cargo: Inventory = v.box.inv
		var col := Color8(111, 221, 205)
		var prompt := "下车"
		if v.kind == "boat":
			prompt = "下船" if raid.transport._bank(v.pos).is_finite() else "先靠岸"
		Kit.text(cv, Vector2(474, 318), raid.transport.NAMES[v.kind], col, Kit.M, 0.0, true)
		Kit.text(cv, Vector2(626, 318), "货物 %.1f kg" % cargo.weight(), TXT, Kit.S, 1.0)
		Kit.text(cv, Vector2(474, 331), "耐久 %d" % v.hp, RED if v.hp < 30 else TXT, Kit.S)
		Kit.bar(cv, Rect2(517, 326, 108, 4), v.hp / 100.0, RED if v.hp < 30 else col)
		Kit.text(cv, Vector2(474, 346), "Q " + prompt + "    Tab 货架" + ("    R 维修" if v.hp < 100 else ""), TXT, Kit.S)
		return
	if p.stones > 0:
		var label := "按住投石 ×%d" % p.stones if p.stone_cd <= 0 else "投石 %ds" % ceili(p.stone_cd)
		Kit.keys(cv, Vector2(626, 298), [["T", label]], 1.0, GOLD if p.stone_cd <= 0 else DIM)
	if p.weapon == null:
		Kit.text(cv, Vector2(r.get_center().x, 332), "空手", DIM, Kit.M, 0.5)
		return
	var d: Dictionary = p.weapon.def
	var git: Dictionary = Game.gear.get("w%d" % p.slot_i, {})
	var pic := Rect2(472, 308, 98, 31)
	Icons.draw(cv, Icons.of(git) if git.get("id", "") == p.weapon.id else Icons.tex(p.weapon.id), pic, false, Color(1, 1, 1, 0.5 if p.weapon.jammed or p.weapon.is_reloading() else 1.0))
	# a weapon that is not ready says so in the place of its name: nothing lies on its picture
	if p.weapon.is_reloading():
		Kit.rim(cv, Vector2(474, 346.6), "排除故障" if p.weapon.clearing else "换弹", ACC, Kit.M, 0.0, true)
	elif p.weapon.jammed:
		Kit.rim(cv, Vector2(474, 346.6), "卡壳 · 按 R 排除", RED, Kit.M, 0.0, true)
	else:
		Kit.text(cv, Vector2(474, 346.6), d.get("name", ""), DIM, Kit.S)
	var infinite: bool = not d.get("melee", false) and raid.is_hub()
	if d.get("melee", false):
		var broken := Items.cond_of(git) <= 0.0
		var action: String = {"knife": "前刺", "crowbar": "横甩", "hatchet": "下劈", "shovel": "前推"}.get(p.weapon.id, "近战")
		Kit.text(cv, Vector2(626, 322), "已破损" if broken else action, RED if broken else ACC, Kit.L, 1.0, true)
		Kit.text(cv, Vector2(626, 335.5), "回营维修" if broken else "左键 / V", DIM, Kit.S, 1.0)
	else:
		if infinite:
			Kit.text(cv, Vector2(626, 324), "∞", Color8(255, 240, 198), Kit.XL, 1.0, true)
		else:
			var am := str(p.weapon.ammo)
			var rest := "/ %d" % raid.inv_count_caliber(d.get("caliber", ""))
			var rw := Kit.width(rest, Kit.M)
			Kit.text(cv, Vector2(626, 324), rest, DIM, Kit.M, 1.0)
			Kit.text(cv, Vector2(622 - rw, 324), am, Color8(255, 240, 198) if p.weapon.ammo > 0 else RED, Kit.XL, 1.0, true)
		Kit.text(cv, Vector2(626, 335.5), {"auto": "全自动", "semi": "半自动"}.get(p.weapon.mode(), "") + (" · %s" % _cal(d.get("caliber", ""))), DIM, Kit.S, 1.0)
	var x := 626.0
	if not git.is_empty():
		var c := Items.cond_of(git)
		Kit.text(cv, Vector2(x, 346.6), "%d%%" % int(c), InvUI._cond_col(c), Kit.S, 1.0)
		x -= 30.0
	var gn := p.grenade_count()
	if gn > 0:
		Kit.keys(cv, Vector2(x, 346.6), [["G", "×%d" % gn]], 1.0, Color8(190, 206, 140))
	if d.get("melee", false):
		return
	# the magazine, round by round
	var mag: int = maxi(1, d.get("mag", 1))
	var step := 164.0 / mag
	for i in mag:
		cv.draw_rect(Rect2(468 + i * step, 350.2, maxf(step - 0.67, step * 0.6), 1.8), Color8(240, 208, 124) if infinite or i < p.weapon.ammo else Color(1, 1, 1, 0.1))


func _cal(c: String) -> String:
	return Items.get_def(_ammo_id(c)).get("name", "")


var intro_card := not AutoTest.active   # tests turn it on explicitly (keeps other screenshots clean)


## Raid start: fade in from black, then a title card with the region, day, weather and threat.
func _draw_intro_card(t: float) -> void:
	var vs := Game.view_size()
	var cx := vs.x * 0.5
	if t < 0.9:
		cv.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.0, 0.0, 0.0, 1.0 - t / 0.9))
	var a: float = clamp((t - 0.5) / 0.5, 0.0, 1.0) * clamp((4.5 - t) / 0.8, 0.0, 1.0)
	if a <= 0.0:
		return
	var reg: Dictionary = Regions.info(raid.map.region)
	var y := vs.y * 0.356
	var slide: float = (1.0 - clamp((t - 0.5) / 0.6, 0.0, 1.0)) * 6.0
	Kit.rim(cv, Vector2(cx, y + slide), reg.title, Color(0.94, 0.91, 0.82, a), 26, 0.5, true)
	var lw: float = 150.0 * clamp((t - 0.7) / 0.6, 0.0, 1.0)
	cv.draw_rect(Rect2(cx - lw / 2, y + 9, lw, Kit.hair(2.0)), Color(ACC, a * 0.9))
	Kit.rim(cv, Vector2(cx, y + 25), "%s · 第 %d 天" % [reg.sub, Game.day], Color(0.86, 0.84, 0.77, a), Kit.M, 0.5)
	var th := World.threat()
	var l2 := Game.weather_text() + "    "
	var l3: String = "威胁：" + World.THREAT_NAMES[th]
	var tcol: Color = [Color(0.7, 0.85, 0.6), Color(0.7, 0.85, 0.6), Color(0.92, 0.75, 0.4), Color(0.95, 0.45, 0.35)][th]
	var x2 := cx - Kit.width(l2 + l3) * 0.5
	Kit.rim(cv, Vector2(x2, y + 39), l2, Color(0.74, 0.76, 0.71, a))
	Kit.rim(cv, Vector2(x2 + Kit.width(l2), y + 39), l3, Color(tcol, a))


## Blinking "!" over enemy grenades that land near the player.
func _draw_grenade_warnings(p: Player) -> void:
	if raid.grenades == null:
		return
	var on := int(Game.ms() / 120) % 2 == 0
	for g in raid.grenades.list:
		if g.thrower == p or g.pos.distance_to(p.global_position) > 190.0:
			continue
		var sp := _to_screen(g.pos, g.z * 1.2 + 14.0)
		Kit.disc(cv, sp, 6.0, Color(0.85, 0.16, 0.1, 0.9) if on else Color(0.5, 0.1, 0.08, 0.9))
		Kit.text(cv, sp + Vector2(0, 4), "!", Color8(255, 240, 220), Kit.L, 0.5, true)


## Red arcs around the player pointing where recent hits came from (fade over 1.4 s).
func _draw_hit_marks(p: Player) -> void:
	if p.hit_marks.is_empty():
		return
	var dt := get_process_delta_time()
	var c := _to_screen(p.global_position, 14.0)
	for hm in p.hit_marks:
		hm.t -= dt
		if hm.t <= 0.0:
			continue
		var sd: Vector2 = _to_screen(hm.src, 14.0) - c
		if sd.length() < 1.0:
			continue
		var a := sd.angle()
		var al: float = clampf(hm.t / 0.6, 0.0, 1.0) * (0.55 + 0.45 * float(hm.k))
		Kit.hit_arc(cv, c, a, al)
	p.hit_marks = p.hit_marks.filter(func(h): return h.t > 0.0)


## Stealth readout: a raider who is making you out shows a filling ring with "?" over his head (out of
## sight: an amber arc around you in his direction); the moment he spots you it becomes a red "!".
func _draw_detect(p: Player) -> void:
	if p.dead or raid.state != "play":
		return
	var now := Game.ms()
	var c := _to_screen(p.global_position, 14.0)
	# sit above a bark bubble or the takedown prompt when one is showing over the same man
	var busy := {}
	var plates: Array[Rect2] = []
	for b in barks:
		busy[b.who] = true
		if b.who.modulate.a >= 0.3:
			plates.append(_bark_rect(b))
	if knife:
		busy[knife] = true
	var v3 = raid.view3d
	var pp := p.global_position
	for q in (v3.near if v3 else raid.enemies):       # (the view knows who is anywhere near)
		var e = q.a if v3 else q
		if not is_instance_valid(e):
			continue
		var ac: Actor = e
		if ac.dead or ac.global_position.distance_squared_to(pp) > 520.0 * 520.0 or not (e is Raider or e is Hound) or not ac.hostile_to(p):
			continue
		var fresh: bool
		var noticing := false
		if e is Hound:
			# hounds have no slow detection: only the "!" when the pack starts running at you
			fresh = now - e.alert_ms < 1100 and e.prey == p
			noticing = e is Mutant and e.spot > 0.05 and e.unaware()
		else:
			fresh = now - e.alert_ms < 1100 and e.target == p
			noticing = e.spot > 0.05 and e.state != Raider.S.COMBAT and e.state != Raider.S.COVER
		if not fresh and not noticing:
			continue
		if e.modulate.a > 0.5:
			var hp_ := _to_screen(e.global_position, e.tall + (16.0 if busy.has(e) else 0.0))
			for r in plates:       # nor on what the man beside him says
				if r.intersects(Rect2(hp_.x - 7.0, hp_.y - 12.0, 14.0, 14.0)):
					hp_.y = r.position.y - 3.0
			if fresh:
				Kit.rim(cv, hp_ + Vector2(0, sin(now * 0.02)), "!", Color8(255, 90, 70), Kit.XL, 0.5, true)
			else:
				var k: float = e.spot
				Kit.ring(cv, hp_ + Vector2(0, -5), 6.4, Color(0, 0, 0, 0.5))
				Kit.ring_part(cv, hp_ + Vector2(0, -5), 6.4, k, Color(1.0, 0.78, 0.3, 0.95))
				Kit.rim(cv, hp_ + Vector2(0, -1.4), "?", Color8(255, 214, 130), Kit.M, 0.5, true)
		else:
			var sd := _to_screen(e.global_position, 14.0) - c
			if sd.length() < 1.0:
				continue
			var a := sd.angle()
			var col := Color(1.0, 0.3, 0.2, 0.9) if fresh else Color(1.0, 0.76, 0.3, 0.3 + 0.65 * float(e.spot))
			Kit.arc(cv, c, 38.0, a, col)


## Health bar of a captain or a brute that is after the player.
func _draw_boss(p: Player) -> void:
	var b: Actor = null
	var bd := 620.0
	for e in raid.titled:
		if not is_instance_valid(e) or e.dead:
			continue
		var d: float = e.global_position.distance_to(p.global_position)
		var on: bool = e.target == p if e is Raider else (e.prey == p and e.state != Hound.S.WANDER)
		if on and d < bd:
			bd = d
			b = e
	var dt := get_process_delta_time()
	if b:
		boss_t = minf(1.0, boss_t + dt * 3.0)
		boss_name = b.title
		boss_k = b.hp / b.max_hp
	else:
		boss_t = maxf(0.0, boss_t - dt * 1.5)
	if boss_t <= 0.0:
		boss_lag = 1.0
		return
	boss_lag = maxf(boss_k, boss_lag - dt * 0.35)
	var w := 220.0
	var bx := _top_center(w)
	var r := Rect2(bx - w / 2, 24.5, w, 4.2)
	Kit.plate(cv, Rect2(r.position.x - 8, 8, w + 16, 26), boss_t)
	Kit.text(cv, Vector2(bx, 19.6), boss_name, Color(0.97, 0.86, 0.76, boss_t), Kit.M, 0.5, true)
	cv.draw_rect(r.grow(Kit.hair()), Color(0, 0, 0, 0.7 * boss_t))
	cv.draw_rect(Rect2(r.position, Vector2(w * boss_lag, r.size.y)), Color(0.95, 0.75, 0.5, 0.8 * boss_t))
	if boss_k > 0.0:
		Kit.grad(cv, Rect2(r.position, Vector2(w * boss_k, r.size.y)), Color(0.86, 0.22, 0.17, boss_t), Color(0.55, 0.09, 0.08, boss_t))


## A device at work that has to be guarded (RaidStory.task).
func _draw_task() -> void:
	if raid.story == null or raid.story.task.is_empty() or raid.state != "play":
		return
	var tk: Dictionary = raid.story.task
	var k := clampf(tk.t / tk.need, 0.0, 1.0)
	var blink: bool = not tk.near and int(Game.ms() / 350) % 2 == 0
	var txt: String = "%s  %d%%" % [tk.label, int(k * 100.0)] if tk.near else "%s中断——回到设备旁边" % tk.label
	var y := 38.0 if boss_t > 0.0 else 8.0
	var tx := _top_center(236.0)
	Kit.plate(cv, Rect2(tx - 118.0, y, 236, 26))
	Kit.text(cv, Vector2(tx, y + 11.6), txt, GOLD if tk.near else (RED if blink else Color8(234, 120, 94)), Kit.M, 0.5)
	Kit.bar(cv, Rect2(tx - 110.0, y + 16.5, 220, 4.2), k, GOLD if tk.near else Color8(150, 110, 60))
	if not tk.near:       # which way back
		var sp := _to_screen(tk.pos, 30.0)
		var c := _to_screen(raid.player.global_position, 14.0)
		if sp.distance_to(c) > 60.0:
			var a := (sp - c).angle()
			Kit.arc(cv, c, 44.0, a, GOLD)


## The last decision of the story. The world waits.
func story_choice(cb: Callable) -> void:
	if inv_ui:
		inv_ui.close()
	var d := Dialog.new()
	d.locked = true
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	d.rect = Rect2(110, 70, 420, 204)
	d.set_content("发射机预热完成", "屏幕上只剩两行字。控制台只接受一次输入。\n\n*广播真相\n把许岚的录音和全部数据发给外面。塔会一直开着，直到有人来关掉它；在那之前，它们还会走动。\n\n*关闭白塔\n切断信号。它们会停下来。外面永远不会知道这里发生过什么。", [
		["广播真相", func():
			d.close()
			cb.call("truth"), true, GOLD],
		["关闭白塔", func():
			d.close()
			cb.call("silence"), true, GOLD]])
	get_tree().paused = true
	d.closed.connect(func(): get_tree().paused = false)
	_open_modal(d)


var boss_t := 0.0
var boss_k := 1.0
var boss_lag := 1.0
var boss_name := ""


## A sniper aiming at the player from off-screen: a blinking glint at the screen edge in his direction.
func _draw_sniper_warnings(p: Player) -> void:
	for e in raid.snipers:
		if not (is_instance_valid(e) and not e.dead and e.glint > 0.15 and e.target == p):
			continue
		var sp := _to_screen(e.global_position, 32.0)
		var vs := Game.view_size()
		var vr := Rect2(Vector2(14, 14), vs - Vector2(28, 28))
		if vr.has_point(sp):
			continue
		var c := vs * 0.5
		var d := sp - c
		var k := minf(absf((vr.size.x * 0.5) / d.x) if absf(d.x) > 0.01 else INF, absf((vr.size.y * 0.5) / d.y) if absf(d.y) > 0.01 else INF)
		var ep := c + d * k
		var gv: float = e.glint
		var s := 3.0 + 5.0 * gv * (0.75 + 0.25 * sin(Game.ms() * 0.04))
		var col := Color(1.0, 0.97, 0.85, 0.6 + 0.4 * gv)
		cv.draw_line(ep - Vector2(s * 1.8, 0), ep + Vector2(s * 1.8, 0), col, 1.0)
		cv.draw_line(ep - Vector2(0, s * 1.8), ep + Vector2(0, s * 1.8), col, 1.0)
		cv.draw_rect(Rect2(ep - Vector2(1.5, 1.5), Vector2(3, 3)), col)
		if gv > 0.6 and int(Game.ms() / 150) % 2 == 0:
			_t(ep + (c - ep).normalized() * 14.0 + Vector2(-2, 4), "!", Color8(255, 120, 100))


## Centered text line.
func _tc(y: float, s: String, col: Color, cx := -1.0) -> void:
	if cx < 0.0:
		cx = Game.view_size().x * 0.5
	Kit.text(cv, Vector2(cx, y), s, col, Kit.M, 0.5)


var _ammo_ids := {}


func _ammo_id(cal: String) -> String:
	if not _ammo_ids.has(cal):
		_ammo_ids[cal] = _find_ammo(cal)
	return _ammo_ids[cal]


func _find_ammo(cal: String) -> String:
	for id in Items.db:
		var d: Dictionary = Items.db[id]
		if d.type == "ammo" and d.get("caliber", "") == cal:
			return id
	return ""


func _draw_crosshair(p: Player) -> void:
	var m := Kit.snap(_aim_screen(p.aim_point))
	var scr_h: float = 360.0 * Game.ui_scale
	var now: int = Game.ms()
	var ring := 5.0
	if p.is_firearm_held():
		# BF1 four-line hairline reticle (shared with ui/reticle.gd): hip fire
		# opens the gap by real weapon spread, ADS pulls the ticks in around a
		# tiny centre dot and the centre never moves. A shot kicks the gap open
		# and back; the cursor reticle itself never changes colour.
		var gap := p.reticle_radius()
		var ak := smoothstep(0.0, 1.0, clampf(p.aim_k, 0.0, 1.0))
		ring = gap + lerpf(4.0, 2.9, ak)
		var kick := Reticle.fire_kick(p.reticle_kick_ms, now)
		Reticle.draw_gun(cv, m, gap, p.aim_k, kick, Game.ui_scale, scr_h)
	elif p.weapon and p.weapon.def.get("melee", false):
		Reticle.draw_melee_dot(cv, m, ACC if knife else TXT, Game.ui_scale, scr_h)
		ring = 4.0
	else:
		Reticle.draw_hands(cv, m, Game.ui_scale, scr_h)
		ring = 3.5
	# Per-hit-point yellow X marks: one at every actual impact point, so a
	# shotgun hitting three enemies shows three marks even though the cursor
	# stays on the unhit rear target. Drawn independent of the white reticle.
	if raid.view3d:
		for hm in p.hit_fx:
			var age := float(now - int(hm.ms)) / 1000.0
			var x_dur: float = Reticle.hit_seconds(bool(hm.kill))
			var dmg_dur: float = Reticle.damage_seconds()
			if age >= maxf(x_dur, dmg_dur):
				continue
			var sp: Vector2 = raid.view3d.screen_of3(hm.p3)
			if sp == Vector2.INF:
				continue
			var at: Vector2 = Kit.snap(sp)
			if age < x_dur:
				Reticle.draw_hit_tick(cv, at, bool(hm.kill), age, Game.ui_scale, scr_h)
			var label := str(hm.get("label", ""))
			var dmg := float(hm.get("dmg", 0.0))
			if age < dmg_dur and (label != "" or dmg > 0.0):
				var txt := label if label != "" else "-%d" % maxi(1, int(round(dmg)))
				Reticle.draw_hit_damage(cv, at, txt, age, Game.ui_scale, scr_h)
	if p.weapon and p.weapon.is_reloading():
		var k: float = 1.0 - p.weapon.reloading / max(0.01, p.weapon.reload_total)
		Reticle.draw_reload(cv, m, ring, k, Game.ui_scale, scr_h)


const CORNERS: Array[Rect2] = [Rect2(8, 8, 196, 31), Rect2(548, 8, 84, 62), Rect2(8, 312, 180, 40), Rect2(468, 306, 164, 46)]


## Where a small plate of width w (text line at `at`) can go without lying on the player or on the plates in the corners.
func _free_place(at: Vector2, w: float) -> Vector2:
	var f := _to_screen(raid.player.global_position)
	var up := f.y - 41.0             # over his head, under his feet
	var down := f.y + 16.0
	if absf(at.x - f.x) < w * 0.5 + 9.0 and at.y > up and at.y < down:
		at.y = up if at.y - up < down - at.y else down
	for c in _corners():
		if c.grow(1.0).intersects(Rect2(at.x - w * 0.5, at.y - 11.5, w, 15.0)):
			at.y = c.end.y + 14.0 if c.position.y < 100.0 else c.position.y - 6.0
	var vs := Game.view_size()
	at.x = clampf(at.x, w * 0.5 + 6.0, vs.x - w * 0.5 - 6.0)
	at.y = clampf(at.y, 14.0, vs.y - 8.0)
	return at


func _prompt(at: Vector2, key: String, label: String, col := TXT) -> void:
	Kit.prompt(cv, _free_place(at, Kit.width(label) + 22.0), key, label, col)


## Plate of something a man shouts.
func _bark_rect(b: Dictionary) -> Rect2:
	var w := Kit.width(b.text) + 10.0
	var s := _free_place(_to_screen(b.who.global_position, 30), w)
	return Rect2(s.x - w * 0.5, s.y - 10.5, w, 14)


func _draw_world_text(p: Player) -> void:
	for b in barks:
		if b.who.modulate.a < 0.3:
			continue
		var r := _bark_rect(b)
		Kit.plate(cv, r, clampf(b.t / 0.25, 0.0, 1.0))
		Kit.text(cv, Vector2(r.get_center().x, r.position.y + 10.5), b.text, Color(0.96, 0.84, 0.72, clampf(b.t / 0.25, 0.0, 1.0)), Kit.M, 0.5)
	if raid.state != "play":
		return
	# friendly squads: green chevron over their heads
	for e in raid.friends:
		if is_instance_valid(e) and not e.dead and e.modulate.a > 0.5:
			if e.global_position.distance_to(p.global_position) < 320.0:
				var fs := _to_screen(e.global_position, 36)
				Kit.chevron(cv, fs, Color8(120, 220, 150))
	# knife takedown prompt over an unaware raider in reach
	if not raid.is_hub() and inv_ui == null and not p.dead:
		var tk := knife
		if tk and tk.modulate.a > 0.5 and (p.can_takedown(tk) or p.can_counter(tk)):
			var ts := _to_screen(tk.global_position, tk.tall - 2.0)
			_prompt(ts, "V", "反击" if p.can_counter(tk) else "暗杀", Color8(246, 140, 118))
	if p.riding() and raid.is_hub():
		var gate: bool = raid.nearest_interact().get("kind", "") in ["deploy", "return_camp"]
		if gate:
			_prompt(_to_screen(p.global_position, 42), "Q", "下车后按 E 通行", MONEY)
		else:
			var vs := Game.view_size()
			Kit.keys(cv, Vector2(vs.x * 0.5, vs.y - 32.0), [["W", "朝鼠标骑行"], ["A/D", "转向"], ["S", "脚撑后退"], ["Q", "下车"]], 0.5, TXT)
	if not p.riding() and not p.dead:
		var ride: Dictionary = raid.transport.nearby() if raid.transport else {}
		if not ride.is_empty() and (raid.is_hub() or not intro_card or raid.raid_time >= 4.5):
			var action: String = {"bike": "骑上自行车", "boat": "上船", "cart": "登上铁路手摇车"}[ride.kind]
			_prompt(_to_screen(ride.pos, 44), "Q", action, Color8(111, 221, 205))
		var hi: Dictionary = raid.nearest_interact()
		if not hi.is_empty():
			_prompt(_to_screen(hi.pos, 26), "E", hi.label, MONEY)
		else:
			var box = raid.nearest_box()
			if box:
				_prompt(_to_screen(box.global_position, 24), "E", "搜索 " + box.title)
	if not raid.current_extract.is_empty():
		var k: float = raid.extract_progress / raid.extract_need
		var vs := Game.view_size()
		var er := Rect2(vs.x * 0.5 - 100.0, vs.y * 0.31, 200, 28)
		Kit.plate(cv, er)
		if raid.extract_ok(raid.current_extract):
			Kit.text(cv, Vector2(er.position.x + 8, er.position.y + 12.5), "正在撤离：" + str(raid.current_extract.name), GREEN)
			Kit.text(cv, Vector2(er.position.x + 192, er.position.y + 12.5), "%.1f 秒" % maxf(0.0, raid.extract_need - raid.extract_progress), TXT, Kit.M, 1.0)
			Kit.bar(cv, Rect2(er.position.x + 8, er.position.y + 19, 184, 3.4), k, GREEN)
		else:
			Kit.text(cv, Vector2(er.position.x + 100, er.position.y + 17.5), "%s：%s" % [raid.current_extract.name, raid.extract_tag(raid.current_extract, true)], Kit.RED, Kit.M, 0.5)


func _end_screen(ok: bool) -> void:
	var a: float = clamp(raid.state_t / 1.2, 0.0, 1.0)
	var vs := Game.view_size()
	var cx := vs.x * 0.5
	var ox := cx - 320.0
	var oy := (vs.y - 360.0) * 0.5
	cv.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.02, 0.025, 0.8 * a))
	if a < 1.0:
		return
	var r: Dictionary = Game.last_result
	var col := GREEN if ok else RED
	Kit.text(cv, Vector2(cx, 116.0 + oy), "已撤离" if ok else "阵亡", col, 28, 0.5, true)
	var y := 136.0 + oy
	if not ok and str(r.get("cause", "")) != "":
		_tc(y, str(r.cause), Color8(230, 156, 126))
	Kit.hline(cv, 210.0 + ox, 430.0 + ox, 146.0 + oy, Color(1, 1, 1, 0.16))
	var counts := {}
	for k in r.get("log", []):
		var nm := Foes.name_of(str(k))
		counts[nm] = int(counts.get(nm, 0)) + 1
	var parts := []
	for nm in counts:
		parts.append("%s ×%d" % [nm, counts[nm]])
	var rows := [["地点", str(r.get("zone", "")), TXT], ["用时", "%02d:%02d" % [int(r.get("time", 0)) / 60, int(r.get("time", 0)) % 60], TXT],
		["击杀", " · ".join(parts) if not parts.is_empty() else "无", TXT], ["获得经验", str(int(r.get("xp", 0))), GOLD]]
	rows.append(["带出物资价值", str(r.get("value", 0)), ACC] if ok else ["随身物品", "全部遗失", DIM])
	if r.get("field", "") != "":
		rows.append(["地区熟练度", r.field, GREEN])
	y = 164.0 + oy
	for q: Array in rows:
		Kit.text(cv, Vector2(300.0 + ox, y), q[0], DIM, Kit.M, 1.0)
		for l in Kit.wrap(q[1], 210.0):
			Kit.text(cv, Vector2(314.0 + ox, y), l, q[2])
			y += Kit.LH
		y += 3.0
	if r.get("next_goal", "") != "":
		for line in Kit.wrap("主线下一步 · " + str(r.next_goal), 390.0):
			_tc(y + 3, line, GOLD)
			y += Kit.LH
	if raid.state_t > 1.5:
		Kit.keys(cv, Vector2(cx, maxf(258.0 + oy, y + 14.0)), [["E", "返回营地"]], 0.5, Color(TXT, 0.75 + 0.25 * sin(raid.state_t * 4.0)))
