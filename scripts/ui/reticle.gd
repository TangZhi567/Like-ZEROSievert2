extends RefCounted
## In-game pointer / reticle drawing, modelled on the Battlefield 1 style used by
## finger-battlefield (battle/reticle.gd + camera_feedback.gd):
## - crosshair: four hairline ticks, 1 px bright core with a 0.5 px dark rim on each
##   side, warm off-white; hip fire leaves a wider gap, ADS pulls the ticks in
##   around a tiny centre dot without moving the centre. The crosshair itself
##   never changes colour on a hit.
## - firing a shot kicks the ticks outward from the small rest gap and back
##   (a quick spread flash) so every shot reads even before recoil bloom builds.
## - hit feedback is drawn at EACH actual hit point in the world (so every enemy
##   hit by one shotgun blast gets its own mark, and an unhit enemy under the
##   cursor gets none): a compact yellow diagonal X that appears and snaps
##   inward toward its centre, then fades. Cursor crosshair stays white.
## - damage dealt appears just above that yellow X as a red "-6" popup, drifts
##   up a little and fades. It uses the same actual 3D hit point, so a shotgun
##   hitting several enemies shows one number over each hit target.
## All sizes are derived from physical pixels at 1080p and converted to the
## 640 x 360 logical UI units by Game.ui_scale.

const INK := Color("10191f")
const BASE := Color("f5f3ea")
const HIT_TICK := Color("ffd24a")
const HIT_DMG := Color8(255, 76, 58)
const HIT_SECONDS := 0.20
const KILL_SECONDS := 0.30
const DMG_SECONDS := 0.65
const KICK_SECONDS := 0.19
const KICK_RISE := 0.04
const KICK_OPEN := 2.6    # logical units the ticks jump outward on a shot


static func _unit(ui_scale: float, screen_h: float) -> float:
	# logical units per reference pixel (1080p = 1 px, scales mildly with height)
	return clampf(screen_h / 1080.0, 0.72, 1.5) / maxf(ui_scale, 0.5)


static func _hair_widths(ui_scale: float, screen_h: float) -> Array:
	var core: float = clampf(screen_h / 1080.0, 1.0, 2.0) / maxf(ui_scale, 0.5)
	return [core, core * 0.5]


## How long a yellow hit X stays at its hit point.
static func hit_seconds(kill: bool) -> float:
	return KILL_SECONDS if kill else HIT_SECONDS


## Shot kick strength 0..1: quick ease out over KICK_RISE, then settle back.
static func fire_kick(kick_ms: int, now_ms: int) -> float:
	var age: float = float(now_ms - kick_ms) / 1000.0
	if age < 0.0 or age >= KICK_SECONDS:
		return 0.0
	if age < KICK_RISE:
		return smoothstep(0.0, 1.0, age / KICK_RISE)
	return 1.0 - smoothstep(0.0, 1.0, (age - KICK_RISE) / (KICK_SECONDS - KICK_RISE))


static func _hair(cv: CanvasItem, a: Vector2, b: Vector2, tone: Color, core: float, edge: float) -> void:
	cv.draw_line(a, b, Color(INK, 0.86 * tone.a), core + edge * 2.0, true)
	cv.draw_line(a, b, tone, core, true)


## Four-tick firearm crosshair. `gap` is the current half-gap in logical units
## (already blending hip spread and ADS); `aim_k` 0..1 fades in the ADS dot;
## `kick` 0..1 pushes the ticks outward for the miss flash.
static func draw_gun(cv: CanvasItem, mid: Vector2, gap: float, aim_k: float, kick: float,
		ui_scale: float, screen_h: float) -> void:
	var ak: float = smoothstep(0.0, 1.0, clampf(aim_k, 0.0, 1.0))
	var u := _unit(ui_scale, screen_h)
	var w: Array = _hair_widths(ui_scale, screen_h)
	var core: float = w[0]
	var edge: float = w[1]
	var g: float = minf(10.5, gap + KICK_OPEN * clampf(kick, 0.0, 1.0))
	var length: float = lerpf(11.0, 8.0, ak) * u
	for i in 4:
		var dir := Vector2.RIGHT.rotated(i * PI * 0.5)
		_hair(cv, mid + dir * g, mid + dir * (g + length), BASE, core, edge)
	if ak > 0.01:
		cv.draw_circle(mid, core * 1.9, Color(INK, 0.86 * BASE.a * ak), true, -1, true)
		cv.draw_circle(mid, core * 1.15, Color(BASE, BASE.a * 0.95 * ak), true, -1, true)


## Small hairline dot for a held melee tool: amber when a swing would connect.
static func draw_melee_dot(cv: CanvasItem, mid: Vector2, tone: Color, ui_scale: float, screen_h: float) -> void:
	var w: Array = _hair_widths(ui_scale, screen_h)
	var core: float = w[0]
	cv.draw_circle(mid, core * 1.9, Color(INK, 0.86 * tone.a), true, -1, true)
	cv.draw_circle(mid, core * 1.15, tone, true, -1, true)


## Empty hands: a compact hairline four-tick cross with a tiny centre dot.
static func draw_hands(cv: CanvasItem, mid: Vector2, ui_scale: float, screen_h: float) -> void:
	var w: Array = _hair_widths(ui_scale, screen_h)
	var core: float = w[0]
	var edge: float = w[1]
	for i in 4:
		var dir := Vector2.RIGHT.rotated(i * PI * 0.5)
		_hair(cv, mid + dir * 1.7, mid + dir * 3.5, BASE, core, edge)
	cv.draw_circle(mid, core * 1.5, Color(INK, 0.86), true, -1, true)
	cv.draw_circle(mid, core * 0.85, BASE, true, -1, true)


## Per-hit-point yellow X. Appears at the actual impact point, pulls its gap
## inward to a tight focus, then fades out. Drawn independently of the white
## cursor crosshair so a shotgun hitting several enemies shows one X on each.
static func draw_hit_tick(cv: CanvasItem, at: Vector2, kill: bool, age: float,
		ui_scale: float, screen_h: float) -> void:
	var dur: float = hit_seconds(kill)
	if age < 0.0 or age >= dur:
		return
	var left: float = 1.0 - age / dur
	var fade: float = smoothstep(0.0, 0.38, left)
	var snap: float = smoothstep(0.0, minf(0.10, dur * 0.5), age)
	var rpx: float = clampf(screen_h / 1080.0, 0.72, 1.5)
	var u := _unit(ui_scale, screen_h)
	var inv: float = 1.0 / maxf(ui_scale, 0.5)
	var core: float = maxf(1.0, (2.9 if kill else 2.3) * rpx) * inv
	var shadow_w: float = core + 2.0 * rpx * inv
	var tone := HIT_TICK
	tone.a = fade
	var ink := Color(INK, 0.82 * fade)
	# Appears with a small gap, then contracts toward the hit point.
	var g: float = lerpf(3.6, 1.5, snap) * u
	var length: float = lerpf(10.5, 9.0, snap) * u
	for i in 4:
		var dir := Vector2.RIGHT.rotated(PI * 0.25 + i * PI * 0.5)
		var a: Vector2 = at + dir * g
		var b: Vector2 = at + dir * (g + length)
		cv.draw_line(a, b, ink, shadow_w, true)
		cv.draw_line(a, b, tone, core, true)


## How long a red damage number stays above the yellow hit X.
static func damage_seconds() -> float:
	return DMG_SECONDS


## Red damage popup (e.g. "-6") just above the hit X. `at` is the same snapped
## screen point as the X: the text clears the top arm of the X, rises slightly
## and fades out.
static func draw_hit_damage(cv: CanvasItem, at: Vector2, text: String, age: float,
		ui_scale: float, screen_h: float) -> void:
	if age < 0.0 or age >= DMG_SECONDS:
		return
	var left: float = DMG_SECONDS - age
	var fade: float = smoothstep(0.0, 0.20, left)
	var u := _unit(ui_scale, screen_h)
	var rise: float = 3.0 * clampf(age / DMG_SECONDS, 0.0, 1.0)
	# The X reaches about 10 reference pixels above its centre at spawn; keep
	# the text baseline above that with a small gap.
	var p := Vector2(at.x, at.y - 10.5 * u - 2.5 - rise)
	Kit.rim(cv, p, text, Color(HIT_DMG, 0.98 * fade), 10, 0.5, true)


## Reload progress as a hairline arc just outside the crosshair.
static func draw_reload(cv: CanvasItem, mid: Vector2, ring: float, k: float, ui_scale: float, screen_h: float) -> void:
	var w: Array = _hair_widths(ui_scale, screen_h)
	var core: float = w[0]
	var r: float = ring + 4.5
	cv.draw_arc(mid, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(k, 0.0, 1.0), 32, Color(INK, 0.75), core * 3.0, true)
	cv.draw_arc(mid, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(k, 0.0, 1.0), 32, Color(BASE, 0.9), core, true)