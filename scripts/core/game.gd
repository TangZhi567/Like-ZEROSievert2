extends Node
## Global state, input map, fonts, scene flow.

const VIEW := Vector2(640, 360)

var font: Font
var font_big: Font
var ui_scale := 3.0   ## screen px in a unit of the UI
var theme: Theme  ## assign to every UI root Control (theme doesn't cross CanvasLayer)
var rng := RandomNumberGenerator.new()


var _film := OS.has_feature("movie")
var _film_fps := 30.0 if "--film30" in OS.get_cmdline_user_args() else 60.0


## The clock for everything that blinks, sways or waits. While a film is recorded (30 or 60 fps) a frame takes much longer to make than it lasts in the film: there the frames are counted.
func ms() -> int:
	return int(Engine.get_process_frames() * 1000.0 / _film_fps) if _film else Time.get_ticks_msec()


# ---------------------------------------------------------------- persistent player state
var money := 0
var stash: Inventory
var pockets: Inventory
var bag: Inventory = null
## equipped items (item dicts or {}): w0 primary, w1 secondary, armor, bag
var gear := {"w0": {}, "w1": {}, "armor": {}, "bag": {}}
var food := 80.0
var water := 80.0
var rad := 0.0
var hp := 100.0
var raids := 0
var day := 1
var supply_entry := false  # One departure only. Never saved.
var solo_entry := false
var raid_seed := 0
var raid_region := "forest"   # where the next raid goes (Regions.LIST)
var flags := {}               # story state: town (tunnel open), power (town lights on), ending ("truth" / "silence") ...
var raid_tod := "dusk"   # morning / dusk / night
var raid_rain := false
var raid_fog := false     # fog weather: short sight for everyone, pale haze
const TOD_NAMES := {"morning": "清晨", "dusk": "黄昏", "night": "夜晚"}


func roll_weather() -> void:
	var r := randf()
	raid_tod = "morning" if r < 0.38 else ("dusk" if r < 0.72 else "night")
	raid_rain = randf() < 0.3
	raid_fog = not raid_rain and randf() < (0.35 if raid_tod == "morning" else 0.1)


func weather_text() -> String:
	return TOD_NAMES.get(raid_tod, "") + ((" · 雪" if raid_region != "forest" else " · 雨") if raid_rain else "") + (" · 雾" if raid_fog else "")
var last_result := {}  # summary of last raid for the hub screen
var quests: Array = []   # active quest dicts
var quests_done: Array = []
var contracts: Array = []      # the guard's notice board today (Contracts)
var contract_no := 0
var play_time := 0.0           # seconds in the camp and in raids
var playing := false           # counts play_time (Main: not behind the title menu)
signal quest_changed(id: String, ready: bool)
var rep := {"wardens": 0, "institute": 0}
## Camp NPC relationships are separate from faction reputation. Values survive raids and old saves.
var npc_relations := {}
var stats := {"kills": 0, "hounds": 0, "extracts": 0, "deaths": 0}
# progression
var level := 1
var xp := 0
var skill_points := 0
var skills := {}   # skill id -> rank (see Skills.TREE)
var base := {}       # camp facility id -> level (see Base.FAC)
var base_log: Array = []   # lines describing camp output since the player last saw it
var hints := {}      # one-time tips already shown {key: true}
var world := {}      # today's world state: {threat, events: [{kind, ...}]} (see World)
signal xp_gained(amount: int, reason: String)
signal leveled_up(new_level: int)

var sprite_meta := {}
var _tex_cache := {}
var _hitstop_t := 0.0
var _frame_stats: CanvasLayer
var mouse_mode_wanted := Input.MOUSE_MODE_VISIBLE

## Gameplay uses CONFINED_HIDDEN so the aiming pointer stays inside the window
## and can reach the screen edge (camera look-ahead) instead of leaving the game.
func set_mouse_mode(mode: int) -> void:
	mouse_mode_wanted = mode
	if not AutoTest.active:
		Input.mouse_mode = mode


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		# Clicking back into the window after alt-tabbing must lock the pointer again.
		if not AutoTest.active:
			Input.mouse_mode = mouse_mode_wanted

const Neighbors = preload("res://scripts/core/neighbors.gd")
const JOB_GAIN := 12
const JOB_FAILURE := -22
const JOB_CANCEL := -3
const NPCS := {
	"trader": {"name": "老葛", "faction": "wardens"},
	"scientist": {"name": "林博士", "faction": "institute"},
	"guard": {"name": "哨兵老周", "faction": "wardens"},
	"hunter": {"name": "阿岚", "faction": "wardens"},
	"mechanic": {"name": "老秦", "faction": "wardens"},
	"medic": {"name": "小满", "faction": "institute"},
}

const NPC_GIFTS := {
	"trader": "cigarettes",
	"scientist": "radio_parts",
	"guard": "water",
	"hunter": "canned_meat",
	"mechanic": "scrap",
	"medic": "medkit",
}


func _process(delta: float) -> void:
	if playing and not get_tree().paused:
		play_time += delta


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_setup_fonts()
	_load_video.call_deferred()   # after AutoTest has read the command line
	get_tree().root.size_changed.connect(_scale_ui)
	_scale_ui()
	var f := FileAccess.open("res://assets/sprites/meta.json", FileAccess.READ)
	if f:
		sprite_meta = JSON.parse_string(f.get_as_text())


# ------------------------------------------------------------------ fullscreen (F11 / pause menu)
const SETTINGS_PATH := "user://settings.cfg"   # shared with Sfx (master volume)
const FRAME_LIMITS := [60, 90, 100, 120, 144, 165, 200, 0]
const DEFAULT_FRAME_LIMIT := 100


func _scale_ui() -> void:
	var s := Vector2(get_tree().root.size) / VIEW
	ui_scale = maxf(0.5, minf(s.x, s.y))
	for n in get_tree().get_nodes_in_group("ui_stage"):
		if is_instance_valid(n) and n is Control:
			_place_stage(n)
			n.queue_redraw()
	for n in get_tree().get_nodes_in_group("ui_full"):
		if is_instance_valid(n) and n is Control:
			n.anchor_left = 0.0
			n.anchor_top = 0.0
			n.anchor_right = 0.0
			n.anchor_bottom = 0.0
			n.position = Vector2.ZERO
			n.size = view_size()
			n.queue_redraw()


## The logical size of the root viewport. With stretch aspect=expand one side
## stays at the 640x360 design size and the other grows with the window.
func view_size() -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return VIEW
	return vp.get_visible_rect().size


## Keeps a 640x360 self-drawn menu centered while the window is resized.
func stage(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 0.0
	c.anchor_bottom = 0.0
	c.size = VIEW
	if not c.is_in_group("ui_stage"):
		c.add_to_group("ui_stage")
	_place_stage(c)


func _place_stage(c: Control) -> void:
	c.size = VIEW
	c.position = ((view_size() - VIEW) * 0.5).floor()


## Full-viewport control (HUD, post rect, 3D overlay, loading screen).
func fit_full(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 0.0
	c.anchor_bottom = 0.0
	c.position = Vector2.ZERO
	c.size = view_size()
	if not c.is_in_group("ui_full"):
		c.add_to_group("ui_full")


## Whole viewport in the local coordinates of a staged 640x360 control.
func screen_rect(c: Control) -> Rect2:
	return Rect2(-c.position, view_size())


func _load_video() -> void:
	var q := 2
	var force_stats := "--frame-stats" in OS.get_cmdline_user_args()
	var cf := ConfigFile.new()
	if not AutoTest.active:
		cf.load(SETTINGS_PATH)
	fine_shadows = bool(cf.get_value("video", "fine_shadows", false))
	# Pace rendering only. Respect explicit benchmark limits, fixed-rate
	# recording and headless runs. Physics remains at 60 ticks per second.
	# Godot consumes --max-fps before the project's command line is read.
	if not _film and DisplayServer.get_name() != "headless" and Engine.max_fps == 0:
		var limit := int(cf.get_value("video", "max_fps", DEFAULT_FRAME_LIMIT))
		Engine.max_fps = limit if limit in FRAME_LIMITS else DEFAULT_FRAME_LIMIT
	if AutoTest.active:      # tests never touch the real window mode
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--quality="):
				q = int(a.get_slice("=", 1))
		set_quality(q, false)
		set_frame_stats(force_stats, false)
		return
	if bool(cf.get_value("video", "fullscreen", false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	shake_i = clampi(int(cf.get_value("video", "shake", 2)), 0, SHAKES.size() - 1)
	if RenderingServer.get_video_adapter_type() in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU]:
		q = 0               # graphics built into the processor cannot do more; whoever wants it can still choose it
	set_quality(int(cf.get_value("video", "quality", q)), false)
	set_frame_stats(force_stats or bool(cf.get_value("video", "show_fps", false)), false)


# ------------------------------------------------------------------ picture quality (title, pause menu)
## scale: resolution of the 3D picture (the interface is always sharp); sun, lamp: softness of shadows; *_map: their size.
const QUALITY: Array[Dictionary] = [
	{"name": "低", "scale": 0.5, "msaa": Viewport.MSAA_DISABLED, "sun": 0, "lamp": 0, "sun_map": 2048, "lamp_map": 1024},
	{"name": "中", "scale": 0.77, "msaa": Viewport.MSAA_DISABLED, "sun": 2, "lamp": 1, "sun_map": 2048, "lamp_map": 2048},
	{"name": "高", "scale": 1.0, "msaa": Viewport.MSAA_4X, "sun": 4, "lamp": 2, "sun_map": 4096, "lamp_map": 4096},
]
signal quality_changed
var quality := 2
var fine_shadows := false


## Keep native resolution, geometry, lighting and shadow map sizes at High.
## Only the two sampling costs change. Never reallocate them during a fight.
func _apply_sampling() -> void:
	var preset := QUALITY[quality]
	var smooth := quality == 2 and not fine_shadows
	# MSAA 2X breaks the normal/roughness buffer sampled by shaders/hd/post.gdshader
	# (black dashed bars across dark surfaces), so smooth mode relies on FXAA only.
	get_tree().root.msaa_3d = Viewport.MSAA_DISABLED if smooth else preset.msaa
	RenderingServer.directional_soft_shadow_filter_set_quality(2 if smooth else preset.sun)


func toggle_high_detail() -> void:
	fine_shadows = not fine_shadows
	if quality == 2:
		_apply_sampling()
	_save_frame_preference("fine_shadows", fine_shadows)


func quality_name() -> String:
	return QUALITY[quality].name


func cycle_quality() -> void:
	set_quality(posmod(quality - 1, QUALITY.size()))


func set_quality(q: int, keep := true) -> void:
	quality = clampi(q, 0, 2)
	var d := QUALITY[quality]
	var vp := get_tree().root
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if d.scale == 1.0 else Viewport.SCALING_3D_MODE_FSR
	vp.scaling_3d_scale = d.scale
	_apply_sampling()
	vp.positional_shadow_atlas_size = d.lamp_map
	RenderingServer.directional_shadow_atlas_set_size(d.sun_map, true)
	RenderingServer.positional_soft_shadow_filter_set_quality(d.lamp)
	quality_changed.emit()
	if keep and not AutoTest.active:
		var cf := ConfigFile.new()
		cf.load(SETTINGS_PATH)
		cf.set_value("video", "quality", quality)
		cf.save(SETTINGS_PATH)


# ------------------------------------------------------------------ camera shake (pause menu)
const SHAKES := [0.0, 0.5, 1.0]
const SHAKE_NAMES := ["关", "弱", "正常"]
var shake_i := 2


func shake_k() -> float:
	return SHAKES[shake_i]


func shake_name() -> String:
	return SHAKE_NAMES[shake_i]


func cycle_shake(direction := 1) -> void:
	shake_i = posmod(shake_i + direction, SHAKES.size())
	if not AutoTest.active:
		var cf := ConfigFile.new()
		cf.load(SETTINGS_PATH)
		cf.set_value("video", "shake", shake_i)
		cf.save(SETTINGS_PATH)


func _unhandled_input(ev: InputEvent) -> void:
	if entering:
		return
	if ev.is_action_pressed("fullscreen"):
		toggle_fullscreen()
	elif ev.is_action_pressed("debug"):
		set_frame_stats(not frame_stats_enabled())


func frame_stats_enabled() -> bool:
	return _frame_stats != null


func frame_limit_name() -> String:
	return "%d FPS" % Engine.max_fps if Engine.max_fps > 0 else "不限"


func cycle_frame_limit(direction: int) -> void:
	var i := FRAME_LIMITS.find(Engine.max_fps)
	if i < 0:
		i = FRAME_LIMITS.find(DEFAULT_FRAME_LIMIT)
	Engine.max_fps = FRAME_LIMITS[posmod(i + direction, FRAME_LIMITS.size())]
	_save_frame_preference("max_fps", Engine.max_fps)


func _save_frame_preference(key: String, value: Variant) -> void:
	var path := AutoTest.shot_dir.path_join("fps_test.cfg") if AutoTest.active else SETTINGS_PATH
	var cf := ConfigFile.new()
	cf.load(path)
	cf.set_value("video", key, value)
	if cf.save(path) != OK:
		push_warning("Cannot save frame display preference")


func set_frame_stats(on: bool, keep := true) -> void:
	if on == frame_stats_enabled():
		return
	if not on:
		_frame_stats.queue_free()
		_frame_stats = null
	else:
		_frame_stats = preload("res://scripts/ui/frame_stats.gd").new()
		add_child(_frame_stats)
	if keep:
		_save_frame_preference("show_fps", on)


func is_fullscreen() -> bool:
	var wm := DisplayServer.window_get_mode()
	return wm == DisplayServer.WINDOW_MODE_FULLSCREEN or wm == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func toggle_fullscreen() -> void:
	if AutoTest.active:
		return
	var on := not is_fullscreen()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	Input.mouse_mode = mouse_mode_wanted
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("video", "fullscreen", on)
	cf.save(SETTINGS_PATH)


## brief time freeze for impact feel (real-time seconds)
func hitstop(dur: float, scale := 0.05) -> void:
	if AutoTest.active:
		return
	Engine.time_scale = scale
	_hitstop_t += 1
	var token := _hitstop_t
	get_tree().create_timer(dur, true, false, true).timeout.connect(func():
		if token == _hitstop_t:
			Engine.time_scale = 1.0)


func tex(name_: String) -> Texture2D:
	if _tex_cache.has(name_):
		return _tex_cache[name_]
	var t: Texture2D = load("res://assets/sprites/%s.png" % name_)
	_tex_cache[name_] = t
	return t


func meta(name_: String) -> Dictionary:
	return sprite_meta.get(name_, {})


func mv(name_: String, key: String, def := Vector2.ZERO) -> Vector2:
	var m: Dictionary = sprite_meta.get(name_, {})
	if not m.has(key):
		return def
	var a: Array = m[key]
	return Vector2(a[0], a[1])


## Smooth text at the resolution of the window (the UI is laid out on 640 x 360 and scaled up as vectors).
func _setup_fonts() -> void:
	font = _ui_font("res://assets/fonts/NotoSansSC-Regular.otf")
	font_big = _ui_font("res://assets/fonts/NotoSansSC-Bold.otf")
	ThemeDB.fallback_font = font
	ThemeDB.fallback_font_size = Kit.M
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = Kit.M
	get_tree().root.theme = theme


func _ui_font(path: String) -> FontFile:
	var ff: FontFile
	if ResourceLoader.exists(path):
		ff = load(path) as FontFile
	else:
		# Source tests may run before the editor imports the fonts.
		ff = FontFile.new()
		if ff.load_dynamic_font(path) != OK:
			push_error("Cannot load bundled font: " + path)
	ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	ff.hinting = TextServer.HINTING_LIGHT
	ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	ff.disable_embedded_bitmaps = true
	return ff


func _key(action: String, keys: Array, mouse: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	InputMap.action_erase_events(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in mouse:
		var m := InputEventMouseButton.new()
		m.button_index = b
		InputMap.action_add_event(action, m)


func _setup_input() -> void:
	_key("move_up", [KEY_W])
	_key("move_down", [KEY_S])
	_key("move_left", [KEY_A])
	_key("move_right", [KEY_D])
	_key("cam_left", [KEY_Z])
	_key("cam_right", [KEY_C])
	_key("sprint", [KEY_SHIFT])
	_key("walk", [KEY_CTRL])
	_key("fire", [], [MOUSE_BUTTON_LEFT])
	_key("aim", [], [MOUSE_BUTTON_RIGHT])
	_key("reload", [KEY_R])
	_key("interact", [KEY_E])
	_key("ride", [KEY_Q])
	_key("inventory", [KEY_TAB, KEY_I])
	_key("fire_mode", [KEY_B])
	_key("throw", [KEY_G])
	_key("distract", [KEY_T])
	_key("melee", [KEY_V])
	_key("torch", [KEY_F])
	_key("fullscreen", [KEY_F11])
	_key("weapon_1", [KEY_1])
	_key("weapon_2", [KEY_2])
	_key("quick_1", [KEY_3])
	_key("quick_2", [KEY_4])
	_key("quick_3", [KEY_5])
	_key("quick_4", [KEY_6])
	_key("pause", [KEY_ESCAPE])
	_key("map", [KEY_M])
	_key("skills", [KEY_K])
	_key("journal", [KEY_J])
	_key("debug", [KEY_F3])


func new_game() -> void:
	solo_entry = false
	rep = {"wardens": 0, "institute": 0}
	last_result = {}
	supply_entry = false
	raid_seed = 0
	raid_tod = "dusk"
	raid_rain = false
	raid_fog = false
	hints = {"beginner": true}
	money = 18000
	stash = Inventory.new(10, 14, "仓库")
	pockets = Inventory.new(5, 2, "口袋")
	gear = {"w0": Inventory.new_item("kr7", 1, {"ammo": 30}), "w1": Inventory.new_item("pm9", 1, {"ammo": 8}),
		"armor": {}, "bag": {}}
	equip_bag(Inventory.new_item("bag_small"))
	food = 80.0
	water = 80.0
	rad = 0.0
	hp = 100.0
	raids = 0
	day = 1
	pockets.add("a_762x39", 60)
	pockets.add("bandage", 2)
	bag.add("a_9x18", 24)
	bag.add("water", 1)
	bag.add("crackers", 2)
	stash.add("a_762x39", 120)
	stash.add("medkit", 1)
	stash.add("bandage", 4)
	stash.add("toz12", 1)
	# A real melee fallback is available from the first deployment. It stays in the
	# stash until the player equips it, so the default firearm loadout is unchanged.
	stash.add("knife", 1)
	stash.add("a_12ga", 20)
	stash.add("canned_meat", 2)
	quests = []
	quests_done = []
	contracts = []
	contract_no = 0
	play_time = 0.0
	stats = {"kills": 0, "hounds": 0, "extracts": 0, "deaths": 0, "contracts": 0}
	level = 1
	xp = 0
	skill_points = 1
	skills = {}
	base = {}
	base_log = []
	world = {}
	flags = {}
	npc_relations = {}
	for id in NPCS:
		npc_relations[id] = {"affinity": 0, "talk_day": 0, "gift_day": 0}
	raid_region = "forest"
	stash.add("scrap", 4)
	stash.add("cloth", 3)
	World.roll(self)
	Contracts.roll(self)


func carried_invs() -> Array:
	var a := [pockets]
	if bag:
		a.append(bag)
	return a


func npc_affinity(id: String) -> int:
	return int(npc_relations.get(id, {}).get("affinity", 0))


func npc_name(id: String) -> String:
	return str(NPCS.get(id, {}).get("name", id))


func npc_tier(id: String, change := 0) -> int:
	return clampi((npc_affinity(id) + change) / 25, 0, 4)


func npc_raise_affinity(id: String, amount: int) -> void:
	if not NPCS.has(id) or amount == 0:
		return
	var r: Dictionary = npc_relations.get(id, {"affinity": 0, "talk_day": 0, "gift_day": 0})
	r["affinity"] = clampi(int(r.get("affinity", 0)) + amount, -50, 100)
	npc_relations[id] = r


func _remember_job(q: Dictionary, event: String, change: int) -> void:
	if q.is_empty() or not NPCS.has(q.giver):
		return
	npc_raise_affinity(q.giver, change)
	npc_relations[q.giver].merge({"event": event, "job": q.name, "when": day}, true)


func npc_gift_item(id: String) -> String:
	return str(NPC_GIFTS.get(id, ""))


func npc_greeting(id: String) -> String:
	if not NPCS.has(id):
		return ""
	var special := npc_talk(id)
	return Neighbors.greeting(id, npc_affinity(id), day, npc_relations[id], special)


func npc_talk(id: String) -> bool:
	if not Neighbors.occasion(id, day):
		return false
	var r: Dictionary = npc_relations.get(id, {"affinity": 0, "talk_day": 0, "gift_day": 0})
	if int(r.get("talk_day", 0)) == day:
		return false
	r["talk_day"] = day
	npc_relations[id] = r
	npc_raise_affinity(id, 4)
	save_game()
	return true


func npc_gift(id: String, item_id := "") -> bool:
	if not NPCS.has(id):
		return false
	var wanted := npc_gift_item(id)
	if item_id == "":
		item_id = wanted
	if item_id != wanted or count_owned(item_id) <= 0:
		return false
	var r: Dictionary = npc_relations.get(id, {"affinity": 0, "talk_day": 0, "gift_day": 0})
	if int(r.get("gift_day", 0)) == day:
		return false
	var taken := stash.take(item_id, 1)
	if taken == 0:
		for inv in carried_invs():
			taken = inv.take(item_id, 1)
			if taken > 0:
				break
	if taken == 0:
		return false
	r["gift_day"] = day
	npc_relations[id] = r
	npc_raise_affinity(id, 5)
	save_game()
	return true


func npc_bonus_item(id: String, change := 0) -> Array:
	var tier := npc_tier(id, change)
	if tier < 1:
		return []
	if id == "hunter":
		return [["bandage", 1 if tier < 3 else 2]]
	if id == "mechanic":
		return [["scrap", 2 if tier < 3 else 4]]
	if id == "medic":
		return [["medkit", 1]]
	return [["a_762x39", 20]] if tier >= 2 else [["bandage", 1]]


func npc_request(id: String, kind: String) -> bool:
	if kind not in ["support", "drop"] or flags.has("npc_%s_next" % kind):
		return false
	if npc_affinity(id) < (50 if kind == "support" else 75):
		return false
	flags["npc_%s_next" % kind] = id
	save_game()
	return true


func npc_special_reward(id: String) -> String:
	return {"hunter": "db12", "mechanic": "bag_large", "medic": "vest_heavy", "trader": "kr5", "scientist": "vk9", "guard": "vest_light"}.get(id, "")


func claim_npc_reward(id: String) -> bool:
	if npc_affinity(id) < 100 or flags.get("npc_reward_" + id, false):
		return false
	var item := npc_special_reward(id)
	if item == "":
		return false
	var staged := Inventory.from_dict(stash.to_dict())
	if staged.add(item, 1) > 0:
		return false
	stash.items = staged.items
	flags["npc_reward_" + id] = true
	npc_relations[id]["affinity"] = 100
	stash.changed.emit()
	save_game()
	return true


## Equip a bag item; returns previously equipped bag item (with its contents stored in data.inv).
func equip_bag(it: Dictionary) -> Dictionary:
	var old := unequip_bag()
	if it.is_empty():
		return old
	gear.bag = it
	var g: Array = Items.get_def(it.id).get("grid", [4, 4])
	if it.data.has("inv"):
		bag = Inventory.from_dict(it.data.inv)
		it.data.erase("inv")
	else:
		bag = Inventory.new(int(g[0]), int(g[1]), Items.name_of(it.id))
	return old


func unequip_bag() -> Dictionary:
	var old: Dictionary = gear.bag
	if not old.is_empty() and bag:
		old.data["inv"] = bag.to_dict()
	gear.bag = {}
	bag = null
	return old


func gear_weapon_id(i: int) -> String:
	var it: Dictionary = gear["w%d" % i]
	return it.get("id", "")


func gear_weight() -> float:
	var w := 0.0
	for k in gear:
		var it: Dictionary = gear[k]
		if not it.is_empty():
			w += Items.get_def(it.id).get("weight", 0.0) + Gunsmith.mods_weight(it)
	return w


# Permanent service awards are redeemed separately from emergency supplies.
# Flags also let established saves redeem a rank they have already earned.
func service_award() -> Dictionary:
	for entry in [["vest_light", 2], ["kr7", 5]]:
		var id: String = entry[0]
		if not flags.get("issued_" + id, false):
			return {"id": id, "need": entry[1], "ready": rep.wardens >= 30 and Raid.Fieldwork.points("forest") >= entry[1]}
	return {}


func claim_service_award(id: String) -> bool:
	var award := service_award()
	if not award.get("ready", false) or award.id != id:
		return false
	var staged := Inventory.from_dict(stash.to_dict())
	if staged.add(id, 1) != 0 or (id == "kr7" and staged.add("a_762x39", 60) != 0):
		return false
	stash.items = staged.items
	flags["issued_" + id] = true
	stash.changed.emit()
	save_game()
	return true


## Derive entitlement from saved quest progress, including older campaigns.
func post_supply() -> Dictionary:
	var q := quest_entry("m_badger")
	var cleared := 2 if "m_badger" in quests_done or int(q.get("part",0)) > 0 else mini(2, int(q.get("n",0)))
	var stage := int(flags.get("post_supplied",0)) + 1
	if stage > cleared:
		return {}
	var pack := [["medkit",1],["scrap",2],["cloth",2]] if stage == 1 else [["vest_light",1],["bandage",2],["a_9x18",60]]
	pack.append(["water",1])
	pack.append(["crackers",1])
	if Base.level("workbench") >= 1:
		pack.append(["scrap",1])
		pack.append(["cloth",1])
	if Base.level("medbay") >= 1:
		pack.append(["medkit",1])
	return {"stage":stage,"pack":pack}


func claim_post_supply(stage: int) -> bool:
	var offer := post_supply()
	if offer.is_empty() or offer.stage != stage:
		return false
	var staged := Inventory.from_dict(stash.to_dict())
	for item in offer.pack:
		if staged.add(item[0],item[1]) != 0:
			return false
	stash.items = staged.items
	flags["post_supplied"] = stage
	stash.changed.emit()
	save_game()
	return true


func can_claim_relief() -> bool:
	if int(stats.get("deaths", 0)) <= int(flags.get("relief_death", 0)):
		return false
	# The shop sells an empty pistol and ammunition in whole boxes.
	var minimum := TraderUI.buy_price("pm9")
	if count_owned("a_9x18") == 0:
		minimum += TraderUI.buy_price("a_9x18")
	if money >= minimum or (not gear.w0.is_empty() and not gear.w1.is_empty()):
		return false
	for it in [gear.w0, gear.w1]:
		if not it.is_empty() and Items.is_firearm(it.id):
			return false
	for inv in carried_invs() + [stash]:
		for it in inv.items:
			if Items.is_firearm(it.id):
				return false
	return true


# The wardens lend a worn vest only to returning scouts stuck on a story step.
func worn_vest_available() -> bool:
	if rep.wardens < 30 or Raid.Fieldwork.points("forest") < 5 or not gear.armor.is_empty():
		return false
	var active := Story.active()
	if active.is_empty() or route_retries(Quests.region_of(active)) < 2:
		return false
	for inv in carried_invs() + [stash]:
		for it in inv.items:
			if Items.get_def(it.id).get("type") == "armor" and it.data.get("durability", 0) > 0:
				return false
	return can_claim_relief()


func rifle_relief() -> bool:
	return "m_card" in quests_done and rep.wardens >= 60 and route_retries("institute") >= (1 if rep.wardens >= 90 else 2)


func claim_relief() -> bool:
	if not can_claim_relief():
		return false
	var pack := Inventory.from_dict(pockets.to_dict())
	var rifle := rifle_relief()
	var reserve := "a_762x39" if rifle else "a_9x18"
	for item in [[reserve, 60], ["bandage", 1], ["water", 1], ["crackers", 1]]:
		if pack.add(item[0], item[1]) > 0:
			return false
	# A single treatment for a destitute loadout. Never displace the basic kit.
	if count_owned("medkit") == 0:
		pack.add("medkit", 1, {"uses": 1, "relief": true})
	# Longer urban deployments can empty the first box before the objective.
	if "m_badger" in quests_done and rep.wardens >= 45 and stash.count(reserve) < 60 and pack.count(reserve) < 120:
		pack.add(reserve, 120 - pack.count(reserve))
	if rifle and gear.armor.is_empty() and not stash.items.any(func(it): return Items.get_def(it.id).type == "armor" and it.data.get("durability",0) > 0):
		gear.armor = Inventory.new_item("vest_heavy", 1, {"durability":45.0, "relief":true})
	elif worn_vest_available():
		gear.armor = Inventory.new_item("vest_light", 1, {"durability":20.0, "relief":true})
	pockets = pack
	var slot := "w0" if gear.w0.is_empty() else "w1"
	gear[slot] = Inventory.new_item("kr7" if rifle else "bk41", 1, {"ammo": 30 if rifle else 35, "relief": true})
	flags["relief_death"] = int(stats.deaths)
	save_game()
	return true


func lose_carried() -> void:
	gear = {"w0": {}, "w1": {}, "armor": {}, "bag": {}}
	bag = null
	pockets = Inventory.new(5, 2, "口袋")


## Radiation above 50 eats into max hp (down to half at 200).
func rad_hp_cap() -> float:
	return Skills.max_hp() * clamp(1.0 - max(0.0, rad - 50.0) / 300.0, 0.5, 1.0)


## Apply a consumable's effects. target: Player (in raid) or null (hub).
func apply_consumable(it: Dictionary, inv: Inventory, target: Node) -> void:
	var d := Items.get_def(it.id)
	var heal: float = d.get("heal", 0)
	if target:
		heal *= Skills.heal_mul()
		target.hp = min(target.max_hp, target.hp + heal)
		if "bleed" in d.get("cures", []):
			target.bleed = 0.0
		if "fracture" in d.get("cures", []):
			target.fracture = false
	else:
		hp = min(Skills.max_hp(), hp + heal * Skills.heal_mul())
	food = clamp(food + d.get("food", 0), 0.0, 100.0)
	water = clamp(water + d.get("water", 0), 0.0, 100.0)
	rad = max(0.0, rad + d.get("rad", 0))
	if it.data.has("uses"):
		it.data.uses -= 1
		if it.data.uses > 0:
			inv.changed.emit()
			return
	it.n -= 1
	if it.n <= 0:
		inv.remove(it)
	else:
		inv.changed.emit()


# ---------------------------------------------------------------- quests
## Something happened that quests may be waiting for: kill (enemy kind), do (device), visit (place), haul (money brought
## out), night (came back in the dark).
func quest_event(kind: String, what: String, n := 1) -> void:
	for q in quests:
		var d := Quests.get_def(q.id)
		if d.is_empty() or d.type != kind or q.progress >= d.count or int(q.get("part", 0)) != Quests.core(d):
			continue
		match kind:
			"kill":
				if not what in d.targets:
					continue
				q.progress += 1
			"do", "visit":
				if d.what != what:
					continue
				q.progress += 1
			"haul":
				if n < int(d.count):
					continue
				q.progress = int(d.count)
			_:
				q.progress += 1
		if q.progress >= d.count and d.has("post"):
			next_part(q.id)
		else:
			quest_changed.emit(q.id, q.progress >= d.count)


func quest_entry(id: String) -> Dictionary:
	for q in quests:
		if q.id == id:
			return q
	return {}


## Which part of a quest the player is at (Quests.parts: it has all been done).
func quest_part(id: String) -> int:
	return int(quest_entry(id).get("part", 0))


## On to the next part of a quest.
func next_part(id: String) -> void:
	var q := quest_entry(id)
	if q.is_empty():
		return
	var d := Quests.get_def(id)
	q["part"] = int(q.get("part", 0)) + 1
	if q.get("again", false) and int(q.part) == Quests.core(d) + 1:      # he had only lost what he was sent for
		q["part"] = Quests.parts(d)
	q.erase("n")
	q.erase("seen")
	quest_changed.emit(id, quest_ready(id))


## One of the places of the running part is done. True: that was the last one, the next part begins.
func part_step(id: String, spot: String) -> bool:
	var q := quest_entry(id)
	var p := Quests.part(Quests.get_def(id), int(q.get("part", 0)))
	if q.is_empty() or p.is_empty():
		return false
	q["n"] = int(q.get("n", 0)) + 1
	q["seen"] = (q.get("seen", []) as Array) + [spot]
	if int(q.n) < int(p.get("n", 1)):
		quest_changed.emit(id, false)
		return false
	next_part(id)
	return true


## What has to be done now, in words.
func quest_goal(id: String) -> String:
	var d := Quests.get_def(id)
	var p := Quests.part(d, quest_part(id))
	if id == "m_badger" and quest_part(id) == 0 and Raid.Fieldwork.points("forest") >= 5:
		return "解除两处岗哨（清剿或切断电台线路）"
	if id == "m_route" and quest_entry(id).get("again", false) and not core_met(id):
		return "岔道已核对，去货运站重新取图并撤离"
	return Quests.goal_text(d) if p.is_empty() else str(p.goal)


## One of the places of a side quest has been dealt with (its name is kept, so the next raid offers others).
func quest_spot(id: String, spot: String) -> void:
	for q in quests:
		if q.id == id:
			if not q.has("spots"):
				q["spots"] = []
			q.spots.append(spot)
	quest_event("do", id)


## "3/8" (counts) or "" (nothing to count).
func quest_progress(id: String) -> String:
	var d := Quests.get_def(id)
	var p := Quests.part(d, quest_part(id)) if quest_active(id) else {}
	if not p.is_empty():
		return "%d/%d" % [int(quest_entry(id).get("n", 0)), int(p.n)] if int(p.get("n", 1)) > 1 else ""
	if d.is_empty() or d.type in ["flag", "haul"] or (int(d.count) == 1 and d.type != "fetch"):
		return ""
	if d.type == "fetch":
		return "%d/%d" % [mini(count_owned(d.item), int(d.count)), int(d.count)]
	for q in quests:
		if q.id == id:
			return "%d/%d" % [int(q.progress), int(d.count)]
	return "0/%d" % int(d.count)


## done / ready (go and collect) / active / open (can be taken) / locked (reputation) / hidden (not yet).
func quest_state(id: String) -> String:
	if id in quests_done:
		return "done"
	if quest_active(id):
		return "ready" if quest_ready(id) else "active"
	var d := Quests.get_def(id)
	if d.is_empty():
		return "hidden"
	if Quests.is_main(id) and Story.step().get("id", "") != id:
		return "hidden"
	if d.has("needs") and not flags.get(d.needs, false) or Story.index() + 1 < int(d.get("ch", 1)):
		return "hidden"
	return "open" if rep_of(d.giver) >= int(d.req_rep) else "locked"


func abandon_quest(id: String) -> bool:
	var d := Quests.get_def(id)
	if d.is_empty() or Quests.is_main(id) or not quest_active(id):
		return false
	_remember_job(d, "cancel", JOB_CANCEL)
	quests = quests.filter(func(q): return q.id != id)
	save_game()
	return true


## An interrupted job stays on the journal. Record each setback only once
## per objective, so dying repeatedly at one defence cannot bury a new save.
func fail_attempt(id: String) -> bool:
	var q := quest_entry(id)
	var d := Quests.get_def(id)
	if q.is_empty() or d.is_empty() or not NPCS.has(d.giver) or quest_ready(id):
		return false
	var milestone := "%d/%d/%d" % [quest_part(id), int(q.progress), int(q.get("n", 0))]
	if q.get("setback", "") == milestone:
		return false
	q["setback"] = milestone
	_remember_job(d, "fail", JOB_FAILURE)
	return true


func quest_active(id: String) -> bool:
	for q in quests:
		if q.id == id:
			return true
	return false


func accept_quest(id: String) -> void:
	if not quest_active(id) and not id in quests_done:
		quests.append({"id": id, "progress": 0, "part": 0})


func count_owned(item_id: String) -> int:
	var n := stash.count(item_id)
	for inv in carried_invs():
		n += inv.count(item_id)
	return n


## All parts done, and what was asked for is in hand.
func quest_ready(id: String) -> bool:
	var q := quest_entry(id)
	var d := Quests.get_def(id)
	if q.is_empty() or d.is_empty():
		return false
	return int(q.get("part", 0)) >= (Quests.parts(d) if d.has("post") else Quests.core(d)) and core_met(id)


## The quest's own goal is reached (whatever comes before or after it).
func core_met(id: String) -> bool:
	var q := quest_entry(id)
	var d := Quests.get_def(id)
	if q.is_empty() or d.is_empty():
		return false
	match d.type:
		"fetch":
			return count_owned(d.item) >= int(d.count)
		"flag":
			return str(flags.get(d.flag, "")) not in ["", "false"]
	return int(q.progress) >= int(d.count)


## Is there room for the reward (after the goods asked for have been handed over)?
func reward_fits(id: String) -> bool:
	var d := Quests.get_def(id)
	var s := Inventory.from_dict(stash.to_dict())
	var p := Inventory.from_dict(pockets.to_dict())
	if d.type == "fetch":
		# The actual hand-in consumes stash, pockets, then bag. Allow a
		# payment to use space freed in the pockets by the delivery.
		var rest := int(d.count) - s.take(d.item, int(d.count))
		if rest > 0:
			p.take(d.item, rest)
	for it in d.items:
		var left := s.add(it[0], int(it[1]))
		if left > 0 and p.add(it[0], left) > 0:
			return false
	for it in npc_bonus_item(d.giver, JOB_GAIN):
		var left := s.add(it[0], int(it[1]))
		if left > 0 and p.add(it[0], left) > 0:
			return false
	return true


func complete_quest(id: String) -> bool:
	if not quest_ready(id) or not reward_fits(id):
		return false
	var d := Quests.get_def(id)
	if d.type == "fetch":
		var need: int = d.count
		need -= stash.take(d.item, need)
		for inv in carried_invs():
			if need > 0:
				need -= inv.take(d.item, need)
	money += d.money
	add_xp(80 + int(d.money / 40), "任务")
	for it in d.items:
		var left := stash.add(it[0], it[1])
		if left > 0:
			pockets.add(it[0], left)
	if NPCS.has(d.giver):
		_remember_job(d, "done", JOB_GAIN)
		for bonus in npc_bonus_item(d.giver):
			var extra := stash.add(bonus[0], int(bonus[1]))
			if extra > 0:
				pockets.add(bonus[0], extra)
	rep[Quests.rep_key(d.giver)] += int(d.rep)
	quests = quests.filter(func(q): return q.id != id)
	if d.giver == "guard":       # contracts are not kept: there is a new one tomorrow
		contracts = contracts.filter(func(c): return c.id != id)
		stats["contracts"] = int(stats.get("contracts", 0)) + 1
	else:
		quests_done.append(id)
	if d.has("unlock"):
		flags[d.unlock] = true
	return true


func rep_of(giver: String) -> int:
	return int(rep[Quests.rep_key(giver)])


# ---------------------------------------------------------------- save / load
const SAVE_PATH := "user://save.json"
const SAVE_KEYS := ["money", "stash", "pockets", "bag", "gear", "food", "water", "rad", "hp", "raids", "day", "quests",
	"quests_done", "rep", "stats"]          # without one of these it is not a save
var save_path := SAVE_PATH                  # tests write somewhere else
var save_note := ""                         # what was wrong with the save; the title screen says it


## If a fetch item is lost, keep completed follow-up work but point at the replacement.
func reconcile_story_item() -> void:
	var d := Story.active()
	if d.is_empty():
		return
	var q := quest_entry(d.id)
	if d.type == "fetch" and d.has("post") and int(q.get("part", 0)) > Quests.core(d) and not core_met(d.id):
		if int(q.part) >= Quests.parts(d):
			q["again"] = true
		q["part"] = Quests.core(d)
		q.erase("n")
		q.erase("seen")


func route_key(region: String) -> String:
	var s := Story.active()
	if s.is_empty() or Quests.region_of(s) != region or quest_ready(s.id):
		return ""
	var key := "%s/%d" % [s.id, quest_part(s.id)]
	var confirmed := (quest_entry(s.id).get("seen", []) as Array).size()
	return key if confirmed == 0 else key + "/%d" % confirmed


func route_retries(region: String) -> int:
	var key := route_key(region)
	if key == "" or key != flags.get("retry_step", ""):
		return 0
	return clampi(int(flags.get("retry_count", 0)), 0, 2)


func escort_count(region: String) -> int:
	if Story.index() < 2:
		# A guide joins the opening chapters only after failed attempts.
		return route_retries(region) if region == "forest" else 0
	if rep.wardens < 30 or Story.ending() != "":
		return 0
	if not route_key(region).is_empty():
		var retries := route_retries(region)
		if retries >= 2:
			return 3
		var assigned := 1 if region == "forest" and quest_active("m_badger") else 0
		if "m_badger" in quests_done or (region == "forest" and quest_part("m_badger") >= 2):
			assigned = 2 if rep.wardens >= 75 else 1
		return mini(3,assigned + retries)
	# Support faction work when the next main assignment is reputation-locked.
	var main := Story.step()
	if not main.is_empty() and quest_state(main.id) == "locked" and "m_badger" in quests_done:
		for q in quests:
			var job := Quests.get_def(q.id)
			if not job.is_empty() and Quests.region_of(job) == region and Quests.rep_key(job.giver) == Quests.rep_key(main.giver):
				return 2 if rep.wardens >= 75 else 1
	return 0


func needs_access_card() -> bool:
	return "m_card" in quests_done and Story.active().get("region","") == "institute" and Story.ending() == "" and count_owned("lab_card") == 0


func replace_access_card() -> bool:
	if not needs_access_card():
		return false
	for inv in carried_invs():
		if inv.add("lab_card", 1, {"relief": true}) == 0:
			return true
	return false


func record_route(region: String, initial: String, success: bool) -> void:
	if initial.is_empty():
		return
	if success or initial != route_key(region):
		flags.erase("retry_step")
		flags.erase("retry_count")
	else:
		flags["retry_count"] = mini(2, route_retries(region) + 1)
		flags["retry_step"] = initial


func on_raid_end(success: bool, _raid: Node) -> void:
	food = max(0.0, food - 10.0 * Skills.hunger_mul())
	water = max(0.0, water - 12.0 * Skills.hunger_mul())
	if not success:
		hp = 40.0
	next_day()
	save_game()


## Advance the calendar: weather, camp production, world state.
func next_day() -> void:
	day += 1
	roll_weather()
	var out := Base.daily_output(rng)
	var got := []
	for o in out:
		var left := stash.add(o[0], int(o[1]))
		if left < int(o[1]):
			got.append("%s×%d" % [Items.name_of(o[0]), int(o[1]) - left])
	if not got.is_empty():
		base_log.append("第 %d 天 营地产出：%s" % [day, "、".join(got)])
	hp = min(Skills.max_hp(), hp + Base.daily_heal())
	rad = max(0.0, rad - 5.0)
	if Base.level("medbay") >= 3:
		rad = max(0.0, rad - 20.0)
	World.roll(self)
	Contracts.roll(self)


## Grant experience; may level up (1 skill point per level).
func add_xp(n: int, reason := "") -> void:
	if n <= 0:
		return
	xp += n
	xp_gained.emit(n, reason)
	while xp >= Skills.xp_need(level):
		xp -= Skills.xp_need(level)
		level += 1
		skill_points += 1
		leveled_up.emit(level)


func save_game() -> void:
	if AutoTest.active and save_path == SAVE_PATH:
		return
	var d := {"v": 1, "money": money, "stash": stash.to_dict(), "pockets": pockets.to_dict(),
		"bag": bag.to_dict() if bag else null, "gear": gear, "food": food, "water": water, "rad": rad, "hp": hp,
		"raids": raids, "day": day, "quests": quests, "quests_done": quests_done, "rep": rep, "stats": stats,
		"level": level, "xp": xp, "skill_points": skill_points, "skills": skills,
		"base": base, "base_log": base_log, "world": world, "hints": hints, "flags": flags, "region": raid_region,
		"contracts": contracts, "contract_no": contract_no, "play_time": play_time,
		"npc_relations": npc_relations}
	# Written beside the old one and read back before it takes its place; the old one stays as the backup. So there is a
	# good save on the disk at every moment, also when the game is killed or the disk is full.
	var fresh := save_path + ".new"
	var f := FileAccess.open(fresh, FileAccess.WRITE)
	if f == null:
		push_warning("cannot write the save: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(d))
	f.close()
	if read_save(fresh).is_empty():
		push_warning("the save was not written completely, the old one stays")
		return
	if not read_save(save_path).is_empty():
		DirAccess.rename_absolute(save_path, backup_path())
	DirAccess.rename_absolute(fresh, save_path)


func backup_path() -> String:
	return save_path.get_basename() + "_backup.json"


## What a save says, empty if it is missing, cut off or no save at all.
func read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var js := JSON.new()
	if js.parse(f.get_as_text()) != OK or typeof(js.data) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = js.data
	for k in SAVE_KEYS:
		if not d.has(k):
			return {}
	for k in ["stash", "pockets", "gear", "rep", "stats"]:
		if typeof(d[k]) != TYPE_DICTIONARY:
			return {}
	return d


func has_save() -> bool:
	return FileAccess.file_exists(save_path) or FileAccess.file_exists(backup_path())


## A new game begins: the old save is put aside instead of being written over.
func put_save_aside() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.rename_absolute(save_path, save_path.get_basename() + "_old.json")
	if FileAccess.file_exists(backup_path()):
		DirAccess.remove_absolute(backup_path())


## The newest save that can be read. One that cannot is kept under another name, and `save_note` says what happened.
func load_game(path := "") -> bool:
	var d := read_save(path if path != "" else save_path)
	if d.is_empty() and path == "":
		if FileAccess.file_exists(save_path):
			DirAccess.rename_absolute(save_path, save_path.get_basename() + "_broken.json")
			save_note = "存档读不出来，坏掉的文件改名为 %s_broken.json 留着。" % save_path.get_file().get_basename()
		d = read_save(backup_path())
		if not d.is_empty():
			save_note = "最近一次的存档读不出来，已改用前一次的备份。"
		elif FileAccess.file_exists(backup_path()):
			DirAccess.rename_absolute(backup_path(), backup_path().get_basename() + "_broken.json")
	if d.is_empty():
		return false
	money = int(d.money)
	stash = Inventory.from_dict(d.stash)
	pockets = Inventory.from_dict(d.pockets)
	bag = Inventory.from_dict(d.bag) if d.bag != null else null
	gear = _fix_gear(d.gear)
	food = d.food
	water = d.water
	rad = d.rad
	hp = d.hp
	raids = int(d.raids)
	day = int(d.day)
	quests = d.quests
	for q in quests:
		q.progress = int(q.progress)
	quests_done = d.quests_done
	rep = d.rep
	stats = d.stats
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	hints = d.get("hints", {})
	skill_points = int(d.get("skill_points", 1))
	skills = {}
	var sk: Dictionary = d.get("skills", {})
	for k in sk:
		skills[k] = int(sk[k])
	base = {}
	var bd: Dictionary = d.get("base", {})
	for k in bd:
		base[k] = int(bd[k])
	base_log = d.get("base_log", [])
	var ss: Vector2i = Base.STASH_SIZES[Base.level("storage")]
	stash.resize(ss.x, ss.y)
	flags = d.get("flags", {})
	npc_relations = d.get("npc_relations", {})
	for id in NPCS:
		if not npc_relations.get(id) is Dictionary:
			npc_relations[id] = {"affinity": 0, "talk_day": 0, "gift_day": 0}
		else:
			var rel: Dictionary = npc_relations[id]
			rel.affinity = clampi(int(rel.get("affinity", 0)), -50, 100)
			rel.gift_day = int(rel.get("gift_day", 0))
			rel.talk_day = int(rel.get("talk_day", 0))
	if "m_card" in quests_done:          # a save from before the institute had a map of its own
		flags["institute"] = true
	supply_entry = false
	raid_region = str(d.get("region", "forest"))
	contracts = d.get("contracts", [])
	contract_no = int(d.get("contract_no", 0))
	play_time = float(d.get("play_time", 0.0))
	for c in contracts:            # JSON has no whole numbers
		c.count = int(c.count)
		c.money = int(c.money)
		c.rep = int(c.rep)
		for it in c.items:
			it[1] = int(it[1])
	quests = quests.filter(func(q): return not Quests.get_def(q.id).is_empty())
	for q in quests:
		if not q.has("part"):          # taken before quests had parts: go on with the goal he knows
			var qd := Quests.get_def(q.id)
			q["part"] = Quests.parts(qd) if core_met(q.id) else Quests.core(qd)
	reconcile_story_item()
	world = d.get("world", {})
	if world.is_empty():
		World.roll(self)
	if contracts.is_empty():
		Contracts.roll(self)
	return true


func _fix_gear(g: Dictionary) -> Dictionary:
	var out := {"w0": {}, "w1": {}, "armor": {}, "bag": {}}
	for k in out:
		var it: Dictionary = g.get(k, {})
		if not it.is_empty():
			it.n = int(it.n)
			it.uid = int(it.uid)
			it.x = int(it.x)
			it.y = int(it.y)
			if it.data.has("ammo"):
				it.data.ammo = int(it.data.ammo)
		out[k] = it
	return out


var entering := false
var entry_layer: CanvasLayer
signal entered
var quitting := false


## On an orderly exit the mixer needs a few buffers to drop the last
## footsteps, ambient loops and UI clicks before the audio buses go away.
func quit_game(code := 0) -> void:
	if quitting:
		return
	quitting = true
	var tree := get_tree()
	if not _film and DisplayServer.get_name() != "headless":
		tree.paused = true
		tree.root.set_disable_input(true)
		for kind in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
			for node in tree.root.find_children("*", kind, true, false):
				node.stop()
				node.stream = null
		await tree.create_timer(0.12, true, false, true).timeout
	tree.quit(code)


func begin_entry(target: String) -> void:
	if entering or DisplayServer.get_name() == "headless":
		return
	entering = true
	get_tree().paused = true
	entry_layer = preload("res://scripts/ui/entry.gd").new()
	add_child(entry_layer)
	entry_layer.begin(target)
	# Present a frame before doing any synchronous work on the main thread.
	await RenderingServer.frame_post_draw
	await get_tree().process_frame


func finish_entry() -> void:
	if not entering:
		return
	entry_layer.mark(2)
	# Equipped attachments otherwise start an offscreen readback as soon
	# as their weapon appears in the HUD. Resolve them behind the curtain.
	for slot in ["w0", "w1"]:
		var it: Dictionary = gear[slot]
		if not it.is_empty():
			Icons.of(it)
	var inventories := carried_invs()
	if entry_layer.target in ["hub", "outskirts"]:
		inventories.append(stash)
	for inv in inventories:
		for it in inv.items:
			if Items.is_firearm(it.id) and not Gunsmith.mods_of(it).is_empty():
				Icons.of(it)
	while Icons._jobs or Sfx._coming:
		await get_tree().process_frame
	var frames := 0
	var compiles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
	var smooth := 0
	var before := Time.get_ticks_usec()
	while frames < 4 or (smooth < 3 and frames < 16):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var current := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
		smooth = smooth + 1 if now - before < 19000 and compiles == current else 0
		compiles = current
		before = now
		frames += 1
	# Leave all gameplay paused through the last potentially expensive
	# frame and consume queued input before releasing movement and timers.
	await get_tree().process_frame
	print("[entry] ready=%s elapsed_ms=%d draws=%d settle=%d icons=%d audio_pending=%d icons_pending=%d" % [
		entry_layer.target, Time.get_ticks_msec() - entry_layer.started, entry_layer.draw_count,
		frames, Icons._t.size(), Sfx._coming.size(), Icons._jobs.size()])
	entry_layer.hide()
	entry_layer.queue_free()
	entry_layer = null
	entering = false
	get_tree().paused = false
	entered.emit()


func change_scene(path: String) -> void:
	if entering:
		return
	await begin_entry(Main.next)
	_swap.call_deferred(path)


func _swap(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("Scene change failed: " + error_string(error))
		finish_entry()
