extends Node
## Generates many maps and reports loot value / enemy stats (no rendering needed).


func run() -> void:
	await AutoTest.frames(2)
	var n := 25
	var tot_val := 0.0
	var tot_items := 0
	var kinds := {}
	var enemies := {}
	var by_cont := {}
	var t0 := Time.get_ticks_msec()
	for s in n:
		var m := MapGen.new().generate(1000 + s * 7919)
		for p in m.pois:
			kinds[p.name] = kinds.get(p.name, 0) + 1
		for e in m.enemies:
			enemies[e.kind] = enemies.get(e.kind, 0) + 1
		for c in m.containers:
			var v := 0
			for l in c.loot:
				v += Items.get_def(l.id).price * l.n
				tot_items += 1
			tot_val += v
			var b: Array = by_cont.get(c.kind, [0, 0])
			b[0] += 1
			b[1] += v
			by_cont[c.kind] = b
	AutoTest.log_msg("gen ms/map=%.1f" % ((Time.get_ticks_msec() - t0) / float(n)))
	AutoTest.log_msg("avg container value/map=%d items/map=%.1f" % [int(tot_val / n), tot_items / float(n)])
	for k in by_cont:
		AutoTest.log_msg("  %s: %.1f per map, avg value %d" % [k, by_cont[k][0] / float(n), by_cont[k][1] / max(1, by_cont[k][0])])
	AutoTest.log_msg("pois=%s" % str(kinds))
	var en := {}
	for k in enemies:
		en[k] = snappedf(enemies[k] / float(n), 0.1)
	AutoTest.log_msg("enemies/map=%s" % str(en))
	AutoTest.finish(0)
