extends Node
## Breakable range dummy: hits on the real 3D surface remove the matching wooden
## part (left/right crossbar arms, top stick + head) and snapping the lower
## support stick folds the whole upper dummy down; everything resets after a wait.

var r: Raid
var p: Player
var v: View3D
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _entry(t) -> Dictionary:
	for tn in v.training_nodes:
		if tn.t == t:
			return tn
	return {}


func _surf_at(world: Vector3) -> Dictionary:
	var mp: Vector2 = v.cam.unproject_position(world)
	return v.cursor_surface(mp)


func _shoot(surf: Dictionary, dmg: float, shots: int) -> void:
	var def := {"damage": dmg, "range": 520.0, "pen": 1, "fx": "pistol"}
	for i in shots:
		r.bullets.spawn(p.global_position, Vector2(1, 0), def, p, 0, 1.0, surf, 0.0, true)
		await AutoTest.frames(2)


func run() -> void:
	await AutoTest.seconds(0.8)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r == null or r.view3d == null:
		AutoTest.log_msg("no raid/view3d")
		AutoTest.finish(1)
		return
	p = r.player
	v = r.view3d
	r.hud._show_map(false)
	if r.hud.inv_ui != null:
		r.hud.inv_ui.close()
	p.hp = 99999.0
	p.test_move = Vector2.ZERO
	p.test_fire = false
	p.test_aim = Vector2.INF
	p.test_surface = {}
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 30})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("kr7", false, {})

	var rt = null
	for t in r.training_targets:
		if is_instance_valid(t) and not t.dead and t.target_kind != "melee":
			if rt == null or t.global_position.y < rt.global_position.y:
				rt = t
	_check(rt != null, "found a range target")
	if rt == null:
		AutoTest.finish(1)
		return
	var tgt = rt
	p.global_position = tgt.global_position + Vector2(56, 0)
	await AutoTest.seconds(0.35)

	# ---- part_at classification (local coordinates around target yaw = PI/2)
	var tp: Vector2 = tgt.global_position
	var k := 1.0
	var local3 := func(lx: float, y: float, lz: float) -> Vector3:
		var cs := cos(tgt.target_yaw)
		var sn := sin(tgt.target_yaw)
		return Vector3(tp.x / View3D.PXM + lx * cs + lz * sn, y * k, tp.y / View3D.PXM - lx * sn + lz * cs)
	_check(tgt.part_at(local3.call(0.0, 0.45, 0.0)) == "post_low", "lower stick point maps to post_low")
	_check(tgt.part_at(local3.call(0.02, 1.56, 0.0)) == "post_top", "top stick/head point maps to post_top")
	_check(tgt.part_at(local3.call(-0.36, 1.27, 0.0)) == "arm_l", "left crossbar point maps to arm_l")
	_check(tgt.part_at(local3.call(0.36, 1.27, 0.0)) == "arm_r", "right crossbar point maps to arm_r")
	_check(tgt.part_at(local3.call(0.0, 1.04, 0.1)) == "core", "sack body maps to core")
	_check(tgt.part_at(Vector3.INF) == "core", "2D-only hit has no breakable part")

	var en := _entry(tgt)
	_check(not en.is_empty() and en.parts.size() == 5 and en.stump != null, "dummy is built from 5 breakable parts + stump")
	if en.is_empty():
		AutoTest.finish(1)
		return
	await AutoTest.shot("dummy_break_0_intact")

	# ---- core (straw sack): takes damage but never snaps off
	var s_core := _surf_at(local3.call(0.0, 1.04, 0.12))
	_check(str(s_core.get("kind", "")) == "actor" and s_core.get("actor") == tgt and str(s_core.get("part", "")) == "core",
		"torso pixel picks the core mesh (kind=%s part=%s)" % [str(s_core.get("kind", "")), str(s_core.get("part", ""))])
	var d0: float = tgt.total_damage
	var h0: int = tgt.hits
	var b0: int = tgt.break_count
	await _shoot(s_core, 20.0, 1)
	_check(tgt.hits == h0 + 1 and tgt.total_damage - d0 > 5.0, "core hit still damages the target")
	_check(tgt.break_count == b0 and tgt.parts_broken.is_empty(), "core hit does not break a part")

	# ---- right crossbar arm: two 20-dmg shots snap it off; target stays standing
	var arm_r_mi: MeshInstance3D = en.parts.get("arm_r")
	var s_r := _surf_at(arm_r_mi.global_transform * Vector3(0.14, 0.0, 0.0))
	_check(str(s_r.get("kind", "")) == "actor" and s_r.get("actor") == tgt and str(s_r.get("part", "")) == "arm_r",
		"right arm pixel picks arm_r (kind=%s part=%s)" % [str(s_r.get("kind", "")), str(s_r.get("part", ""))])
	await _shoot(s_r, 20.0, 1)
	_check(not tgt.parts_broken.has("arm_r") and float(tgt.part_hp.get("arm_r", 0.0)) > 0.0, "one hit only weakens the arm")
	await _shoot(s_r, 20.0, 1)
	_check(tgt.parts_broken.has("arm_r") and tgt.break_count == b0 + 1, "second hit snaps the right arm off")
	_check(not en.parts.has("arm_r") and not en.picks.has("arm_r") and en.debris.size() == 1, "right arm mesh/pick moved to debris")
	_check(not tgt.dead, "target still stands after losing one arm")
	_check((en.debris[0].node as Node).get_parent() == v, "broken arm is reparented to the 3D view for tumbling")
	await AutoTest.frames(6)
	_check(float(en.debris[0].angle) > 0.05, "broken arm is tumbling")

	# ---- left crossbar arm
	var arm_l_mi: MeshInstance3D = en.parts.get("arm_l")
	var s_l := _surf_at(arm_l_mi.global_transform * Vector3(-0.14, 0.0, 0.0))
	_check(str(s_l.get("kind", "")) == "actor" and s_l.get("actor") == tgt and str(s_l.get("part", "")) == "arm_l",
		"left arm pixel picks arm_l (kind=%s part=%s)" % [str(s_l.get("kind", "")), str(s_l.get("part", ""))])
	await _shoot(s_l, 20.0, 2)
	_check(tgt.parts_broken.has("arm_l") and not en.parts.has("arm_l") and en.debris.size() == 2,
		"left arm snaps off independently")
	_check(not tgt.dead, "target still stands after losing both arms")

	# ---- top stick + head
	var top_mi: MeshInstance3D = en.parts.get("post_top")
	var s_top := _surf_at(top_mi.global_transform * Vector3(0.02, 0.06, 0.02))
	_check(str(s_top.get("kind", "")) == "actor" and s_top.get("actor") == tgt and str(s_top.get("part", "")) == "post_top",
		"head pixel picks post_top (kind=%s part=%s)" % [str(s_top.get("kind", "")), str(s_top.get("part", ""))])
	await _shoot(s_top, 20.0, 2)
	_check(tgt.parts_broken.has("post_top") and not en.parts.has("post_top") and en.debris.size() == 3,
		"top stick + head snaps off independently")
	_check(not tgt.dead, "target still stands after losing arms and head")
	await AutoTest.seconds(0.7)
	await AutoTest.shot("dummy_break_1_parts_off")

	# ---- lower support stick: snapping it folds the whole upper dummy down
	var s_low := _surf_at(local3.call(0.0, 0.45, 0.0))
	AutoTest.log_msg("low pixel kind=%s part=%s p3=%s" % [str(s_low.get("kind", "")), str(s_low.get("part", "")), str(s_low.get("p3", Vector3.INF))])
	_check(str(s_low.get("kind", "")) == "actor" and s_low.get("actor") == tgt and str(s_low.get("part", "")) == "post_low",
		"lower stick pixel picks post_low (kind=%s part=%s)" % [str(s_low.get("kind", "")), str(s_low.get("part", ""))])
	await _shoot(s_low, 20.0, 2)
	_check(not tgt.structure_down, "two weak hits leave the lower stick intact")
	await _shoot(s_low, 20.0, 1)
	_check(tgt.parts_broken.has("post_low") and tgt.structure_down and tgt.dead, "lower stick snapped: structure folds")
	_check(en.collapsing and en.picks.is_empty(), "fold started and every pick volume removed")
	await AutoTest.seconds(1.1)
	_check((en.body as Node3D).transform.basis.y.y < 0.45, "upper dummy folded down (up.y=%.2f)" % (en.body as Node3D).transform.basis.y.y)
	var s_dead := _surf_at(local3.call(0.0, 1.04, 0.12))
	_check(str(s_dead.get("kind", "")) != "actor", "folded target no longer catches pointer picks")
	await AutoTest.shot("dummy_break_2_folded")

	# ---- auto reset after RESPAWN_TIME
	await AutoTest.seconds(3.2)
	_check(not tgt.dead and not tgt.structure_down and tgt.parts_broken.is_empty() and tgt.part_hp.size() == 4,
		"dummy reassembles after the reset wait")
	var en2 := _entry(tgt)
	_check(not en2.is_empty() and en2.parts.size() == 5 and not en2.collapsing and en2.debris.is_empty(),
		"reset rebuilt all 5 breakable parts")
	await AutoTest.frames(3)
	_check(en2 != en and not is_instance_valid(en.get("n")), "old broken dummy root was freed")
	var s_again := _surf_at(local3.call(0.0, 1.04, 0.12))
	_check(str(s_again.get("kind", "")) == "actor" and s_again.get("actor") == tgt, "reset dummy is pickable again")
	await AutoTest.seconds(0.25)
	await AutoTest.shot("dummy_break_3_respawn")

	AutoTest.log_msg("dummy_break %s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)