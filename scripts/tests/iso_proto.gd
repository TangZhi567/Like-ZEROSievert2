extends Node
## Screenshots of the isometric 3D visual prototype for each time of day.


func run() -> void:
	for tod in ["dusk", "morning", "night"]:
		Game.set_meta("iso_tod", tod)
		Main.next = "iso"
		Game.change_scene("res://scenes/main.tscn")
		await AutoTest.seconds(1.0)
		await AutoTest.shot(tod)
	AutoTest.log_msg("fps=%d" % Engine.get_frames_per_second())
	AutoTest.finish(0)
