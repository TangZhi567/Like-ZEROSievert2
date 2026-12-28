extends Node
## Flies over the maps (open scripts/proto/map_viewer.tscn in the editor, F6). The maps are made by code, so there is nothing
## of them to see in the editor itself. Not part of the packaged game; touches no save.

const REGIONS := [["forest", "第四林场"], ["town", "白塔镇"], ["hub", "守林人营地"]]
const TODS := ["morning", "dusk", "night"]
const TOD_NAMES := {"morning": "清晨", "dusk": "黄昏", "night": "夜晚"}
const MAX_ZOOM := 9.0

var region := 0
var seed_ := 1037
var tod := 0
var zoom := 7.5
var at := Vector2.ZERO            # what the camera looks at, map px
var labels := true
var r: Raid = null
var head := Label.new()
var pool: Array[Label] = []
var layer := CanvasLayer.new()
var names := CanvasLayer.new()    # under the bar
var drag := false
var far0 := 100.0
var shadow0 := 60.0


func _ready() -> void:
	process_priority = -50         # before the view follows the camera
	AudioServer.set_bus_mute(0, true)
	Game.save_path = "user://map_viewer_unused.json"
	Game.new_game()
	Game.flags["town"] = true
	layer.layer = 30
	add_child(layer)
	names.layer = 29
	add_child(names)
	var bar := ColorRect.new()
	bar.color = Color(0.02, 0.025, 0.03, 0.72)
	bar.size = Vector2(Game.VIEW.x, 34)
	layer.add_child(bar)
	head.position = Vector2(8, 4)
	head.theme = Game.theme
	head.add_theme_font_size_override("font_size", 9)
	layer.add_child(head)
	load_map()


func load_map() -> void:
	if r:
		r.queue_free()
		r = null
		await get_tree().process_frame
	Game.raid_region = REGIONS[region][0] if region < 2 else "forest"
	Game.raid_seed = seed_
	Game.raid_tod = TODS[tod]
	Game.raid_rain = false
	Game.raid_fog = false
	Game.world = {"threat": 1, "events": [], "day": 1}
	var n := Raid.new()
	n.mode = "hub" if region == 2 else "raid"
	add_child(n)
	await get_tree().process_frame
	n.ui_layer.visible = false
	n.hud.process_mode = Node.PROCESS_MODE_DISABLED       # (its keys: pause, map, bag)
	n.fog_enabled = false
	if n.events:
		n.events.set_process(false)
	n.player.process_mode = Node.PROCESS_MODE_DISABLED
	for e in n.enemies:
		if is_instance_valid(e):
			e.process_mode = Node.PROCESS_MODE_DISABLED
	var v := n.view3d
	v.cam.attributes = null        # no blur in the distance
	v.see_through = false
	far0 = v.cam.far
	shadow0 = v.sun.directional_shadow_max_distance
	at = Vector2(n.map.cw, n.map.ch) * MapData.CELL * 0.5
	r = n
	_head()


func _head() -> void:
	var w: int = r.map.cw
	var h: int = r.map.ch
	head.text = "%s   %d × %d 米   %s   种子 %d   地点 %d 处 · 撤离点 %d 个 · 容器 %d 个 · 敌人 %d 个\n" % [REGIONS[region][1], w, h, TOD_NAMES[TODS[tod]],
		seed_, r.map.pois.size(), r.extracts.size(), r.boxes.size(), r.enemies.size()] \
		+ "1 第四林场  2 白塔镇  3 营地    WASD / 拖动 移动    滚轮 缩放    R 换一张图    T 换时段    L 地名    Esc 关闭"


func _unhandled_input(ev: InputEvent) -> void:
	if r == null:
		return
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			zoom = maxf(0.8, zoom / 1.15)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			zoom = minf(MAX_ZOOM, zoom * 1.15)
		else:
			drag = ev.pressed
	elif ev is InputEventMouseMotion and drag:
		_shift(-ev.relative * zoom * 0.7)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_1, KEY_2, KEY_3:
				region = ev.physical_keycode - KEY_1
				zoom = 7.5 if region < 2 else 2.0
				load_map()
			KEY_R:
				seed_ = randi() % 100000 + 1
				load_map()
			KEY_T:
				tod = (tod + 1) % TODS.size()
				load_map()
			KEY_L:
				labels = not labels
			KEY_ESCAPE:
				get_tree().quit()


## Right / down in the picture -> along the map (the camera looks across its grid).
func _shift(d: Vector2) -> void:
	at += d.rotated(-PI * 0.25)
	at = at.clamp(Vector2.ZERO, Vector2(r.map.cw, r.map.ch) * MapData.CELL)


func _process(delta: float) -> void:
	if r == null or not is_instance_valid(r) or r.view3d == null:
		return
	var k := func(key: int) -> float: return 1.0 if Input.is_physical_key_pressed(key) else 0.0
	var mv := Vector2(k.call(KEY_D) - k.call(KEY_A), k.call(KEY_S) - k.call(KEY_W))
	if mv != Vector2.ZERO:
		_shift(mv.normalized() * 260.0 * zoom * delta)
	var v := r.view3d
	v.step_back = zoom
	v.cam.far = far0 * maxf(1.0, zoom)
	v.sun.directional_shadow_max_distance = shadow0 * maxf(1.0, zoom)
	v.env.volumetric_fog_enabled = false
	v.env.fog_enabled = false
	Game.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	r.raid_time = 1.0
	r.player.hp = 100.0
	r.player.global_position = r.map.player_spawn
	r.camera.global_position = at
	_labels()


func _labels() -> void:
	var list: Array = []
	if labels:
		for p in r.map.pois:
			list.append([str(p.get("name", "")), r.map.cell_center((p.rect as Rect2i).get_center()), Color(1.0, 0.86, 0.6)])
		for e in r.extracts:
			list.append(["撤离：" + str(e.name), e.pos, Color(0.55, 1.0, 0.65)])
		list.append(["起点", r.map.player_spawn, Color(0.6, 0.85, 1.0)])
	while pool.size() < list.size():
		var l := Label.new()
		l.theme = Game.theme
		l.add_theme_font_size_override("font_size", 8)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 4)
		names.add_child(l)
		pool.append(l)
	var cam: Camera3D = r.view3d.cam
	for i in pool.size():
		pool[i].visible = i < list.size()
		if i >= list.size():
			continue
		var w: Vector3 = r.view3d.to3(list[i][1])
		pool[i].text = list[i][0]
		pool[i].modulate = list[i][2]
		var vp := Vector2(cam.get_viewport().get_visible_rect().size)
		pool[i].position = cam.unproject_position(w) / vp * Vector2(Game.VIEW) - pool[i].size * 0.5
