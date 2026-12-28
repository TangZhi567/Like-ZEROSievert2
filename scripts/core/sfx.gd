extends Node
## Sound effect player with pooled AudioStreamPlayer2D / AudioStreamPlayer.

const HEAR := 1000.0         # px: farther sounds are not even started (a player's max_distance is 900)

# Recorded layers replace the procedural loops. Keep gen_sfx.py independent.
const FIELD := {
	"amb_forest": preload("res://assets/field/amb_forest.ogg"),
	"amb_night": preload("res://assets/field/amb_night.ogg"),
	"amb_rain": preload("res://assets/field/amb_rain.ogg"),
	"amb_town": preload("res://assets/field/amb_town.ogg"),
	"drift": preload("res://assets/field/drift.ogg"),
	"fire_loop": preload("res://assets/field/fire_loop.ogg"),
	"shore": preload("res://assets/field/shore.ogg"),
}

# Unmodified recordings, mixed at playback (credits in tools/pack/licenses.gd).
const CONTACT := {
	"step_grass": [
		preload("res://assets/steps/default_grass_footstep.1.ogg"),
		preload("res://assets/steps/default_grass_footstep.2.ogg"),
		preload("res://assets/steps/default_grass_footstep.3.ogg"),
	],
	"step_dirt": [
		preload("res://assets/steps/default_dirt_footstep.1.ogg"),
		preload("res://assets/steps/default_dirt_footstep.2.ogg"),
	],
	"step_wood": [
		preload("res://assets/steps/default_wood_footstep.1.ogg"),
		preload("res://assets/steps/default_wood_footstep.2.ogg"),
	],
	"step_hard": [
		preload("res://assets/steps/default_hard_footstep.1.ogg"),
		preload("res://assets/steps/default_hard_footstep.2.ogg"),
	],
	"step_snow": [
		preload("res://assets/steps/default_snow_footstep.1.ogg"),
		preload("res://assets/steps/default_snow_footstep.2.ogg"),
	],
	"step_gravel": [
		preload("res://assets/steps/default_gravel_footstep.1.ogg"),
		preload("res://assets/steps/default_gravel_footstep.2.ogg"),
	],
	"step_metal": [
		preload("res://assets/steps/default_metal_footstep.1.ogg"),
		preload("res://assets/steps/default_metal_footstep.2.ogg"),
	],
	"step_water": [
		preload("res://assets/steps/default_water_footstep.1.ogg"),
		preload("res://assets/steps/default_water_footstep.2.ogg"),
		preload("res://assets/steps/default_water_footstep.3.ogg"),
	],
}
const CONTACT_GAIN := {"step_grass": 9.0, "step_dirt": 7.0, "step_hard": -2.0, "step_wood": 2.0, "step_water": -10.0}
const CONTACT_ALIAS := {"step_tile": "step_hard", "step_snow_soft": "step_snow", "step_snow_run": "step_snow", "step_wet": "step_dirt"}
var _last_contact := {}
var _contact_rng := RandomNumberGenerator.new()

var _cache := {}
var _variants := {}
var _coming: Array = []      # sounds that are being read in the background
var _pool: Array[AudioStreamPlayer2D] = []
var _ends := PackedFloat64Array()      # when each of the pool will be done
var _next := 0
var _ui_pool: Array[AudioStreamPlayer] = []
var _far_pool: Array[AudioStreamPlayer2D] = []
var _far_t := 0.0
var master_db := 0.0
# master volume (pause menu), kept in user://settings.cfg apart from the save game
const SETTINGS_PATH := "user://settings.cfg"
const VOLUMES := [0.0, 0.25, 0.5, 0.75, 1.0]
const VOL_NAMES := ["静音", "25%", "50%", "75%", "100%"]
var volume_i := 4
var world_reverb: AudioEffectReverb   # on the "World" bus: wet goes up while the player is indoors
var indoor_k := 0.0
var occluder: Node = null   # the running Raid: a wall between the player and a sound muffles it
var world_lp: AudioEffectLowPassFilter   # "World" bus: muffles the world when the player goes down
var _lp_tw: Tween
var _limiter: AudioEffectHardLimiter
var _last := {}              # name -> when it was last started: the same sound twice in one moment is not doubled
var _tail_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cf := ConfigFile.new()
	if not AutoTest.active and cf.load(SETTINGS_PATH) == OK:
		volume_i = clampi(int(cf.get_value("audio", "volume", 4)), 0, VOLUMES.size() - 1)
	_apply_volume()
	var bi := AudioServer.get_bus_index("World")
	if bi < 0:
		bi = AudioServer.bus_count
		AudioServer.add_bus(bi)
		AudioServer.set_bus_name(bi, "World")
		AudioServer.set_bus_send(bi, "Master")
		world_reverb = AudioEffectReverb.new()
		world_reverb.room_size = 0.3
		world_reverb.damping = 0.55
		world_reverb.predelay_msec = 14.0
		world_reverb.wet = 0.0
		world_reverb.dry = 1.0
		AudioServer.add_bus_effect(bi, world_reverb)
		world_lp = AudioEffectLowPassFilter.new()
		world_lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(bi, world_lp)
		AudioServer.set_bus_effect_enabled(bi, 1, false)
		# glue for firefights: many shots at once are pressed together a little instead of piling up
		var glue := AudioEffectCompressor.new()
		glue.threshold = -7.0
		glue.ratio = 2.0
		glue.attack_us = 8000.0        # the crack of a single shot goes through, only what piles up is held back
		glue.release_ms = 140.0
		AudioServer.add_bus_effect(bi, glue)      # index 2: 1 is the low-pass that is switched on and off
	if AudioServer.get_bus_index("Amb") < 0:
		# wind, rain, the room hum: they duck under gunfire (the compressor listens to the "World" bus) and come back after
		var ai := AudioServer.bus_count
		AudioServer.add_bus(ai)
		AudioServer.set_bus_name(ai, "Amb")
		AudioServer.set_bus_send(ai, "Master")
		var duck := AudioEffectCompressor.new()
		duck.threshold = -20.0
		duck.ratio = 3.0
		duck.attack_us = 15000.0
		duck.release_ms = 650.0
		duck.sidechain = &"World"
		AudioServer.add_bus_effect(ai, duck)
	# the last guard before the speakers: nothing goes over -1 dB however much is going on (it clipped before)
	_limiter = AudioEffectHardLimiter.new()
	_limiter.ceiling_db = -1.0
	_limiter.release = 0.12
	AudioServer.add_bus_effect(0, _limiter)
	if AudioServer.get_bus_index("Occluded") < 0:
		var oi := AudioServer.bus_count
		AudioServer.add_bus(oi)
		AudioServer.set_bus_name(oi, "Occluded")
		AudioServer.set_bus_send(oi, "World")
		var olp := AudioEffectLowPassFilter.new()
		olp.cutoff_hz = 1100.0
		AudioServer.add_bus_effect(oi, olp)
	for i in 32:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 900
		p.attenuation = 1.6
		p.bus = "World"
		add_child(p)
		_pool.append(p)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_ui_pool.append(p)
	for i in 6:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 4200
		p.attenuation = 0.5
		add_child(p)
		_far_pool.append(p)
	_ends.resize(_pool.size())
	# all sounds are read in the background while the title is up: reading one at its first use was a hitch of 10 ms
	for f in ResourceLoader.list_directory("res://assets/sfx/"):
		if f.ends_with(".wav") and not FIELD.has(f.get_basename()) and ResourceLoader.load_threaded_request("res://assets/sfx/" + f) == OK:
			_coming.append(f.get_basename())


func _process(_delta: float) -> void:
	for k in mini(4, _coming.size()):
		var nm: String = _coming.back()
		if ResourceLoader.load_threaded_get_status("res://assets/sfx/%s.wav" % nm) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_coming.pop_back()
		stream(nm)
	if _coming.is_empty():
		set_process(false)


## Distant gunfire etc.: long range, muffled, rate limited so a far firefight reads as a rumble.
func play_far(name_: String, pos: Vector2, vol_db := -8.0) -> void:
	var now := Game.ms() / 1000.0
	if now < _far_t:
		return
	_far_t = now + 0.07
	var s := _variant(name_)
	if s == null:
		return
	for p in _far_pool:
		if not p.playing:
			p.stream = s
			p.global_position = pos
			p.volume_db = vol_db + master_db
			p.pitch_scale = randf_range(0.92, 1.06)
			p.play()
			return


func stream(name_: String) -> AudioStream:
	if FIELD.has(name_):
		var recording: AudioStreamOggVorbis = FIELD[name_]
		recording.loop = true
		return recording
	if _cache.has(name_):
		return _cache[name_]
	var path := "res://assets/sfx/%s.wav" % name_
	var s: AudioStream = null
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		s = ResourceLoader.load_threaded_get(path)
	elif ResourceLoader.exists(path):
		s = load(path)
	_cache[name_] = s
	return s


## Picks a random variant name_ or name_1..name_N if they exist.
func _variant(name_: String) -> AudioStream:
	var key: String = CONTACT_ALIAS.get(name_, name_)
	if CONTACT.has(key):
		var clips: Array = CONTACT[key]
		var next := _contact_rng.randi_range(0, clips.size() - 1)
		if next == _last_contact.get(key, -1):
			next = (next + 1) % clips.size()
		_last_contact[key] = next
		return clips[next]
	if not _variants.has(name_):
		var arr := []
		var base := stream(name_)
		if base:
			arr.append(base)
		for i in range(1, 6):
			var s := stream("%s_%d" % [name_, i])
			if s:
				arr.append(s)
		_variants[name_] = arr
	var a: Array = _variants[name_]
	if a.is_empty():
		return null
	return a[randi() % a.size()]


## The gun's report rolling back from the trees and houses around, a moment after one of our own shots outdoors
## (indoors the room's reverb does this).
func tail(pos: Vector2) -> void:
	var now := Game.ms() / 1000.0
	if indoor_k > 0.5 or now < _tail_t:
		return
	_tail_t = now + 0.22
	get_tree().create_timer(randf_range(0.07, 0.13), false).timeout.connect(func():
		var s := _variant("shot_far")
		if s == null:
			return
		for p in _far_pool:
			if not p.playing:
				p.stream = s
				p.global_position = pos
				p.volume_db = -17.0 + master_db
				p.pitch_scale = randf_range(0.95, 1.08)
				p.play()
				return)


func play(name_: String, pos: Vector2, vol_db := 0.0, pitch_var := 0.08, pitch := 1.0) -> void:
	if occluder != null and is_instance_valid(occluder) and occluder.camera and pos.distance_squared_to(occluder.camera.global_position) > (HEAR * HEAR if vol_db > -5.0 else 520.0 * 520.0):
		return         # (the quiet ones, steps and impacts, do not carry that far)
	var s := _variant(name_)
	if s == null:
		return
	var now := Game.ms() / 1000.0
	# the same sound started twice within a frame or two (a pellet spread, a pack of hounds) would only get louder
	# and phase; the second one is skipped, a third within 40 ms is quieter
	var ago := now - float(_last.get(name_, -1.0))
	if ago < 0.012:
		return
	if ago < 0.04:
		vol_db -= 4.0
	_last[name_] = now
	# the next player that is done; if all are busy, the one that will be done first
	var n := _pool.size()
	var best := _next % n
	for i in n:
		var j := (_next + i) % n
		if _ends[j] <= now:
			best = j
			break
		if _ends[j] < _ends[best]:
			best = j
	_next = best + 1
	var pick := _pool[best]
	pick.stream = s
	pick.global_position = pos
	var occ := _occluded(pos)
	pick.bus = "Occluded" if occ else "World"
	vol_db += float(CONTACT_GAIN.get(CONTACT_ALIAS.get(name_, name_), 0.0))
	pick.volume_db = vol_db + master_db - (4.0 if occ else 0.0)
	pick.pitch_scale = pitch + randf_range(-pitch_var, pitch_var)
	_ends[best] = now + s.get_length() / pick.pitch_scale
	pick.play()


var _amb: AudioStreamPlayer
var _previous: AudioStreamPlayer
var _amb_rng := RandomNumberGenerator.new()


func ambience(name_: String, vol_db := -10.0) -> void:
	var s := stream(name_)
	if not s:
		return
	_amb_db = vol_db
	if _amb and _amb.playing and _amb.stream == s:
		set_indoors(indoor_k)
		return
	if _amb_tw:
		_amb_tw.kill()
	if _previous:
		_previous.stop()
		_previous.queue_free()
	_previous = _amb
	_amb = AudioStreamPlayer.new()
	_amb.bus = "Amb"
	_amb.stream = s
	_amb.volume_linear = 0.0
	add_child(_amb)
	_amb.play(_amb_rng.randf() * s.get_length())
	_amb_tw = create_tween().set_parallel()
	_amb_tw.tween_method(_fade_ambience, 0.0, 1.0, 2.5)
	if _previous:
		_amb_tw.tween_property(_previous, "volume_linear", 0.0, 2.5)
		_amb_tw.chain().tween_callback(_previous.stop)


func _fade_ambience(weight: float) -> void:
	_amb.volume_linear = db_to_linear(_amb_db - 10.0 * indoor_k) * weight


## 0 = outdoors, 1 = inside a building: shots and steps ring off the walls, the forest gets quieter.
func set_indoors(k: float) -> void:
	indoor_k = k
	if world_reverb:
		world_reverb.wet = 0.3 * k
		world_reverb.room_size = 0.25 + 0.2 * k
	if _amb and not (_amb_tw and _amb_tw.is_running()):
		_fade_ambience(1.0)


var _amb_db := -10.0
var _amb_tw: Tween
var _room: AudioStreamPlayer


## A second loop on top of the ambience, for one kind of room (the hum inside the institute). k = 0..1.
func room_tone(name_: String, k: float, vol_db := -13.0) -> void:
	if k <= 0.01:
		if _room:
			_room.stop()
		return
	if _room == null:
		_room = AudioStreamPlayer.new()
		_room.bus = "Amb"
		add_child(_room)
	if not _room.playing:
		var s := stream(name_)
		if s == null:
			return
		if s is AudioStreamWAV:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(s.get_length() * s.mix_rate)
		_room.stream = s
		_room.play()
	_room.volume_db = vol_db + linear_to_db(k)


## Drop the runtime buses on quit (their effects would otherwise be reported as leaked at exit).
func _exit_tree() -> void:
	if _lp_tw:
		_lp_tw.kill()
		_lp_tw = null
	if _amb_tw:
		_amb_tw.kill()
		_amb_tw = null
	for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, i) == _limiter:
			AudioServer.remove_bus_effect(0, i)
	_limiter = null
	for bn in ["Amb", "Occluded", "World"]:
		var bi := AudioServer.get_bus_index(bn)
		if bi >= 0:
			AudioServer.remove_bus(bi)
	world_reverb = null
	world_lp = null
	# a sound still playing at quit keeps its stream alive past the engine's leak check
	# ("N resources still in use at exit"): stop everything and drop the cached streams
	var all: Array = []
	all.append_array(_pool)
	all.append_array(_ui_pool)
	all.append_array(_far_pool)
	if _previous:
		all.append(_previous)
	if _amb:
		all.append(_amb)
	if _room:
		all.append(_room)
	for p in all:
		p.stop()
		p.stream = null
	for nm in _coming:
		stream(nm)           # still being read: waited for, or it counts as a leak
	_coming.clear()
	_cache.clear()
	_variants.clear()


func volume_name() -> String:
	return VOL_NAMES[volume_i]


## Pause menu: step the master volume (mute, 25 .. 100 %) and remember it.
func cycle_volume(direction := 1) -> String:
	volume_i = posmod(volume_i + direction, VOLUMES.size())
	_apply_volume()
	if not AutoTest.active:
		var cf := ConfigFile.new()
		cf.load(SETTINGS_PATH)
		cf.set_value("audio", "volume", volume_i)
		cf.save(SETTINGS_PATH)
	return volume_name()


func _apply_volume() -> void:
	var v: float = VOLUMES[volume_i]
	AudioServer.set_bus_mute(0, v <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))


## A wall (vision blocker: walls, boxcars) between the player and the sound - it plays muffled through
## the "Occluded" bus, so a fight behind a building sounds like it is behind a building.
func _occluded(pos: Vector2) -> bool:
	if occluder == null or not is_instance_valid(occluder):
		return false
	var pl: Node2D = occluder.get("player")
	if pl == null or not is_instance_valid(pl):
		return false
	var lp := pl.global_position + Vector2(0, -8)
	var sp := pos + Vector2(0, -8)
	var d := lp.distance_to(sp)
	if d < 24.0:
		return false
	return not occluder.line_of_sight(lp, sp + (lp - sp) / d * 4.0)


## The player went down: the world fades into a muffled rumble, one last heartbeat.
func on_death() -> void:
	ui("heartbeat", -1.0)
	if world_lp == null:
		return
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("World"), 1, true)
	world_lp.cutoff_hz = 9000.0
	if _lp_tw:
		_lp_tw.kill()
	_lp_tw = create_tween()
	_lp_tw.tween_property(world_lp, "cutoff_hz", 520.0, 1.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	if _amb:
		_amb.volume_db = _amb_db - 10.0


## A blast went off right next to us: the world goes dull and a whine rings in the ears, fading back
## over a few seconds (k 0..1 = how close).
func deafen(k: float) -> void:
	if world_lp == null:
		return
	var bi := AudioServer.get_bus_index("World")
	AudioServer.set_bus_effect_enabled(bi, 1, true)
	world_lp.cutoff_hz = lerpf(2600.0, 420.0, k)
	if _lp_tw:
		_lp_tw.kill()
	_lp_tw = create_tween()
	_lp_tw.tween_interval(0.4 + 0.8 * k)
	_lp_tw.tween_property(world_lp, "cutoff_hz", 20000.0, 1.6 + 2.2 * k).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
	_lp_tw.tween_callback(func(): AudioServer.set_bus_effect_enabled(bi, 1, false))
	ui("tinnitus", lerpf(-24.0, -11.0, k))


## Back to normal (leaving the raid scene).
func reset_world_fx() -> void:
	set_indoors(0.0)
	room_tone("", 0.0)
	if _lp_tw:
		_lp_tw.kill()
		_lp_tw = null
	if world_lp:
		world_lp.cutoff_hz = 20000.0
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("World"), 1, false)


func ui(name_: String, vol_db := 0.0) -> void:
	var s := _variant(name_)
	if s == null:
		return
	for p in _ui_pool:
		if not p.playing:
			p.stream = s
			p.volume_db = vol_db + master_db
			p.pitch_scale = 1.0
			p.play()
			return
