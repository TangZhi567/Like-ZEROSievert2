class_name ModelLib
extends RefCounted
## Models as files (res://models/<group>/<name>.res). The builders (Flora3D, Props3D, Models3D ...) ask here first and only
## work when a file is missing. tools/bake.ps1 writes the files; `off` makes the builders work again (while baking).

const DIR := "res://models/"

static var off := false


static func path(group: String, key: String) -> String:
	return DIR + group + "/" + key.replace("/", "_").replace(" ", "_").replace("#", "-").replace("\"", "").replace(":", "") + ".res"


static func find(group: String, key: String) -> ArrayMesh:
	if off:
		return null
	var p := path(group, key)
	return load(p) as ArrayMesh if ResourceLoader.exists(p) else null
