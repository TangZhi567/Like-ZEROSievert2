class_name Icons
extends RefCounted
## Pictures of the items for every screen: assets/icons (rendered from the 3D models by tools/gen_icons.py). A gun with
## attachments gets its own picture, made in the game the first time it is shown.

const CELL_PX := 96

static var _t := {}
static var _live := {}         # key -> Texture2D; null while it is being made
static var _last := {}         # gun and size -> the picture made last, shown until the next one is ready
static var made := 0           # how many so far: whoever draws only when something changes looks at this too
static var _jobs: Array = []
static var _stage: IconStage


## Finish reading imported icons before releasing the first scene.
static var _warmed := false
static func warm() -> void:
	if _warmed:
		return
	const DIR := "res://assets/icons/"
	var pending: Array[String] = []
	for file in ResourceLoader.list_directory(DIR):
		if file.ends_with(".png") and not _t.has(file.get_basename()):
			pending.append(file)
	var active: Array[String] = []
	while pending or active:
		while active.size() < 18 and pending:
			var file: String = pending.pop_back()
			if not _t.has(file.get_basename()) and ResourceLoader.load_threaded_request(DIR + file) == OK:
				active.append(file)
		await Game.get_tree().process_frame
		for i in range(active.size() - 1, -1, -1):
			var path := DIR + active[i]
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			var texture := ResourceLoader.load_threaded_get(path) as Texture2D
			if texture:
				_t[active[i].get_basename()] = texture
			active.remove_at(i)
	_warmed = true


static func tex(id: String) -> Texture2D:
	if not _t.has(id):
		var p := "res://assets/icons/%s.png" % id
		_t[id] = load(p) if ResourceLoader.exists(p) else Game.tex(Items.get_def(id).get("icon", "icon_" + id))
	return _t[id]


static func face(kind: String) -> Texture2D:
	return tex("face_" + kind)


## The item as it is: a gun shows what is bolted onto it.
static func of(it: Dictionary) -> Texture2D:
	var ms := Gunsmith.mods_of(it)
	if ms.is_empty():
		return tex(it.id)
	var d := Items.get_def(it.id)
	return gun(it.id, ms, Vector2i(int(d.get("w", 1)), int(d.get("h", 1))) * CELL_PX)


static func gun(id: String, mods: Dictionary, px: Vector2i) -> Texture2D:
	var key := "%s %s %s" % [id, mods, px]
	if not _live.has(key):
		_live[key] = null
		if DisplayServer.get_name() != "headless":
			_jobs.append([key, id, mods.duplicate(), px])
			if _jobs.size() == 1:
				_work()
	return _live[key] if _live[key] else _last.get("%s %s" % [id, px], tex(id))      # no flash of the bare gun in between


static func _work() -> void:
	if _stage == null:
		_stage = IconStage.new()
		Game.add_child(_stage)
	while not _jobs.is_empty():
		var j: Array = _jobs[0]
		var img := await _stage.take(Items3D.meshes(j[1], j[2]), Items3D.view(j[1]), j[3], 0.0035)
		img.generate_mipmaps()
		_live[j[0]] = ImageTexture.create_from_image(img)
		_last["%s %s" % [j[1], j[3]]] = _live[j[0]]
		made += 1
		_jobs.pop_front()


## Head and shoulders in a frame.
static func portrait(ci: CanvasItem, kind: String, r: Rect2) -> void:
	ci.draw_rect(r, Color8(30, 34, 33))
	var n := 8
	for i in n:                # lighter towards the light, upper left
		ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y * i / n), Vector2(r.size.x, r.size.y / n + 0.1)), Color(0.5, 0.56, 0.52, 0.2 * (1.0 - float(i) / n)))
	var t := face(kind)
	if t:
		var ts := t.get_size()
		var h := ts.x * r.size.y / r.size.x
		ci.draw_texture_rect_region(t, r, Rect2(0, 0, ts.x, h) if h <= ts.y else Rect2((ts.x - ts.y * r.size.x / r.size.y) * 0.5, 0, ts.y * r.size.x / r.size.y, ts.y))
	ci.draw_rect(r, Color8(92, 96, 84), false, 0.67)


## Into the middle of r, as large as fits. turned: the item lies on its side in the grid.
static func draw(ci: CanvasItem, t: Texture2D, r: Rect2, turned := false, mod := Color.WHITE, most := 1.0e6) -> void:
	if t == null:
		return
	var ts := t.get_size()
	var box := Vector2(r.size.y, r.size.x) if turned else r.size
	var k := minf(minf(box.x / ts.x, box.y / ts.y), most)
	var sz := ts * k
	for pass_ in 2:            # its shadow first
		var at := r.get_center() + (Vector2(0.6, 1.0) if pass_ == 0 else Vector2.ZERO)
		ci.draw_set_transform(at, PI * 0.5 if turned else 0.0, Vector2.ONE)
		ci.draw_texture_rect(t, Rect2(-sz * 0.5, sz), false, Color(0, 0, 0, 0.4 * mod.a) if pass_ == 0 else mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
