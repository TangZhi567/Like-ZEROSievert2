class_name WeaponState
extends RefCounted
## Runtime state of a held weapon: magazine, cooldown, bloom, reload.

var id := ""
var def: Dictionary
var ammo := 0
var cooldown := 0.0
var bloom := 0.0
var reloading := 0.0
var reload_total := 0.0
var mode_i := 0
var trigger_was_down := false
var pump := 0.0  # visual pump / bolt cycle timer
var jammed := false    # worn weapons can jam; R clears it
var clearing := false  # the reload timer is clearing a jam


func _init(id_: String, loaded := true, mods := {}, for_player := false) -> void:
	id = id_
	def = Gunsmith.build_def(id_, mods, for_player)
	ammo = def.get("mag", 0) if loaded else 0


func mode() -> String:
	var modes: Array = def.get("modes", ["semi"])
	return modes[mode_i % modes.size()]


func cycle_mode() -> void:
	mode_i += 1


func tick(delta: float) -> void:
	cooldown = max(0.0, cooldown - delta)
	bloom = max(0.0, bloom - def.get("bloom_decay", 10.0) * delta)
	pump = max(0.0, pump - delta)


## returns true if a shot should be fired this frame
func want_fire(trigger: bool) -> bool:
	var fire := false
	if trigger and cooldown <= 0.0 and reloading <= 0.0 and not jammed:
		if mode() == "auto" or not trigger_was_down:
			fire = true
	trigger_was_down = trigger
	return fire and ammo > 0


func dry_fire(trigger: bool) -> bool:
	var r := trigger and not trigger_was_down and (ammo <= 0 or jammed) and reloading <= 0.0
	if r:
		trigger_was_down = true
	return r


func on_fired() -> void:
	ammo -= 1
	cooldown = def.get("interval", 0.2)
	bloom = min(def.get("bloom_max", 8.0), bloom + def.get("bloom", 1.0))
	if def.get("interval", 0.2) > 0.5:
		pump = 0.35


func spread_deg(moving: float, aiming: bool) -> float:
	var s: float = def.get("spread", 2.0) + bloom + moving * 3.0
	if aiming:
		s *= def.get("ads", 0.5)
	return s


func is_reloading() -> bool:
	return reloading > 0.0
