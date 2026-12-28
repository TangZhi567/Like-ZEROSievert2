extends Node
## Empty-magazine auto reload: firing the last round starts a reload at once
## (if matching reserve ammunition is carried); shell-by-shell guns keep
## reloading until their magazine is full. Picking up an already-empty gun
## without firing does not start a reload by itself.

var r: Raid
var p: Player
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _open() -> void:
	Game.raid_region = "forest"
	Game.raid_seed = 1041
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	_check(r != null and not r.is_hub(), "a raid booted")
	if r == null:
		AutoTest.finish(1)
		return
	p = r.player
	p.hp = 99999.0
	p.test_move = Vector2.ZERO
	p.test_fire = false
	for e in r.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	r.enemies.clear()


func _smoke_test() -> void:
	# ---- 1. KR-7: last round leaves the magazine -> auto reload starts at once
	Game.pockets.items.clear()
	Game.pockets.add("a_762x39", 45)
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 1})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.test_fire = false
	p.weapon.trigger_was_down = false
	p.test_aim = p.global_position + Vector2(140, 0)
	await AutoTest.frames(4)
	_check(p.weapon.id == "kr7" and p.weapon.ammo == 1, "KR-7 starts with one round")
	var shots0: int = r.shots
	p.test_fire = true
	await AutoTest.frames(3)
	p.test_fire = false
	_check(r.shots == shots0 + 1, "the last round was fired")
	_check(p.weapon.ammo == 0 and p.weapon.is_reloading(),
		"empty magazine auto-starts reload at once (ammo=%d reloading=%s)" % [p.weapon.ammo, str(p.weapon.is_reloading())])
	var rt: float = p.weapon.reload_total
	await AutoTest.seconds(rt + 0.25)
	_check(p.weapon.ammo == int(p.weapon.def.get("mag", 30)) and not p.weapon.is_reloading(),
		"auto reload refills the magazine (%d/%d, reloading=%s)" % [p.weapon.ammo, int(p.weapon.def.get("mag", 30)), str(p.weapon.is_reloading())])
	_check(r.inv_count_caliber("762x39") == 15, "auto reload uses reserve rounds (left %d)" % r.inv_count_caliber("762x39"))

	# ---- 2. Double-barrel shotgun: one shell at a time, then keeps going to full
	Game.pockets.items.clear()
	Game.pockets.add("a_12ga", 10)
	Game.gear.w0 = Inventory.new_item("db12", 1, {"ammo": 1})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.test_fire = false
	p.weapon.trigger_was_down = false
	p.test_aim = p.global_position + Vector2(140, 0)
	await AutoTest.frames(4)
	_check(p.weapon.id == "db12" and p.weapon.ammo == 1, "break-action shotgun starts with one shell")
	p.test_fire = true
	await AutoTest.frames(3)
	p.test_fire = false
	_check(p.weapon.ammo == 0 and p.weapon.is_reloading(), "shotgun auto-starts shell reload after its last shot")
	var t0: int = Time.get_ticks_msec()
	while p.weapon.is_reloading() and Time.get_ticks_msec() - t0 < 4000:
		await AutoTest.frames(2)
	var dm: int = int(p.weapon.def.get("mag", 2))
	_check(p.weapon.ammo == dm and not p.weapon.is_reloading(),
		"shell-by-shell auto reload fills the whole magazine (%d/%d)" % [p.weapon.ammo, dm])

	# ---- 3. Equipping an already-empty gun without firing does not auto reload
	Game.pockets.items.clear()
	Game.pockets.add("a_762x39", 60)
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 0})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.test_fire = false
	p.weapon.trigger_was_down = false
	await AutoTest.seconds(0.25)
	_check(p.weapon.ammo == 0 and not p.weapon.is_reloading(),
		"switching to an already-empty gun does not reload by itself (reloading=%s)" % str(p.weapon.is_reloading()))
	AutoTest.log_msg("auto reload: mag=%d left=%d | empty-switch reloading=%s" % [
		p.weapon.ammo, r.inv_count_caliber("762x39"), str(p.weapon.is_reloading())])


func run() -> void:
	await _open()
	if r == null:
		return
	await _smoke_test()
	AutoTest.log_msg("%s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)