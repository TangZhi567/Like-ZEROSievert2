extends Node
## Verifies the camp-to-outskirts route without touching the deployment route.


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.seconds(0.8)
	var camp := _raid()
	var entries: Array = camp.interacts.filter(func(it): return it.get("kind", "") == "deploy")
	var entry_ok: bool = not entries.is_empty()
	if entry_ok:
		camp.player.global_position = entries[0].pos
		camp.try_interact()
		entry_ok = camp.hud.inv_ui != null and camp.hud.inv_ui.title == "营地大门"
		if entry_ok:
			camp.hud.inv_ui.choose(1)
	await AutoTest.seconds(1.2)
	var outer := _raid()
	var entered: bool = outer != null and outer.is_outskirts()
	var return_ok: bool = entered and outer.interacts.any(func(it): return it.get("kind", "") == "return_camp")
	await AutoTest.shot("outskirts")
	AutoTest.log_msg("camp_entry=%s entered=%s return_marker=%s" % [entry_ok, entered, return_ok])
	AutoTest.finish(0 if entry_ok and entered and return_ok else 1)
