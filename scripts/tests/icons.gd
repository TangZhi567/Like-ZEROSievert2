extends Node
## Takes the pictures of all items and people for the inventory (tools/gen_icons.py puts them into assets/icons).
##   tools/run_test.ps1 -Scenario icons -UserArgs "--start=none [--only=ids,...]"


func run() -> void:
	await AutoTest.frames(2)
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1).split(",")
	var dir: String = ProjectSettings.globalize_path(AutoTest.shot_dir) + "/icons"
	DirAccess.make_dir_recursive_absolute(dir)
	var st := IconStage.new()
	add_child(st)
	var n := 0
	for id: String in Items.db:
		if not only.is_empty() and not id in only:
			continue
		var d := Items.get_def(id)
		var ms := Items3D.meshes(id)
		if ms.is_empty():
			AutoTest.log_msg("FAIL no model for " + id)
			continue
		var img: Image = await st.take(ms, Items3D.view(id), Vector2i(int(d.w), int(d.h)) * Icons.CELL_PX, 0.0035 if d.type == "weapon" else 0.013)
		img.save_png("%s/%s.png" % [dir, id])
		n += 1
	for kind: String in People3D.LOOKS:
		var id := "face_" + kind
		if only.is_empty() or id in only:
			var img: Image = await st.face(kind, Vector2i(216, 312))
			img.save_png("%s/%s.png" % [dir, id])
			n += 1
	AutoTest.log_msg("%d pictures" % n)
	AutoTest.finish(0)
