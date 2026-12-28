class_name Daylight3D
extends Node3D
## Sun, sky, haze and colour of the picture for a time of day, region and weather. Shared by View3D and the model lab.

## Lit like a film: one hard key light from the side, little light from the sky, so that shade is really dark, and mist for
## the light to fall into. Lamps and fires do the rest (see Scenery3D and the map generators: every lamp has a thing it
## comes from).
## yaw / pitch of the sun, its colour and strength; colours of the sky dome (they make the ambient light and what wet
## ground mirrors): top, horizon, ground; a: ambient strength; agx: contrast of the tone curve; exp: exposure; sat, con: saturation, contrast;
## dark: what is left of the picture outside the field of view; cloud: how much the shade of passing clouds takes away;
## fog: how thick the mist on the ground is, fogc: its colour; vig: how dark the corners are; lamps: strength of Lamps3D; sunfog: how much
## the sun lights the mist.
const LOOK := {
	"morning": {"yaw": -58.0, "pitch": -32.0, "sun": Color(1.0, 0.85, 0.64), "e": 3.5, "top": Color(0.28, 0.39, 0.52), "hor": Color(0.43, 0.52, 0.59),
		"gnd": Color(0.18, 0.18, 0.17), "a": 1.6, "agx": 1.12, "exp": 1.22, "sat": 1.17, "con": 1.06, "dark": Color(0.5, 0.51, 0.55), "soft": 0.8,
		"cloud": 0.5, "fog": 0.17, "fogc": Color(0.58, 0.73, 0.86), "vig": 0.62, "lamps": 0.7, "sunfog": 0.95},
	"dusk": {"yaw": -62.0, "pitch": -24.0, "sun": Color(1.0, 0.68, 0.44), "e": 3.1, "top": Color(0.25, 0.31, 0.48), "hor": Color(0.43, 0.42, 0.52),
		"gnd": Color(0.17, 0.16, 0.18), "a": 1.85, "agx": 1.12, "exp": 1.2, "sat": 1.08, "con": 1.04, "dark": Color(0.48, 0.5, 0.58), "soft": 1.0,
		"cloud": 0.42, "fog": 0.21, "fogc": Color(0.6, 0.68, 0.88), "vig": 0.64, "lamps": 1.0, "sunfog": 0.6},
	"night": {"yaw": -50.0, "pitch": -46.0, "sun": Color(0.55, 0.7, 1.0), "e": 0.36, "top": Color(0.1, 0.135, 0.215), "hor": Color(0.12, 0.145, 0.2),
		"gnd": Color(0.05, 0.055, 0.075), "a": 1.5, "agx": 1.12, "exp": 1.9, "sat": 1.0, "con": 1.02, "dark": Color(0.4, 0.45, 0.55), "soft": 0.8,
		"cloud": 0.5, "fog": 0.2, "fogc": Color(0.7, 0.78, 0.9), "vig": 0.68, "lamps": 1.0, "sunfog": 1.6},
}

static var _film: ImageTexture3D = null

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var look := {}             # what is shown now
var town := false
var hub := false
var rain := 0.0
var mist := 0.0
var bolt := 0.0
var bank: FogVolume        # the ground fog round the camera (not at the lowest quality; see also `lie` in veil.gdshader)
var bank_mat: ShaderMaterial


func setup(tod: String, town_: bool, hub_: bool) -> void:
	town = town_
	hub = hub_
	var we := WorldEnvironment.new()
	env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 0.0
	sky_mat.use_debanding = false
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.95
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_scale = 1.8
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.2
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.12
	env.adjustment_enabled = true
	env.volumetric_fog_density = 0.0               # all of it is in the bank below: air up at the camera stays clear
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_detail_spread = 0.5
	env.volumetric_fog_ambient_inject = 0.28
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_temporal_reprojection_amount = 0.9
	env.adjustment_color_correction = film()
	we.environment = env
	bank = FogVolume.new()
	bank.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	bank.size = Vector3(84, 8, 84)
	bank_mat = ShaderMaterial.new()
	bank_mat.shader = load("res://shaders/hd/fogbank.gdshader")
	bank_mat.set_shader_parameter("noise_tex", Mats.tex("noise"))
	bank.material = bank_mat
	add_child(bank)
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 52.0
	sun.directional_shadow_fade_start = 0.95
	# Thin corrugated sheets sit only a few centimetres above the boards: a large normal bias
	# shifts the soft-shadow lookup through them and breaks the shading into dark bars.
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 0.3
	sun.shadow_blur = 1.0
	add_child(sun)
	look = LOOK.get(tod, LOOK.dusk).duplicate()
	if town:
		look.cloud *= 0.55      # the shade of clouds looks like dirt on snow
	if hub:              # the sun is nearly down: the camp's own lights count
		for key in look:
			look[key] = lerp(LOOK.dusk[key], LOOK.night[key], 0.5)
		look.merge({"pitch": -27.0, "a": 1.3, "e": 1.3, "exp": 1.3, "sat": 1.1, "con": 1.04, "cloud": 0.35, "fog": 0.13}, true)
	apply()


## The film the picture is printed on (a colour table for the whole picture): shade leans to blue-green, light to amber, the
## yellow in grass and leaves is calmed down, and reds stay what they are.
static func film() -> ImageTexture3D:
	if _film:
		return _film
	const N := 25
	var im: Array[Image] = []
	for bi in N:
		var data := PackedByteArray()
		data.resize(N * N * 3)
		for gi in N:
			for ri in N:
				var c := Color(float(ri) / (N - 1), float(gi) / (N - 1), float(bi) / (N - 1))
				var w := smoothstep(0.10, 0.17, c.h) * smoothstep(0.42, 0.26, c.h)          # yellow green to green
				c = Color.from_hsv(fposmod(c.h + 0.022 * w, 1.0), c.s * (1.0 - 0.26 * w), c.v * (1.0 - 0.05 * w))
				var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				var lo := pow(1.0 - l, 2.4)
				var hi := smoothstep(0.4, 1.0, l)
				var o := Vector3(c.r * (1.0 - 0.13 * lo + 0.04 * hi), c.g * (1.0 - 0.015 * lo + 0.008 * hi), c.b * (1.0 + 0.10 * lo - 0.07 * hi))
				o += Vector3(0.0, 0.005, 0.009) * lo
				var i := (gi * N + ri) * 3
				for k in 3:
					data[i + k] = int(clampf(o[k], 0.0, 1.0) * 255.0 + 0.5)
		im.append(Image.create_from_data(N, N, false, Image.FORMAT_RGB8, data))
	_film = ImageTexture3D.new()
	_film.create(Image.FORMAT_RGB8, N, N, N, false, im)
	return _film


## mid: the spot of the ground in the middle of the picture; eye: where the player is (m).
func follow(mid: Vector3, eye: Vector2) -> void:
	bank.position = Vector3(mid.x, 4.0, mid.z)
	bank_mat.set_shader_parameter("eye", eye)


## How thick the mist on the ground is now, and what it looks like where nothing but the sky lights it.
func mist_now() -> float:
	return float(look.fog) * lerpf(1.0, 0.6, rain) * (1.0 + 0.9 * mist)


func mist_flat() -> Vector3:
	var c: Color = (look.fogc as Color) * ((look.hor as Color).v * 0.3)
	return Vector3(c.r, c.g, c.b)


func blend(a: String, b: String, k: float) -> void:
	for key in LOOK[a]:
		look[key] = lerp(LOOK[a][key], LOOK[b][key], k)
	apply()


func apply() -> void:
	var cold := 1.0 if town else 0.0
	sun.rotation_degrees = Vector3(look.pitch, look.yaw, 0)
	var grey := Color(0.72, 0.8, 0.92)
	sun.light_color = (look.sun as Color).lerp(grey, rain * 0.75).lerp(Color(0.9, 0.95, 1.0), cold * 0.2).lerp(Color(0.8, 0.88, 1.0), bolt)
	var dark := clampf(1.4 - look.e, 0.0, 1.0)         # by night rain takes less: there is little left to take
	sun.light_energy = look.e * lerpf(1.0, lerpf(0.5, 0.75, dark), rain) * lerpf(1.0, 0.82, cold) + bolt * 7.0
	sun.light_angular_distance = look.soft * lerpf(1.0, 3.0, rain) * lerpf(1.0, 0.5, cold)      # (wide: thin shadows of posts get speckled)
	if Game.quality == 0:
		sun.light_angular_distance = 0.0
	sun.light_volumetric_fog_energy = look.sunfog
	var dim := lerpf(1.0, lerpf(1.02, 1.08, dark), rain)
	# (snow takes the colour of the sky as it is: over the town the sky is greyer)
	sky_mat.sky_top_color = (look.top as Color).lerp(grey * (look.top as Color).v, maxf(rain * 0.6, cold * 0.45)) * dim
	sky_mat.sky_horizon_color = (look.hor as Color).lerp(grey * (look.hor as Color).v, maxf(rain * 0.7, cold * 0.45)) * dim
	sky_mat.ground_horizon_color = (look.hor as Color).lerp(look.gnd, 0.6) * dim
	sky_mat.ground_bottom_color = (look.gnd as Color).lerp(Color(0.3, 0.33, 0.38) * (look.top as Color).v * 1.4, cold * 0.7)
	env.background_energy_multiplier = look.a * lerpf(1.0, 0.8, cold) + bolt * 1.1      # this, not ambient_light_energy, scales light from the sky
	env.tonemap_agx_contrast = look.agx
	env.tonemap_exposure = look.exp * lerpf(1.0, 0.62, cold) * lerpf(1.0, 1.1, rain) * lerpf(1.0, 0.68, smoothstep(0.3, 1.0, mist))      # snow is bright enough
	Mats.xray_gain(1.0 / env.tonemap_exposure)
	Mats.rim(Color(0.6, 0.78, 1.0).lerp(look.sun, 0.25) * (0.55 / env.tonemap_exposure))
	env.adjustment_saturation = look.sat * lerpf(1.0, 0.86, rain) * (1.0 - 0.28 * cold * dark)      # snow under a blue moon is blue enough
	env.adjustment_contrast = look.con
	env.fog_enabled = rain > 0.01 or mist > 0.01
	env.fog_light_color = Color(0.32, 0.37, 0.43).lerp(Color(0.78, 0.8, 0.8), mist * (1.0 - rain * 0.7)) * (0.35 + 0.65 * (look.hor as Color).v)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_density = 0.004 * rain
	env.fog_height = 0.9
	env.fog_height_density = (0.04 if town else 0.11) * mist
	env.volumetric_fog_enabled = Game.quality > 0
	bank.visible = env.volumetric_fog_enabled
	bank_mat.set_shader_parameter("density", mist_now())
	bank_mat.set_shader_parameter("tone", (look.fogc as Color).lerp(grey, rain * 0.6))
