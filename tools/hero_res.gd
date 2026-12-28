extends SceneTree
## Packs the numbers of tools/gen_hero.py into one resource (run by it, in a project of its own so that nothing of the
## game is started): a Resource whose meta "parts" holds, per layer, the arrays of a mesh, and "nodes" the rest places
## of the bones that only the player has.

func _init() -> void:
	var head: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://hero.json"))
	var raw := FileAccess.get_file_as_bytes("res://hero.bin")
	var parts := {}
	for name in head.layers:
		var h: Dictionary = head.layers[name]
		var cut := func(k: String) -> PackedByteArray:
			return raw.slice(int(h[k][0]), int(h[k][0]) + int(h[k][1]) * 4)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = cut.call("v").to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = cut.call("n").to_vector3_array()
		a[Mesh.ARRAY_TANGENT] = cut.call("t").to_float32_array()
		a[Mesh.ARRAY_TEX_UV] = cut.call("uv").to_vector2_array()
		a[Mesh.ARRAY_COLOR] = cut.call("c").to_color_array()
		a[Mesh.ARRAY_BONES] = cut.call("b").to_int32_array()
		a[Mesh.ARRAY_WEIGHTS] = cut.call("w").to_float32_array()
		a[Mesh.ARRAY_INDEX] = cut.call("i").to_int32_array()
		parts[name] = a
	var nodes := {}
	for k in head.nodes:
		nodes[int(k)] = Vector3(head.nodes[k][0], head.nodes[k][1], head.nodes[k][2])
	var r := Resource.new()
	r.set_meta("parts", parts)
	r.set_meta("nodes", nodes)
	print("saved: ", ResourceSaver.save(r, "res://hero.res", ResourceSaver.FLAG_COMPRESS))
	quit()
