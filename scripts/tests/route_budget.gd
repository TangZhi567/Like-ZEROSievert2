extends Node
## Pure map sampling, separate from filmed gameplay. Estimate service distances with access prerequisites satisfied.
var r: Raid
var rows := []
var misses := 0
const C := MapData.CELL

func run() -> void:
	for sample in 5:
		for region in Regions.LIST:
			_measure(region, {}, 6192 + sample*173)
		for q in Quests.MAIN:
			_measure(q.region, q, 6192 + sample*173)
		await AutoTest.frames(1)
		AutoTest.log_msg("sample %d rows %d" % [sample, rows.size()])
	# Use the caller-provided output directory.  run_test.ps1 passes a shared
	# absolute --shots path while the isolated project copy has no test_shots
	# directory of its own, so opening a hard-coded res:// path can return null.
	var out_path := ProjectSettings.globalize_path(AutoTest.shot_dir + "/route_budget.json")
	var f := FileAccess.open(out_path,FileAccess.WRITE)
	if f == null:
		push_error("could not write route budget: " + out_path)
		AutoTest.finish(2)
		return
	f.store_string(JSON.stringify(rows))
	f.close()
	AutoTest.finish()

func _point(pos: Vector2) -> Vector2:
	var c := r.map.cell_of(pos)
	var group := r._piece(r.map.cell_of(r.map.player_spawn))
	var best := INF
	var result := pos
	for y in range(-4,5):
		for x in range(-4,5):
			var b := c+Vector2i(x,y)
			if not r.map.in_bounds(b) or r.map.is_solid(b) or r._piece(b) != group:
				continue
			var p := r.map.cell_center(b)
			if p.distance_to(pos)<best:
				best=p.distance_to(pos)
				result=p
	if best > 44:
		misses+=1
	return result

func _measure(region: String,q: Dictionary,sd: int) -> void:
	Game.new_game()
	Game.raid_region = region
	Game.raid_seed = sd
	if not q.is_empty():
		for old in Quests.MAIN:
			if old.id == q.id:
				break
			Game.quests_done.append(old.id)
		Game.accept_quest(q.id)
	r = Raid.new()
	var m := Regions.generate(region,sd,Story.must())
	r.map = m
	preload("res://scripts/world/reservoir.gd").prepare(m)
	r.rng.seed=sd
	RaidStory.prepare(m,r.rng)
	r.extracts=m.extracts
	for door in m.doors:
		for c in door.cells:
			m.set_solid(c,false)
	r._build_astar()
	var st := RaidStory.new()
	st.setup(r)
	st.step=q
	misses=0
	var way := []
	var holds := 6.0
	var entries := 0
	var locks := 0
	var boat := 0.0
	if q.is_empty():
		var todo := []
		for c in m.containers:
			var inv := Inventory.new(5,4)
			for item in c.loot:
				inv.add(item.id,item.n,item.get("data",{}))
			entries+=inv.items.size()
			if c.get("key","") != "":
				locks+=1
			if c.pos == m.places.get("island",Vector2.INF):
				todo.append(_point(m.places.boathouse))
				boat = 2*103.0
			else:
				todo.append(_point(c.pos))
		var from := m.player_spawn
		while not todo.is_empty():
			var pick := 0
			for j in todo.size():
				if from.distance_squared_to(todo[j]) < from.distance_squared_to(todo[pick]):
					pick=j
			from = todo.pop_at(pick)
			way.append(from)
	else:
		if region == "institute":
			way.append(_point(m.places.gate))
		for i in Quests.parts(q):
			var part := Quests.part(q,i)
			if not part.is_empty():
				var n := int(part.get("n",1))
				var spots := st._choose(part,n,[])
				misses += n-spots.size()
				for c in spots:
					way.append(_point(c.pos))
					holds+=part.get("secs",0)
			elif q.place == "breaker":
				for j in 3:
					way.append(_point(m.places["breaker_%d"%j]))
			elif q.id=="m_records":
				var rr := RaidStory._poi(m,"诊所")
				for box in m.containers:
					if rr.has_point(m.cell_of(box.pos)) and box.loot.any(func(x):return x.id=="med_records"):
						way.append(_point(box.pos))
			else:
				var key: String = "transmitter" if q.place=="crow" else q.place
				if m.places.has(key):
					way.append(_point(m.places[key]))
				else:
					misses+=1
				holds+=float({"m_listen":6,"m_final":90,"m_server":28}.get(q.id,0))
	var last := m.player_spawn
	var meters := 0.0
	for pos in way:
		meters+=_leg(last,pos)
		last=pos
	var exit_d := INF
	for ex in m.extracts:
		if ex.get("need","")=="":
			exit_d = minf(exit_d,_leg(last,_point(ex.pos)))
	if q.get("id")=="m_final":
		exit_d=_leg(last,_point(m.places.gate+Vector2(0,62)))
	rows.append({"map":region,"id":q.get("id","all"),"seed":sd,"boxes":m.containers.size(),"entries":entries,"locks":locks,"boat":boat,"meters":roundi(meters+exit_d),"hold":holds,"miss":misses,"enemies":m.enemies.size(),"stops":way.size()})
	st.free()
	r.free()

func _leg(a: Vector2,b: Vector2) -> float:
	var path:=r.find_path(a,b)
	if path.is_empty() or path[-1].distance_to(b)>30:
		misses+=1
		return a.distance_to(b)/C
	var d:=0.0
	for i in range(1,path.size()):
		d+=path[i].distance_to(path[i-1])
	return d/C
