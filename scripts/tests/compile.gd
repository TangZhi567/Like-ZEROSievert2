extends Node
## Loads every script and shader of the project, so that parse errors show up without playing (runs headless).


func run() -> void:
	var n := [0, 0]
	_walk("res://scripts", n)
	_walk("res://shaders", n)
	AutoTest.log_msg("compiled %d files, %d failed" % n)
	AutoTest.finish(1 if n[1] > 0 else 0)


func _walk(dir: String, n: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		_walk(dir + "/" + d, n)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") or f.ends_with(".gdshader"):
			n[0] += 1
			var r: Resource = load(dir + "/" + f)
			if r == null or (r is GDScript and not r.can_instantiate()):
				n[1] += 1
				AutoTest.log_msg("FAIL " + dir + "/" + f)
