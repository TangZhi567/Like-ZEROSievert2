class_name Gunsmith
extends RefCounted
## Weapon attachments: stat building, compatibility, composite gun sprites.
## A weapon item stores its attachments in it.data.mods = {slot: mod_id}.

const SLOTS := ["optic", "muzzle", "grip", "mag", "stock"]
const SLOT_NAMES := {"optic": "瞄具", "muzzle": "枪口", "grip": "握把", "mag": "弹匣", "stock": "枪托"}
const DRAW_ORDER := ["stock", "mag", "grip", "muzzle", "optic"]
const MULT_KEYS := ["spread", "bloom", "recoil", "kick", "reload", "ads", "damage", "range", "interval",
	"bloom_decay", "noise", "flash"]
const FX_NAMES := {"spread": "散布", "bloom": "连射扩散", "recoil": "后坐", "kick": "枪口跳动", "reload": "换弹时间",
	"ads": "开镜散布", "damage": "伤害", "range": "射程", "interval": "射击间隔", "bloom_decay": "扩散恢复",
	"noise": "枪声", "flash": "枪口火光"}
## stats where a bigger number is better
const GOOD_UP := ["damage", "range", "bloom_decay", "mag_add"]


static func slots_of(weapon_id: String) -> Array:
	var spr: String = Items.get_def(weapon_id).get("sprite", "")
	var m := Game.meta(spr)
	var out: Array = []
	for s in SLOTS:
		if m.has("anc_" + s):
			out.append(s)
	return out


static func fits(weapon_id: String, mod_id: String) -> bool:
	var d := Items.get_def(mod_id)
	return d.get("type", "") == "mod" and weapon_id in d.get("fits", []) and d.slot in slots_of(weapon_id)


static func mods_of(it: Dictionary) -> Dictionary:
	if it.is_empty():
		return {}
	return it.get("data", {}).get("mods", {})


## Full weapon stats for a weapon + attachments (+ the player's skills when for_player).
static func build_def(weapon_id: String, mods: Dictionary, for_player := false) -> Dictionary:
	var d: Dictionary = Items.get_def(weapon_id).duplicate(true)
	d["noise"] = float(d.get("noise", 1.0))    # a gun with a built-in suppressor brings its own value
	d["flash"] = float(d.get("flash", 1.0))
	for slot in mods:
		var md := Items.get_def(mods[slot])
		var fx: Dictionary = md.get("fx", {})
		for k in fx:
			if k == "mag_add":
				d["mag"] = int(d.get("mag", 0)) + int(fx[k])
			elif k == "scope":
				d["scope"] = true
			elif d.has(k):
				d[k] = d[k] * fx[k]
	if for_player:
		var sk := Skills.weapon_mul()
		for k in sk:
			if d.has(k):
				d[k] = d[k] * sk[k]
	d["mods"] = mods.duplicate()
	d["sprite"] = sprite_for(weapon_id, mods)
	return d


## Name of a (cached) composite sprite with attachments drawn on the gun.
static func sprite_for(weapon_id: String, mods: Dictionary) -> String:
	var base: String = Items.get_def(weapon_id).get("sprite", "gun_kr7")
	if mods.is_empty():
		return base
	var nm := base
	for s in SLOTS:
		if mods.has(s):
			nm += "+" + str(mods[s])
	if Game._tex_cache.has(nm):
		return nm
	var bimg := Game.tex(base).get_image()
	if bimg.is_compressed():
		bimg.decompress()
	bimg.convert(Image.FORMAT_RGBA8)
	var piv := Game.mv(base, "pivot")
	var r := Rect2(Vector2.ZERO, bimg.get_size())
	var parts: Array = []
	for s in DRAW_ORDER:
		if not mods.has(s):
			continue
		var an: String = "att_" + str(mods[s])
		var t := Game.tex(an)
		if t == null:
			continue
		var aimg := t.get_image()
		if aimg.is_compressed():
			aimg.decompress()
		aimg.convert(Image.FORMAT_RGBA8)
		var pos := (piv + Game.mv(base, "anc_" + s) - Game.mv(an, "origin")).round()
		parts.append([aimg, pos])
		r = r.merge(Rect2(pos, aimg.get_size()))
	var off := -r.position
	var out := Image.create(int(r.size.x), int(r.size.y), false, Image.FORMAT_RGBA8)
	out.blend_rect(bimg, Rect2i(Vector2i.ZERO, bimg.get_size()), Vector2i(off))
	for p in parts:
		out.blend_rect(p[0], Rect2i(Vector2i.ZERO, p[0].get_size()), Vector2i(p[1] + off))
	var meta: Dictionary = Game.meta(base).duplicate(true)
	meta["pivot"] = [piv.x + off.x, piv.y + off.y]
	meta["size"] = [out.get_width(), out.get_height()]
	if mods.has("muzzle"):
		var ln: float = Game.meta("att_" + str(mods.muzzle)).get("len", 0.0)
		meta["muzzle"] = [meta.muzzle[0] + ln, meta.muzzle[1]]
	Game.sprite_meta[nm] = meta
	Game._tex_cache[nm] = ImageTexture.create_from_image(out)
	return nm


static func mods_value(it: Dictionary) -> int:
	var v := 0
	var m := mods_of(it)
	for s in m:
		v += int(Items.get_def(m[s]).get("price", 0))
	return v


static func mods_weight(it: Dictionary) -> float:
	var w := 0.0
	var m := mods_of(it)
	for s in m:
		w += float(Items.get_def(m[s]).get("weight", 0.0))
	return w


## Short effect text, e.g. "后坐 -28%  枪声 +15%"
static func fx_text(mod_id: String) -> Array:
	var out: Array = []
	var fx: Dictionary = Items.get_def(mod_id).get("fx", {})
	for k in fx:
		if k == "mag_add":
			out.append(["弹匣容量 +%d" % fx[k], true])
		elif k == "scope":
			out.append(["开镜可远望", true])
		else:
			var pct := int(round((float(fx[k]) - 1.0) * 100.0))
			var good: bool = (pct > 0) == (k in GOOD_UP)
			out.append(["%s %+d%%" % [FX_NAMES.get(k, k), pct], good])
	return out


## Stats rows for comparisons: [label, value, text, higher_is_better]
static func stat_rows(d: Dictionary) -> Array:
	var pel: int = d.get("pellets", 1)
	return [
		["伤害", float(d.damage) * pel, ("%d×%d" % [int(d.damage), pel]) if pel > 1 else str(int(round(d.damage))), true],
		["射速", 60.0 / d.interval, "%d/分" % int(60.0 / d.interval), true],
		["散布", d.spread, "%.1f°" % d.spread, false],
		["开镜散布", d.spread * d.ads, "%.1f°" % (d.spread * d.ads), false],
		["后坐", d.recoil * 100.0 + d.kick * 4.0, "%d" % int(d.recoil * 100.0 + d.kick * 4.0), false],
		["连射扩散", d.bloom, "%.2f" % d.bloom, false],
		["弹匣", float(d.mag), str(d.mag), true],
		["换弹", d.reload, "%.2fs" % d.reload, false],
		["射程", d.range, "%dm" % int(d.range / 16.0), true],
		["枪声", d.get("noise", 1.0), "%d%%" % int(d.get("noise", 1.0) * 100.0), false],
	]
