extends Node
## Open-frame notice board (0.21.2):
## - the board panel, roof and two posts block shots where the model really is solid;
## - the empty space under the panel lets bullets and the crosshair through to the ground behind;
## - walking still treats the whole 2x1 footprint as solid.

const PXM := 16.0
var r: Raid
var p: Player
var v: View3D
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _equip() -> void:
	Game.gear.w0 = Inventory.new_item("kr7", 1, {"ammo": 60})
	Game.gear.w1 = {}
	r.sync_player_from_gear()
	p.slot_i = 0
	p.equip("kr7", false, {})
	p.weapon.ammo = 99
	p.melee_cd = 0.0
	p.test_fire = false
	p.test_move = Vector2.ZERO
	p.test_aim = Vector2.INF
	p.test_surface = {}


func _cast_to(raw: Vector2, h: float) -> Dictionary:
	var ox := p.global_position.x / PXM
	var oz := p.global_position.y / PXM
	var ex := raw.x / PXM - ox
	var ez := raw.y / PXM - oz
	var hd := maxf(0.6, sqrt(ex * ex + ez * ez))
	var E := ex / hd
	var D := ez / hd
	var T := clampf((h - View3D.GUN_Y) / hd, -3.2, 3.2)
	return r.bullets._cast(ox, oz, View3D.GUN_Y, E, T, D, 80.0, 1.0, p, 0, true)


func run() -> void:
	await AutoTest.seconds(0.8)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r == null:
		AutoTest.log_msg("no raid")
		AutoTest.finish(1)
		return
	p = r.player
	v = r.view3d
	if r.hud:
		r.hud._show_map(false)
		if r.hud.inv_ui != null:
			r.hud.inv_ui.close()
	p.hp = 99999.0
	_equip()
	await AutoTest.frames(3)
	_check(r.mode == "hub", "camp hub loaded")

	var board := {}
	for pr in r.map.props:
		if str(pr.get("kind", "")) == "model" and str(pr.get("m", "")) == "board":
			board = pr
			break
	_check(not board.is_empty(), "notice board prop found in camp")
	if board.is_empty():
		AutoTest.finish(1)
		return
	var bpos: Vector2 = board.pos
	AutoTest.log_msg("board at %s rot=%s cover_boxes=%d" % [str(bpos), str(board.get("rot", 0)), r.cover_boxes.size()])
	_check(r.cover_boxes.size() >= 4, "notice board built as real 3D cover boxes (%d)" % r.cover_boxes.size())
	_check(r.map.is_solid(r.map.cell_of(bpos + Vector2(0, 0))), "board footprint still blocks walking")

	# Stand 3 m south of the board, facing its front (+Z).
	p.global_position = bpos + Vector2(0, 3.0 * PXM)
	p.test_move = Vector2.ZERO
	p.test_aim = Vector2.INF
	p.test_surface = {}
	await AutoTest.seconds(0.55)

	# 1. Empty space under the panel: a shot aimed at the ground 0.3 m behind the board
	# centre passes beneath the panel and reaches the ground.
	var under := bpos + Vector2(0, -5)
	var res_under := _cast_to(under, 0.0)
	AutoTest.log_msg("under shot: kind=%s t=%.2f mat=%s" % [str(res_under.get("kind", "")), float(res_under.get("t", -1.0)), str(res_under.get("mat", ""))])
	_check(str(res_under.get("kind", "")) == "ground", "bullet passes under the notice board and reaches the ground behind")
	var want_len := Vector2(under - p.global_position).length() / PXM
	_check(absf(float(res_under.get("t", 0.0)) - want_len) < 0.12, "under shot lands on the aimed ground behind the board (t=%.2f, want %.2f)" % [float(res_under.get("t", 0.0)), want_len])

	var mp_under: Vector2 = v.cam.unproject_position(Vector3(under.x / PXM, 0.0, under.y / PXM))
	var su: Dictionary = v.cursor_surface(mp_under)
	AutoTest.log_msg("under cursor: kind=%s h=%.2f raw=%s target=%s" % [str(su.get("kind", "")), float(su.get("h", -1.0)), str(su.get("raw", Vector2.ZERO)), str(under)])
	_check(str(su.get("kind", "")) == "ground", "crosshair in the gap under the board picks the ground (got %s h=%.2f)" % [str(su.get("kind", "")), float(su.get("h", -1.0))])
	_check((su.get("raw", Vector2.INF) as Vector2).distance_to(under) < 14.0, "gap crosshair lands under the board instead of on its face")

	# 2. The wooden panel itself still stops shots and picks as a prop surface.
	var panel2 := bpos + Vector2(0, 0)
	var res_panel := _cast_to(panel2, 1.3)
	AutoTest.log_msg("panel shot: kind=%s t=%.2f mat=%s y=%.2f" % [str(res_panel.get("kind", "")), float(res_panel.get("t", -1.0)), str(res_panel.get("mat", "")), View3D.GUN_Y + float(res_panel.get("t", 0.0)) * float(res_panel.get("ny", 0.0))])
	_check(str(res_panel.get("kind", "")) == "solid" and str(res_panel.get("mat", "")) == "wood", "board panel still blocks the shot (wood)")
	var mp_panel: Vector2 = v.cam.unproject_position(Vector3(panel2.x / PXM, 1.3, panel2.y / PXM))
	var sp: Dictionary = v.cursor_surface(mp_panel)
	AutoTest.log_msg("panel cursor: kind=%s h=%.2f raw=%s" % [str(sp.get("kind", "")), float(sp.get("h", -1.0)), str(sp.get("raw", Vector2.ZERO))])
	_check(str(sp.get("kind", "")) == "prop" and float(sp.get("h", 0.0)) > 0.7 and float(sp.get("h", 0.0)) < 1.95, "crosshair on the panel still hits the board prop")

	# 3. Real shot through the gap: ground impact, no wood hole on the board.
	var holes0: int = v.fx.holes.total
	var marks0: int = v.fx.marks.total
	r.bullets.spawn(p.global_position, (under - p.global_position).normalized(), p.weapon.def, p, 0, 1.0, su, 0.0, true)
	await AutoTest.frames(2)
	AutoTest.log_msg("gap shot fx: marks %d->%d holes %d->%d" % [marks0, v.fx.marks.total, holes0, v.fx.holes.total])
	_check(v.fx.marks.total > marks0, "shot through the gap leaves a ground impact behind the board")
	_check(v.fx.holes.total == holes0, "shot through the gap leaves no wood hole on the board")

	# 4. Real shot on the panel: wood hole appears.
	var holes1: int = v.fx.holes.total
	r.bullets.spawn(p.global_position, (panel2 - p.global_position).normalized(), p.weapon.def, p, 0, 1.0, sp, 0.0, true)
	await AutoTest.frames(2)
	AutoTest.log_msg("panel shot fx: holes %d->%d" % [holes1, v.fx.holes.total])
	_check(v.fx.holes.total > holes1, "shot on the panel leaves a wood hole")

	await AutoTest.shot("board_gap")
	if bad == 0:
		AutoTest.log_msg("PASS board_gap")
	AutoTest.finish(1 if bad > 0 else 0)