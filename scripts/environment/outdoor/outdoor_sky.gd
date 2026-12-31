class_name OutdoorSky
extends Node3D
## Sun, sky, fog and post-processing for outdoor maps, with weather presets.

const WEATHER := {
	"clear": {"sun": [-43, -128], "color": Color(1.0, 0.94, 0.84), "energy": 1.9, "ambient": 0.85,
		"zenith": Color(0.17, 0.36, 0.68), "horizon": Color(0.66, 0.76, 0.86), "clouds": 0.50,
		"fog": 0.00075, "fog_color": Color(0.66, 0.75, 0.84), "exposure": 1.25, "shadow": 1.0},
	"overcast": {"sun": [-58, -128], "color": Color(0.88, 0.92, 1.0), "energy": 0.55, "ambient": 1.25,
		"zenith": Color(0.46, 0.51, 0.57), "horizon": Color(0.66, 0.69, 0.72), "clouds": 0.86,
		"fog": 0.0017, "fog_color": Color(0.64, 0.68, 0.72), "exposure": 1.3, "shadow": 0.55},
	"sunset": {"sun": [-11, -118], "color": Color(1.0, 0.74, 0.50), "energy": 2.0, "ambient": 0.85,
		"zenith": Color(0.16, 0.33, 0.62), "horizon": Color(0.93, 0.74, 0.58), "clouds": 0.55, "tint": Color(1.0, 0.80, 0.62),
		"fog": 0.0008, "fog_color": Color(0.74, 0.68, 0.68), "exposure": 1.35, "shadow": 1.0},
	"mist": {"sun": [-30, -128], "color": Color(0.96, 0.95, 0.92), "energy": 0.8, "ambient": 1.15,
		"zenith": Color(0.58, 0.64, 0.70), "horizon": Color(0.76, 0.79, 0.81), "clouds": 0.62,
		"fog": 0.0085, "fog_color": Color(0.74, 0.78, 0.81), "exposure": 1.2, "shadow": 0.6},
	"night": {"sun": [-38, -150], "color": Color(0.62, 0.74, 1.0), "energy": 0.6, "ambient": 2.6,
		"zenith": Color(0.035, 0.055, 0.12), "horizon": Color(0.10, 0.13, 0.21), "clouds": 0.42, "tint": Color(0.16, 0.19, 0.28), "stars": 1.4,
		"fog": 0.0011, "fog_color": Color(0.06, 0.08, 0.13), "exposure": 1.55, "shadow": 0.8, "below": Color(0.03, 0.04, 0.05)},
}

var _sun := DirectionalLight3D.new()
var _environment := Environment.new()
var _sky_material := ShaderMaterial.new()
## Values of a map that replace those of the "clear" weather.
var overrides := {}


func build() -> void:
	_sun.light_angular_distance = 0.5
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 1.2
	_sun.directional_shadow_blend_splits = true
	add_child(_sun)
	_sky_material.shader = preload("res://shaders/sky.gdshader")
	_sky_material.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
	var sky := Sky.new()
	sky.sky_material = _sky_material
	# The clouds move slowly; the ambient light does not need to follow them.
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.ssao_radius = 1.6
	_environment.ssao_intensity = 1.8
	_environment.glow_intensity = 0.25
	_environment.glow_bloom = 0.02
	_environment.fog_enabled = true
	_environment.fog_light_energy = 0.85
	_environment.fog_aerial_perspective = 0.5
	_environment.adjustment_enabled = true
	_environment.adjustment_saturation = 1.18
	_environment.adjustment_contrast = 1.14
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	apply_weather("clear")


func _process(_delta: float) -> void:
	RenderingServer.global_shader_parameter_set("cloud_time", fmod(Time.get_ticks_msec() / 1000.0, 100000.0))


func apply_weather(id: String) -> void:
	var w: Dictionary = (WEATHER.get(id, WEATHER["clear"]) as Dictionary).duplicate()
	for key: String in overrides:
		if id == "clear" or key == "exposure_scale":
			w[key] = overrides[key]
	_sun.rotation_degrees = Vector3(w["sun"][0], w["sun"][1], 0)
	_sun.light_color = w["color"]
	_sun.light_energy = w["energy"]
	_sun.shadow_opacity = w["shadow"]
	_environment.ambient_light_energy = w["ambient"]
	_environment.tonemap_exposure = float(w["exposure"]) * float(w.get("exposure_scale", 1.0))
	_environment.fog_density = w["fog"]
	_environment.fog_light_color = w["fog_color"]
	_environment.fog_sky_affect = 0.85 if id == "mist" else (0.25 if id == "overcast" else 0.0)
	_sky_material.set_shader_parameter("zenith", w["zenith"])
	_sky_material.set_shader_parameter("horizon", w["horizon"])
	_sky_material.set_shader_parameter("cloud_cover", w["clouds"])
	_sky_material.set_shader_parameter("cloud_tint", w.get("tint", Color.WHITE))
	_sky_material.set_shader_parameter("stars", w.get("stars", 0.0))
	_sky_material.set_shader_parameter("below", w.get("below", Color(0.30, 0.34, 0.30)))


func apply_quality(quality: int) -> void:
	_sun.shadow_enabled = quality >= 0
	_sun.directional_shadow_max_distance = GraphicsQuality.pick([70.0, 70.0, 110.0, 160.0, 220.0], quality)
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality <= 0 \
		else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_environment.ssao_enabled = quality >= 2
	_environment.glow_enabled = quality >= 1
