extends Node

func run() -> void:
	var bad := 0
	for key in Sfx.FIELD:
		var sound := Sfx.stream(key) as AudioStreamOggVorbis
		if not sound or not sound.loop or sound.get_length() < 11.0:
			bad += 1
	Game.raid_region = "forest"
	Game.raid_tod = "morning"
	Game.raid_seed = 6192
	Game.raid_rain = true
	var r := Raid.new()
	add_child(r)
	await AutoTest.frames(5)
	if not r.rain_snd or r.rain_snd.stream != Sfx.stream("amb_rain"):
		bad += 1
	var water := r.map.terrain.find(MapData.T.WATER)
	AutoTest.log_msg("water samples %d" % r.map.terrain.count(MapData.T.WATER))
	if water >= 0:
		var w := r.map.cw * 2
		r.player.global_position = Vector2(water % w, water / w) * MapData.TCELL
		r._update_water_audio()
		if not r.shore_snd or not r.shore_snd.playing:
			bad += 1
	else:
		bad += 1
	Sfx.ambience("amb_night")
	await AutoTest.seconds(3.2)       # the ambience cross-fade lasts 2.5 s of wall time, not frames
	if Sfx._amb.stream != Sfx.stream("amb_night") or Sfx._previous.playing:
		bad += 1
	Sfx.set_indoors(1.0)
	if absf(Sfx._amb.volume_db + 20.0) > 0.1:
		bad += 1
	AutoTest.log_msg("field audio PASS" if not bad else "field audio FAIL %d" % bad)
	AutoTest.finish(0 if not bad else 1)
