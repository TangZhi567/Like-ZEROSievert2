extends SceneTree
## Writes LICENSES.txt: the licence texts that have to go along with a game made with Godot (its own MIT licence and those
## of the parts it contains). tools/build_win.ps1 runs it in an empty project, so it never touches the game's user folder:
##   godot --headless --path <empty project> -s <this file> -- --out=<file> --name=<game>


func _arg(nm: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return ""


func _init() -> void:
	var v := Engine.get_version_info()
	var line := "=".repeat(80)
	var t := PackedStringArray()
	t.append("%s 的许可声明" % _arg("name"))
	t.append(line)
	t.append("")
	t.append("本游戏用 Godot Engine %d.%d.%d 制作（https://godotengine.org）。下面是 Godot Engine 的许可声明，" % [v.major, v.minor, v.patch])
	t.append("以及它所包含的第三方组件的版权和许可声明，按要求随游戏一起分发，原文为英文。")
	t.append("")
	t.append("环境录音经过剪辑、均衡、混音和循环处理，来源如下。")
	t.append("Blanket · https://github.com/rafaelmardojai/blanket/blob/master/SOUNDS_LICENSING.md")
	t.append("Birds — kvgarlic 156826, Wind — felix.blume 217506, Stream — gluckose 333987 (Freesound, CC0)")
	t.append("Fireplace — ezwa, Crickets Chirping at Night — Lisa Redfern (SoundBible, Public Domain)")
	t.append("Rain ambience — alex36917, edited by Porrumentzio, adapted for this game (CC BY 4.0)")
	t.append("https://freesound.org/people/alex36917/sounds/524605/ · https://creativecommons.org/licenses/by/4.0/")
	t.append("Wind — felix.blume 139337 (Freesound, CC0), via https://github.com/Muges/ambientsounds")
	t.append("脚步和载具接触声 · 原始 Ogg 文件未改动，游戏中调整音量和音高。")
	t.append("https://github.com/luanti-org/minetest_game/tree/master/mods/default/sounds")
	t.append("default_grass/dirt/wood/gravel_footstep — Mito551 (CC BY-SA 3.0) https://creativecommons.org/licenses/by-sa/3.0/")
	t.append("default_hard_footstep — Erdie https://freesound.org/people/Erdie/sounds/41579/")
	t.append("default_water_footstep — AGFX https://freesound.org/people/AGFX/packs/1253/")
	t.append("Hard and water — CC BY 3.0 https://creativecommons.org/licenses/by/3.0/")
	t.append("default_snow_footstep — Ryding, default_metal_footstep — mypantsfelldown (CC0)")
	t.append("界面文字用系统自带的微软雅黑显示，这个字体不包含在本包里。")
	t.append("")
	t.append(line)
	t.append("Godot Engine")
	t.append(line)
	t.append("")
	t.append(Engine.get_license_text().strip_edges())
	t.append("")
	t.append(line)
	t.append("Third-party components in Godot Engine")
	t.append(line)
	var parts := 0
	for c: Dictionary in Engine.get_copyright_info():
		t.append("")
		t.append(str(c.name))
		for p: Dictionary in c.parts:
			parts += 1
			for who in p.copyright:
				t.append("    (c) " + str(who))
			t.append("    License: " + str(p.license))
	t.append("")
	t.append(line)
	t.append("License texts")
	t.append(line)
	var texts := Engine.get_license_info()
	var names := texts.keys()
	names.sort()
	for k in names:
		t.append("")
		t.append("-".repeat(80))
		t.append(str(k))
		t.append("-".repeat(80))
		t.append("")
		t.append(str(texts[k]).strip_edges())
	t.append("\nNoto Sans SC Regular / Bold - © 2014-2020 Adobe (http://www.adobe.com/).")
	t.append("SIL Open Font License, Version 1.1 (see OFL-1.1 above).")
	var f := FileAccess.open(_arg("out"), FileAccess.WRITE)
	if f == null:
		push_error("cannot write " + _arg("out"))
		quit(1)
		return
	f.store_string("﻿" + "\n".join(t).replace("\r\n", "\n").replace("\n", "\r\n") + "\r\n")       # for Notepad
	f.close()
	print("licences: %d components, %d parts, %d texts" % [Engine.get_copyright_info().size(), parts, texts.size()])
	quit()
