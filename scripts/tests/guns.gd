extends Node
## Every gun in the game: held on the player (close-up), stats, shots on a dummy at its own working distance.
## Also the second batch's attachments, and that each caliber has ammo, a trader or loot source and a recipe.

const NEW := ["bk41", "rv44", "db12", "kr5", "dr10", "vk9", "rl75"]


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(8)
	var r := _scene_raid()
	var p := r.player
	for e in r.enemies:
		if is_instance_valid(e):
			e.queue_free()
	r.enemies.clear()
	r.fog_enabled = false
	# a clear lane to the east
	var spot := _lane(r, 22)
	p.global_position = r.map.cell_center(spot)
	await AutoTest.frames(3)
	var bad := 0
	for id in Items.db:
		var d: Dictionary = Items.db[id]
		if d.type != "weapon":
			continue
		# Hand tools share the weapon inventory category but do not use firearm
		# calibers or ammunition. They are covered by melee_tools.gd instead.
		if bool(d.get("melee", false)):
			continue
		var ammo := ""
		for a in Items.db:
			if Items.db[a].get("type", "") == "ammo" and Items.db[a].get("caliber", "") == d.get("caliber", ""):
				ammo = a
		var src := _sources(id)
		var asrc := _sources(ammo)
		if ammo == "" or src == "" or asrc == "":
			bad += 1
		AutoTest.log_msg("%-6s %-10s %s ammo=%s [%s] slots=%s from=[%s]" % [id, d.name, d.caliber, ammo, asrc, str(Gunsmith.slots_of(id)), src])
	for id in Items.db:
		var d: Dictionary = Items.db[id]
		if d.type == "mod":
			for w in d.fits:
				if not Gunsmith.fits(w, id):
					bad += 1
					AutoTest.log_msg("BAD: %s says it fits %s but the gun has no %s slot" % [id, w, d.slot])
			if _sources(id) == "":
				bad += 1
				AutoTest.log_msg("BAD: %s cannot be found anywhere" % id)
		# Inventory icons live in assets/icons under the item id. Game.tex(d.icon)
		# points at the legacy sprite atlas name and is not the UI lookup path.
		if Icons.tex(id) == null:
			bad += 1
			AutoTest.log_msg("BAD: no icon for " + id)
	p.torch = false
	for id in NEW:
		var mods := {}
		for s in Gunsmith.slots_of(id):
			for m in Items.db:
				if Gunsmith.fits(id, m) and Items.db[m].slot == s:
					mods[s] = m    # the last one that fits: the new ones come last
		for full in [false, true]:
			p.slots[0] = id
			p.slot_mods[0] = mods if full else {}
			p.slot_i = 0
			p.equip(id, true, p.slot_mods[0])
			p.test_aim = p.global_position + Vector2(120, 34)
			await AutoTest.frames(6)
			await _close(id + ("_mods" if full else ""))
			p.test_aim = p.global_position + Vector2(-120, -30)
			await AutoTest.frames(4)
		# shoot a standing dummy at the gun's working distance, hip fire
		var dist: float = {"db12": 70.0, "rv44": 130.0, "bk41": 110.0, "vk9": 130.0}.get(id, 190.0)
		var foe: Raider = r.spawn_ai("raider_a", p.global_position + Vector2(dist, 0), 90, "pm9")
		foe.set_physics_process(false)
		foe.max_hp = 100000.0
		foe.hp = 100000.0
		p.slot_mods[0] = {}
		p.equip(id, true)
		p.test_aim = foe.global_position + Vector2(0, -10)
		await AutoTest.frames(4)
		var hp0 := foe.hp
		var sh0: int = r.shots             # camp firing is infinite-ammo: ammo no longer drops per shot
		var t0 := Time.get_ticks_msec()
		var pulses := 0              # times the screen was given a shake (not at every shot any more)
		var tr := p.trauma
		while p.weapon.ammo > 0 and Time.get_ticks_msec() - t0 < 2500:
			p.test_fire = true
			await AutoTest.frames(1)
			if p.trauma > tr + 0.01:
				pulses += 1
			tr = p.trauma
			if p.weapon.mode() != "auto":
				p.test_fire = false
				await AutoTest.frames(1)
			if Time.get_ticks_msec() - t0 > 260 and not has_meta(id):
				set_meta(id, true)
				await AutoTest.shot(id + "_fire")
		p.test_fire = false
		await AutoTest.seconds(0.4)
		var secs := (Time.get_ticks_msec() - t0 - 400) / 1000.0
		var shots: int = r.shots - sh0
		AutoTest.log_msg("%-6s %2d shots in %.2fs at %dm: damage %d (%.1f per shot, %d per second) noise %.2f" % [id, shots, secs, int(dist / 16.0),
			int(hp0 - foe.hp), (hp0 - foe.hp) / maxf(1, shots), int((hp0 - foe.hp) / maxf(0.1, secs)), p.weapon.def.noise])
		AutoTest.log_msg("%-6s screen shaken %d times in %d shots" % [id, pulses, shots])
		if shots == 0 or hp0 - foe.hp <= 0.0 or (shots >= 2 and pulses > shots / 2):
			bad += 1
		r.enemies.erase(foe)
		foe.queue_free()
		await AutoTest.frames(2)
	AutoTest.log_msg("%s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)


## Traders / loot tables / recipes an item can come from.
func _sources(id: String) -> String:
	var out := []
	for g in Quests.STOCK:
		for s in Quests.STOCK[g]:
			if s[0] == id:
				out.append("%s@%d" % [g, s[1]])
	for k in Items.LOOT:
		for e in Items.LOOT[k]:
			if e[0] == id:
				out.append(k)
	for rc in Base.RECIPES:
		if rc.out[0] == id:
			out.append("bench%d" % rc.lv)
	return " ".join(out)


func _lane(r: Raid, n: int) -> Vector2i:
	for y in range(20, r.map.ch - 20):
		for x in range(20, r.map.cw - 20 - n):
			var ok := true
			for k in range(-2, n):
				for dy in [-1, 0, 1]:
					if r.map.is_solid(Vector2i(x + k, y + dy)):
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(40, 40)


## Screenshot cropped around the player and enlarged 5x.
func _close(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var k := img.get_width() / 640.0
	var c: Vector2 = _scene_raid().view3d.screen_of(_scene_raid().player.global_position) * k
	var rc := Rect2i(int(c.x - 34 * k), int(c.y - 44 * k), int(68 * k), int(56 * k)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var cut := img.get_region(rc)
	cut.resize(int(cut.get_width() * 5.0 / k), int(cut.get_height() * 5.0 / k), Image.INTERPOLATE_NEAREST)
	cut.save_png(ProjectSettings.globalize_path("%s/guns_zoom_%s.png" % [AutoTest.shot_dir, label]))
