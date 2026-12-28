extends "res://scripts/tests/play_demo.gd"
## The whole main story as a play video (tools/record_story.py), not a regression test. One step of the story per run
## (--step=0..9; Movie Maker's AVI ends at 4 GB): in the camp the step is taken from its giver, then the raid is played -
## walking there, fighting whoever turns up, doing what the step wants, out at an extract - and back in camp it is handed
## in (what the giver says stays on screen long enough to read). Step 9 ends with the broadcast and the ending.
## Not shown: the side work that earns the givers' trust; the state a player would have by then (quests done, trust,
## gear) is set up at the start of each step. The hero has plenty of ammunition (he still reloads), does not bleed or
## break bones, is kept above 60 hp, and the men hit him less often and less hard, so that no fight can end the video.
##   run_test.ps1 -Scenario story_demo -UserArgs "--step=4 --pics=1 --limit=600" -Timeout 900     try a step (small pictures)

const SEEDS := [5123, 5126, 5129, 7002, 7003, 7005, 7006, 7007, 7008, 7009]
const TODS := ["morning", "morning", "dusk", "morning", "morning", "night", "morning", "dusk", "morning", "dusk"]
const SNOW := [3, 8]            # steps with falling snow
const GUNS := ["kr7", "kr7", "kr7", "kr5", "vk9", "vk9", "kr5", "kr5", "kr5", "rl75"]
const MODS := {
	"kr7": {"optic": "opt_rd", "grip": "grip_v", "stock": "stock_tac", "mag": "mag_kr45"},
	"kr5": {"optic": "opt_rd", "muzzle": "muz_sup545", "grip": "grip_v", "stock": "stock_tac", "mag": "mag_kr5_45"},
	"vk9": {"optic": "opt_rd", "grip": "grip_v", "mag": "mag_vk30"},
	"rl75": {"optic": "opt_rd", "muzzle": "muz_brake", "grip": "grip_bi"}}
const ARMOR := ["", "vest_light", "vest_light", "vest_heavy", "vest_heavy", "vest_heavy", "vest_heavy", "vest_plate", "vest_plate", "vest_plate"]
const HP_MIN := 60.0            # (a grenade takes 47 with ENEMY_DMG)
const ENEMY_DMG := 0.4
const GIVER_POS := {"trader": Vector2i(35, 9), "scientist": Vector2i(10, 23), "guard": Vector2i(21, 28)}

var step_i: int = (func() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--step="):
			return int(a.get_slice("=", 1))
	return 0).call()
var q := {}                     # the story step
var calm_t := 0.0               # since the last hit


func _dt() -> float:
	await get_tree().process_frame
	var d := get_process_delta_time()
	if r and r.player and not r.player.dead and not r.is_hub():
		var p := r.player
		calm_t = 0.0 if not p.hit_marks.is_empty() and float(p.hit_marks[-1].t) > 1.3 else calm_t + d
		p.hp = maxf(p.hp, HP_MIN)
		p.enemy_dmg = ENEMY_DMG
		if calm_t > 2.5 and p.hp < 74.0 and p.use_timer <= 0.0 and not r.ui_open and r.state == "play":
			if Game.pockets.count("medkit") + (Game.bag.count("medkit") if Game.bag else 0) == 0:
				Game.pockets.add("medkit", 1)
			Input.action_release("sprint")
			r.quick_use("quick_2")
		for e in r.enemies:
			if is_instance_valid(e) and e is Raider and not e.has_meta("eased"):
				e.set_meta("eased", true)
				e.accuracy *= 4.0 if e.kind.begins_with("tower") else 2.6
		p.bleed = 0.0
		p.fracture = false
		var cal: String = p.weapon.def.get("caliber", "") if p.weapon else ""
		if cal != "" and p.reserve_for(cal) < 60:
			for a in Items.db:
				if Items.db[a].type == "ammo" and Items.db[a].caliber == cal:
					if Game.bag and Game.bag.add(a, 60) > 0:
						Game.pockets.add(a, 30)
					break
	if pics and Game.ms() > pic_t:
		pic_t = Game.ms() + 500
		var img := get_viewport().get_texture().get_image()
		img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		img.save_jpg("%s/story%d_%03d.jpg" % [AutoTest.shot_dir, step_i, pic_n], 0.85)
		pic_n += 1
	return d


func _wait(t: float) -> void:
	while t > 0.0:
		t -= await _dt()


# ------------------------------------------------------------------ the camp
func _state(k: int) -> void:
	Game.new_game()
	for i in k:
		var d: Dictionary = Quests.MAIN[i]
		Game.quests_done.append(d.id)
		if d.has("unlock"):
			Game.flags[d.unlock] = true
		if d.type == "flag" and i < 9:
			Game.flags[d.flag] = true
	Game.rep.institute = maxi(12, int(q.req_rep) + 2) if q.giver == "scientist" else 12 + k * 6
	Game.rep.wardens = maxi(12, int(q.req_rep) + 2) if q.giver != "scientist" else 12 + k * 7
	Game.day = 1 + k * 2
	Game.money = 18000 + k * 14000
	Game.raid_region = q.region
	Game.gear.w0 = Inventory.new_item(GUNS[k], 1, {"ammo": int(Items.get_def(GUNS[k]).get("mag", 30)), "mods": MODS[GUNS[k]].duplicate() if k > 0 else {}})
	if ARMOR[k] != "":
		Game.gear.armor = Inventory.new_item(ARMOR[k])
	var cal: String = Items.get_def(GUNS[k]).caliber
	for a in Items.db:
		if Items.db[a].type == "ammo" and Items.db[a].caliber == cal:
			Game.bag.add(a, 120)
	Game.pockets.add("medkit", 1)
	if k >= 7:            # the gate of the institute wants the card
		Game.pockets.add("lab_card", 1)


func _hub_go(to: Vector2) -> void:
	await _walk(_path(r.player.global_position, r.free_pos_near(to)), 25.0)


## Read time for a text, as a player would take it.
func _read_t(s: String) -> float:
	return clampf(s.length() / 13.0, 3.0, 11.0)


func _giver_spot() -> Vector2:
	for it in r.interacts:
		if it.kind == q.giver:
			return it.pos
	return r.map.cell_center(GIVER_POS[q.giver])


## To the giver: the step is on offer -> read, accept.
func _take_step() -> void:
	var p := r.player
	var at := _giver_spot()
	p.global_position = r.free_pos_near(r.map.cell_center(Vector2i(22, 18)))
	aim_dir = (at - p.global_position).normalized()
	p.test_aim = p.global_position + aim_dir * 70.0
	await AutoTest.seconds(0.8)
	_mark("camp_start")
	await _hub_go(at + Vector2(0, 10))
	await _idle(0.5, at + Vector2(0, -16))
	r.hud.open_quests(q.giver)
	await AutoTest.frames(3)
	var ui: QuestUI = r.hud.inv_ui
	ui.collect(q.id)
	await _wait(_read_t(q.desc))
	ui.primary()
	AutoTest.log_msg("%s taken: %s" % [q.id, Game.quest_active(q.id)])
	AutoTest.to_core(q.id)         # (filmed: the step's own goal)
	await _wait(1.2)
	ui.close()
	await _wait(0.4)
	# and out: the deploy point, the map of the region
	for it in r.interacts:
		if it.kind == "deploy":
			await _hub_go(it.pos)
			await _idle(0.3, it.pos)
	Game.raid_region = q.region
	Game.raid_tod = TODS[step_i]
	Game.raid_rain = step_i in SNOW
	Game.raid_fog = false
	r.hud._deploy_dialog()
	await _wait(3.2)
	if r.hud.inv_ui:
		r.hud.inv_ui.close()
	await AutoTest.frames(2)
	_mark("camp_end")


func _hand_in() -> void:
	var p := r.player
	var at := _giver_spot()
	p.global_position = r.free_pos_near(at + Vector2(0, 60))
	aim_dir = Vector2.UP
	await AutoTest.seconds(0.6)
	_mark("home_start")
	await _hub_go(at + Vector2(0, 10))
	await _idle(0.4, at + Vector2(0, -16))
	r.hud.open_quests(q.giver)
	await AutoTest.frames(3)
	var ui: QuestUI = r.hud.inv_ui
	ui.collect(q.id)
	await _wait(1.4)
	ui.primary()
	AutoTest.log_msg("%s handed in: %s" % [q.id, q.id in Game.quests_done])
	await _wait(_read_t(str(q.get("done", ""))) + 1.0)
	if is_instance_valid(ui):
		ui.primary()
		await _wait(1.0)
		ui.close()
	await _wait(0.5)
	_mark("home_end")


# ------------------------------------------------------------------ getting about in a raid
## Who hits us from somewhere we are not looking: turn round.
func _hit_from() -> Vector2:
	var p := r.player
	if not p.hit_marks.is_empty() and float(p.hit_marks[-1].t) > 0.9:
		return p.hit_marks[-1].src
	return Vector2.INF


var sh_tg: Node2D = null        # who is being shot at, his health, how long nothing has hit him
var sh_hp := 0.0
var sh_t := 0.0
var sh_path: Array = []
var sh_f := -100


func _shoot(tg: Node2D, t: float) -> void:
	var p := r.player
	var to_e: Vector2 = tg.global_position - p.global_position
	p.test_aim = tg.global_position + Vector2(0, -10)
	p.test_aim_hold = to_e.length() > 110.0
	Input.action_release("sprint")
	aim_dir = to_e.normalized()
	var auto: bool = p.weapon != null and p.weapon.mode() == "auto"
	p.test_fire = fmod(t, 0.62) < 0.38 if auto else fmod(t, 0.4) < 0.1
	var side := Vector2(-aim_dir.y, aim_dir.x) * (0.5 if fmod(t, 3.2) < 1.6 else -0.5)
	p.test_move = -aim_dir + side * 0.6 if to_e.length() < 80.0 else side * 0.45
	# he is behind something, or the bullets do nothing from here: go up to him instead of standing there
	if tg != sh_tg or tg.hp < sh_hp:
		sh_t = 0.0
	sh_tg = tg
	sh_hp = tg.hp
	sh_t += 1.0 / 60.0
	var free := r.line_of_fire(p.global_position + Vector2(0, -8), tg.global_position + Vector2(0, -8))
	if (not free or sh_t > 2.2) and to_e.length() > 55.0:
		if Engine.get_process_frames() - sh_f > 40:
			sh_f = Engine.get_process_frames()
			sh_path = _path(p.global_position, r.free_pos_near(tg.global_position))
		while sh_path.size() > 1 and (sh_path[0] as Vector2).distance_to(p.global_position) < 7.0:
			sh_path.pop_front()
		if not sh_path.is_empty():
			p.test_aim_hold = false
			p.test_move = ((sh_path[0] as Vector2) - p.global_position).normalized()
		if not free:
			p.test_fire = false
	if p.weapon and p.weapon.ammo == 0 and not p.weapon.is_reloading():
		p.test_fire = false
		p.request_reload()


func _stop() -> void:
	Input.action_release("sprint")
	r.player.test_aim_hold = false
	r.player.test_fire = false
	r.player.test_move = Vector2.ZERO


## Runs while there is breath for it.
func _run(on: bool) -> void:
	var p := r.player
	if on and p.use_timer <= 0.0 and (p.sprinting or p.stamina > 55.0) and p.stamina > 8.0:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")


## Walks to goal, fights what comes into sight on the way. False when it took too long.
func _travel(goal: Vector2, max_t := 120.0, near := 10.0, fight_r := 290.0) -> bool:
	var p := r.player
	var path: Array = []
	var t := 0.0
	var still := 0.0
	var stuck := 0
	var last := p.global_position
	while t < max_t and r.state == "play":
		if p.global_position.distance_to(goal) < near:
			break
		var tg := _hostile(fight_r)
		var src := _hit_from()
		if tg:
			_shoot(tg, t)
			path.clear()
			still = 0.0
		else:
			p.test_fire = false
			p.test_aim_hold = false
			if path.is_empty():
				path = _path(p.global_position, goal)
			_run(p.global_position.distance_to(goal) > 120.0 and src == Vector2.INF)
			if p.weapon and p.weapon.ammo < int(p.weapon.def.get("mag", 30)) / 2 and not p.weapon.is_reloading() and p.use_timer <= 0.0:
				p.request_reload()
			while path.size() > 1 and (path[0] as Vector2).distance_to(p.global_position) < 7.0:
				path.pop_front()
			var d: Vector2 = (path[0] as Vector2) - p.global_position
			p.test_move = d.normalized()
			_face(d if src == Vector2.INF else src - p.global_position, 0.12 if src == Vector2.INF else 0.3)
			p.test_aim = p.global_position + aim_dir * 70.0
			still = still + 1.0 / 60.0 if p.global_position.distance_to(last) < 0.4 else 0.0
			if still > 1.4:
				still = 0.0
				stuck += 1
				path = []
				if stuck > 3:          # wedged: a small hop sideways
					p.global_position = r.free_pos_near(p.global_position + d.normalized().rotated(0.8) * 22.0)
					stuck = 0
		last = p.global_position
		t += await _dt()
	_stop()
	var ok := p.global_position.distance_to(goal) < near * 2.5
	if not ok:
		AutoTest.log_msg("travel: %.0f px short of %s after %.0f s" % [p.global_position.distance_to(goal), str(goal), t])
	return ok


## Stays near pos and fights until done says so (or max_t).
func _guard(pos: Vector2, radius: float, done: Callable, max_t: float) -> void:
	var p := r.player
	var t := 0.0
	var look := 0.0
	while t < max_t and not done.call() and r.state == "play":
		var tg := _hostile(340.0)
		var src := _hit_from()
		if tg:
			_shoot(tg, t)
			if p.global_position.distance_to(pos) > radius * 0.6:
				p.test_move = (pos - p.global_position).normalized()
		else:
			p.test_fire = false
			p.test_move = (pos - p.global_position).normalized() if p.global_position.distance_to(pos) > 8.0 else Vector2.ZERO
			look += 1.0 / 60.0
			_face(src - p.global_position if src != Vector2.INF else Vector2.from_angle(look * 0.9), 0.1)
			p.test_aim = p.global_position + aim_dir * 70.0
			if p.weapon and p.weapon.ammo < int(p.weapon.def.get("mag", 30)) / 2 and not p.weapon.is_reloading():
				p.request_reload()
		t += await _dt()
	_stop()
	AutoTest.log_msg("guard: %.1f s" % t)


## Goes after one man until he is down. cap: from then on he has little left (a video, not a duel of ten minutes).
func _hunt_down(e: Actor, cap := 55.0) -> Vector2:
	var p := r.player
	var t := 0.0
	var seen := 0.0
	while is_instance_valid(e) and not e.dead and t < 170.0 and r.state == "play":
		var at := e.global_position
		if at.distance_to(p.global_position) > 260.0 or r.visibility_at(at) <= 0.5:
			var t0 := t
			var path := _path(p.global_position, r.free_pos_near(at))
			while is_instance_valid(e) and not e.dead and t - t0 < 4.0:
				var tg := _hostile(300.0)
				if tg:
					_shoot(tg, t)
				else:
					p.test_fire = false
					while path.size() > 1 and (path[0] as Vector2).distance_to(p.global_position) < 7.0:
						path.pop_front()
					var d: Vector2 = (path[0] as Vector2) - p.global_position
					p.test_move = d.normalized() if at.distance_to(p.global_position) > 150.0 else Vector2.ZERO
					var src := _hit_from()
					_face(d if src == Vector2.INF else src - p.global_position, 0.15)
					p.test_aim = p.global_position + aim_dir * 70.0
				var dt := await _dt()
				t += dt
				if is_instance_valid(e) and r.visibility_at(e.global_position) > 0.5 and e.global_position.distance_to(p.global_position) < 280.0:
					break
		else:
			_shoot(e, t)
			seen += 1.0 / 60.0
			if seen > cap and e.hp > 40.0:
				e.hp = 40.0
			t += await _dt()
	_stop()
	AutoTest.log_msg("hunt: %s dead %s after %.1f s (in sight %.1f)" % [e.title if is_instance_valid(e) else "?", not is_instance_valid(e) or e.dead, t, seen])
	return e.global_position if is_instance_valid(e) else p.global_position


## To the box (or body) that holds the thing, opens it, takes n of it.
func _loot(item: String, n: int, max_d := 1.0e9) -> int:
	var best: LootBox = null
	for b in r.boxes:
		if is_instance_valid(b) and b.inv.count(item) > 0:
			var d: float = b.global_position.distance_to(r.player.global_position)
			if d < max_d and (best == null or d < best.global_position.distance_to(r.player.global_position)):
				best = b
	if best == null:
		AutoTest.log_msg("loot: nobody has " + item)
		return 0
	await _travel(r.free_pos_near(best.global_position + Vector2(0, 14)), 90.0, 10.0)
	await _idle(0.4, best.global_position)
	if not is_instance_valid(best):
		return 0
	r.open_loot(best)
	await _wait(1.1)
	var got := best.inv.take(item, n)
	if got > 0 and Game.pockets.add(item, got) > 0 and Game.bag:
		Game.bag.add(item, 1)
	Sfx.ui("ui_pick")
	if r.hud.inv_ui:
		r.hud.inv_ui.queue_redraw()
	await _wait(1.2)
	if r.hud.inv_ui and r.hud.inv_ui.has_method("close"):
		r.hud.inv_ui.close()
	await _wait(0.3)
	AutoTest.log_msg("loot: %s x%d, owned %d" % [item, got, Game.count_owned(item)])
	return got


func _device(id: String) -> Dictionary:
	var best := {}
	for it in r.interacts:       # (a door has one on each side: the nearer one)
		if str(it.get("id", "")) == id and (best.is_empty() or it.pos.distance_to(r.player.global_position) < best.pos.distance_to(r.player.global_position)):
			best = it
	return best


func _use(id: String, near := 14.0) -> void:
	var dev := _device(id)
	if dev.is_empty():
		AutoTest.log_msg("no device " + id)
		return
	await _travel(r.free_pos_near(dev.pos), 150.0, near)
	await _idle(0.4, dev.pos + Vector2(0, -10))
	r.ops.use(dev)
	await _wait(0.4)


## The steel gate of the institute (the card in the pocket opens it).
func _through_gate() -> void:
	var g: Vector2 = r.map.places["gate"]
	await _travel(r.free_pos_near(g + Vector2(0, 26)), 200.0, 14.0)
	await _idle(0.5, g)
	for it in r.interacts:
		if it.kind == "door" and it.id == "gate" and it.pos.y > g.y - 8.0:
			r.ops.use(it)
			break
	await _wait(1.6)


func _extract() -> void:
	var best := {}
	for e in r.extracts:
		if str(e.get("need", "")) == "" or (str(e.get("need", "")) != "" and r.extract_ok(e) and e.name == "老葛的卡车"):
			if best.is_empty() or r.player.global_position.distance_to(e.pos) < r.player.global_position.distance_to(best.pos):
				best = e
	if q.id == "m_final":
		for e in r.extracts:
			if e.name == "老葛的卡车":
				best = e
	if best.is_empty():
		best = r.extracts[0]
	AutoTest.log_msg("extract: %s, %d px away" % [best.name, int(r.player.global_position.distance_to(best.pos))])
	await _travel(best.pos, 260.0, 14.0)
	await _guard(best.pos, minf(float(best.get("r", 40.0)) * 0.6, 40.0), func(): return r.state != "play", 14.0)
	if r.state == "play":
		AutoTest.log_msg("extract: forced")
		r._finish_raid(true)
	AutoTest.log_msg("raid over: %s, %d kills, %.0f s" % [r.state, r.kills, r.raid_time])
	await AutoTest.seconds(4.5)
	_mark("raid_end")
	r.hud._leave()
	await AutoTest.seconds(0.8)
	r = _raid()


# ------------------------------------------------------------------ the steps
func _raid_start() -> void:
	Game.raid_region = q.region
	Game.raid_seed = SEEDS[step_i]
	Game.raid_tod = TODS[step_i]
	Game.raid_rain = step_i in SNOW
	Game.raid_fog = false
	Game.world = {"threat": 1 if step_i < 3 else 2, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	await AutoTest.seconds(0.15)
	r = _raid()
	r.player.max_hp = 100.0
	r.player.hp = 92.0
	_mark("raid_start")
	await _wait(1.8)


func _play_step() -> void:
	var pl: Dictionary = r.map.places
	match str(q.id):
		"m_listen":
			await _use("relay_tap")
			await _guard(_device("relay_tap").pos, 30.0, func(): return Game.quest_ready("m_listen"), 20.0)
		"m_route":
			await _loot("route_map", 1)
		"m_badger":
			var boss := _enemy(func(e): return e.kind == "boss_badger")
			await _travel(r.free_pos_near(pl["badger"]), 160.0, 170.0)
			if boss:
				await _hunt_down(boss)
			await _loot("gate_key", 1)
		"m_town":
			await _travel(pl["square"], 220.0, 40.0)
			await _guard(pl["square"], 60.0, func(): return false, 6.0)
			AutoTest.log_msg("square seen: %s" % r.story.visited.has("square"))
		"m_records":
			var n := 0
			for k in 4:
				n += await _loot("med_records", 3 - n)
				if n >= 3:
					break
		"m_power":
			for i in 3:
				var todo: Array = []
				for k in 3:
					var it := _device("breaker_%d" % k)
					if not it.is_empty() and not it.get("off", false) and not r.ops.breakers.has(it.id):
						todo.append(it)
				if todo.is_empty():
					break
				todo.sort_custom(func(a, b): return a.pos.distance_to(r.player.global_position) < b.pos.distance_to(r.player.global_position))
				await _use(todo[0].id)
			await _wait(2.5)
			AutoTest.log_msg("power: %s" % Game.flags.get("power", false))
		"m_card":
			var off := _enemy(func(e): return e.get_meta("drops", []).any(func(x): return x[0] == "lab_card"))
			await _travel(r.free_pos_near(pl["gate"] + Vector2(0, 150)), 220.0, 60.0)
			if off:
				await _hunt_down(off)
			await _loot("lab_card", 1)
			await _guard(r.player.global_position, 60.0, func(): return false, 2.5)
		"m_server":
			await _through_gate()
			await _use("server_door")
			await _use("server")
			await _guard(_device("server").pos, 50.0, func(): return r.story.copied or r.story.task.is_empty(), 45.0)
			if Game.count_owned("lab_data") == 0:
				await _loot("lab_data", 1)
		"m_crow":
			await _through_gate()
			var crow := _enemy(func(e): return e.kind == "boss_crow")
			if crow:
				await _hunt_down(crow, 60.0)
			await _loot("tower_core", 1)
		"m_final":
			await _through_gate()
			await _use("transmitter")
			var pos: Vector2 = pl["transmitter"]
			await _guard(pos, 60.0, func(): return r.hud.inv_ui is Dialog or r.story.task.is_empty(), 110.0)
			var t := 0.0
			while not (r.hud.inv_ui is Dialog) and t < 4.0:
				t += await _dt()
			if r.hud.inv_ui is Dialog:
				await get_tree().create_timer(6.5, true).timeout       # (the game is paused: the choice is read)
				(r.hud.inv_ui as Dialog).choose(0)
				AutoTest.log_msg("choice: %s" % Story.ending())
			await _wait(3.0)


func _enemy(f: Callable) -> Actor:
	for e in r.enemies:
		if is_instance_valid(e) and not e.dead and f.call(e):
			return e
	AutoTest.log_msg("nobody like that")
	return null


func _ending() -> void:
	await AutoTest.seconds(0.3)
	var el: Control = null
	for c in get_tree().current_scene.get_children():
		if c is CanvasLayer and c.get_child_count() > 0 and c.get_child(0).has_method("advance"):
			el = c.get_child(0)
	if el == null:
		AutoTest.log_msg("no ending screen")
		return
	_mark("ending_start")
	var all: float = 1.5 + el.lines.size() * 4.2 + 2.5
	while is_instance_valid(el) and el.page == 0 and el.t < all:
		await get_tree().process_frame
	if is_instance_valid(el):
		el.advance()
		await AutoTest.seconds(9.0)
	_mark("ending_end")


func run() -> void:
	await AutoTest.frames(5)
	r = _raid()
	q = Quests.MAIN[step_i]
	if r and r.title_mode:
		_mark("title_start")
		await AutoTest.seconds(5.0)
		_mark("title_end")
	_state(step_i)
	await _goto("hub")
	await _take_step()
	await _raid_start()
	await _play_step()
	AutoTest.past(q.id)
	AutoTest.log_msg("%s ready: %s" % [q.id, Game.quest_ready(q.id)])
	if r.state == "dead":
		AutoTest.log_msg("FAILED: the hero died in %s" % q.id)
		AutoTest.finish(1)
		return
	await _extract()
	if q.id == "m_final":
		await _ending()
	else:
		await _hand_in()
	AutoTest.log_msg("PASS" if q.id in Game.quests_done else "FAILED: %s not done" % q.id)
	AutoTest.finish(0 if q.id in Game.quests_done else 1)
