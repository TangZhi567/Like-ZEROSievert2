extends Node

func run() -> void:
	Game.new_game()
	var loot := {}
	for pool in Items.LOOT.values():
		for row in pool:
			loot[row[0]] = true
	var rows := []
	for id in Items.db:
		var d := Items.get_def(id)
		var it := Inventory.new_item(id)
		var jobs := []
		for q in Quests.MAIN + Quests.LIST:
			if q.get("item","") == id:
				jobs.append(q.name)
		var facilities := []
		for fac in Base.FAC.values():
			for lvl in fac.levels:
				if lvl.mats.any(func(x): return x[0] == id) and not fac.name in facilities:
					facilities.append(fac.name)
		rows.append([id,d.name,d.type,d.price,TraderUI.sell_price(it),loot.has(id),jobs,facilities,Contracts.BRINGS.any(func(x):return x[0]==id),Base.RECIPES.any(func(recipe):return recipe.mats.any(func(x):return x[0]==id))])
	# The regression runner uses an isolated project copy and passes a shared absolute
	# output directory through --shots.  Writing to a hard-coded res:// directory
	# fails in that copy because test_shots is intentionally not mirrored there.
	var out_path := ProjectSettings.globalize_path(AutoTest.shot_dir + "/items_report.json")
	var file := FileAccess.open(out_path,FileAccess.WRITE)
	if file == null:
		push_error("could not write item catalog: " + out_path)
		AutoTest.finish(2)
		return
	file.store_string(JSON.stringify(rows))
	file.close()
	AutoTest.log_msg("total %d random loot %d" % [rows.size(),loot.size()])
	AutoTest.finish()
