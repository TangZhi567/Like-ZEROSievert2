extends Node


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(5)
	var r := _scene_raid()
	r.player.test_aim = r.player.global_position + Vector2(80, 30)
	await AutoTest.seconds(0.5)
	await AutoTest.shot("a_normal")
	r.fog_enabled = false
	await AutoTest.seconds(0.2)
	await AutoTest.shot("b_nofog")
	for lp in r.view3d.light_pairs:
		AutoTest.log_msg("light %s par=%s en=%s e=%.2f pos=%s" % [lp[0].name, lp[0].get_parent().name, str(lp[0].enabled), lp[0].energy, str(lp[1].position)])
	r.view3d.sun.visible = false
	await AutoTest.seconds(0.2)
	await AutoTest.shot("c_nosun")
	AutoTest.finish(0)
