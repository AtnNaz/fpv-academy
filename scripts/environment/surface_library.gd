class_name SurfaceLibrary
extends RefCounted
## Shared materials and generated textures. Everything is created once and
## cached, so identical surfaces share one material and batch together.

enum Pattern { PLAIN, PLANKS, CORRUGATED, ROOF_TILES, PLASTER, CONCRETE, BARK, BRICK, CARBON, CHEVRON,
	STRATA, FACADE, CURTAIN, BRICK_LARGE, PANELS, SLATS, PAVER }

## name: [pattern, color_a, color_b, roughness, metallic, bump, glow]
const DEFINITIONS := {
	"plaster_white": [Pattern.PLASTER, Color("e6e1d6"), Color("c9c1b0"), 0.9, 0.0, 1.0],
	"plaster_warm": [Pattern.PLASTER, Color("cfa878"), Color("b48c60"), 0.9, 0.0, 1.0],
	"wood_dark": [Pattern.PLANKS, Color("6b4a30"), Color("4a3120"), 0.75, 0.0, 1.0],
	"wood_light": [Pattern.PLANKS, Color("a88259"), Color("866340"), 0.75, 0.0, 1.0],
	"roof_red": [Pattern.ROOF_TILES, Color("9c4a34"), Color("6e3a2c"), 0.8, 0.0, 1.0],
	"roof_slate": [Pattern.ROOF_TILES, Color("4d535a"), Color("3a3f3c"), 0.7, 0.0, 1.0],
	"metal_sheet": [Pattern.CORRUGATED, Color("b9c0c4"), Color("8d7664"), 0.42, 0.65, 1.0],
	"metal_red": [Pattern.CORRUGATED, Color("a32a26"), Color("77352a"), 0.5, 0.25, 1.0],
	"steel": [Pattern.PLAIN, Color("8f979c"), Color("8f979c"), 0.45, 0.8, 0.6],
	"steel_dark": [Pattern.PLAIN, Color("2c3034"), Color("2c3034"), 0.5, 0.5, 0.6],
	"concrete": [Pattern.CONCRETE, Color("a7a59e"), Color("817f78"), 0.92, 0.0, 1.0],
	"brick": [Pattern.BRICK, Color("8e4b38"), Color("aaa294"), 0.9, 0.0, 1.0],
	"bark": [Pattern.BARK, Color("4b3a2b"), Color("84705a"), 0.95, 0.0, 1.0],
	"bark_birch": [Pattern.BARK, Color("8f8b82"), Color("dcd8cc"), 0.85, 0.0, 0.6],
	"paint_white": [Pattern.PLAIN, Color("eceae6"), Color("eceae6"), 0.55, 0.0, 0.5],
	"paint_red": [Pattern.PLAIN, Color("c8201f"), Color("c8201f"), 0.5, 0.0, 0.5],
	"paint_dark": [Pattern.PLAIN, Color("1c1e21"), Color("1c1e21"), 0.6, 0.0, 0.5],
	"gate_fabric": [Pattern.CHEVRON, Color("d21f1f"), Color("f2f0ec"), 0.75, 0.0, 0.6, 0.12],
	"gate_start": [Pattern.CHEVRON, Color("17191c"), Color("f2f0ec"), 0.75, 0.0, 0.6, 0.12],
	"asphalt": [Pattern.PLASTER, Color("4a4b4c"), Color("3a3b3d"), 0.95, 0.0, 1.0],
	"hall_floor": [Pattern.CONCRETE, Color("9b9d9e"), Color("868889"), 0.35, 0.0, 0.4],
	"hall_wall": [Pattern.CORRUGATED, Color("d7d9da"), Color("c6c8c9"), 0.6, 0.1, 0.8],
	"block_wall": [Pattern.PLASTER, Color("3a3e44"), Color("30343a"), 0.85, 0.0, 1.0],
	"container_red": [Pattern.CORRUGATED, Color("a83227"), Color("6d3a2a"), 0.6, 0.2, 1.0],
	"container_grey": [Pattern.CORRUGATED, Color("7c848a"), Color("6e5c4e"), 0.6, 0.2, 1.0],
	"container_white": [Pattern.CORRUGATED, Color("d4d2cc"), Color("8a7462"), 0.6, 0.2, 1.0],
	"container_dark": [Pattern.CORRUGATED, Color("33404d"), Color("5b4437"), 0.6, 0.2, 1.0],
	"paint_yellow": [Pattern.PLAIN, Color("d9a514"), Color("d9a514"), 0.55, 0.0, 0.5],
	"foam_red": [Pattern.PLAIN, Color("bf2a25"), Color("bf2a25"), 0.9, 0.0, 0.3],
	"foam_white": [Pattern.PLAIN, Color("e4e2dd"), Color("e4e2dd"), 0.9, 0.0, 0.3],
	"window_light": [Pattern.PLAIN, Color("dfe9f2"), Color("dfe9f2"), 0.3, 0.0, 0.0, 1.1],
	"lamp_light": [Pattern.PLAIN, Color("fff6e6"), Color("fff6e6"), 0.4, 0.0, 0.0, 3.0],
	"rock": [Pattern.PLASTER, Color("77736a"), Color("565a4a"), 0.95, 0.0, 3.0],
	"sandstone": [Pattern.STRATA, Color("a5603a"), Color("cf9a68"), 0.95, 0.0, 2.0],
	"snow": [Pattern.PLASTER, Color("e9eef4"), Color("cfdbe8"), 0.75, 0.0, 1.0],
	"ice": [Pattern.PLASTER, Color("9fc3d6"), Color("dcebf2"), 0.08, 0.1, 0.4],
	"cactus": [Pattern.PLAIN, Color("4d7040"), Color("4d7040"), 0.85, 0.0, 1.0],
	"cardboard": [Pattern.PLAIN, Color("b08a5c"), Color("b08a5c"), 0.9, 0.0, 0.6],
	"rust": [Pattern.PLASTER, Color("7a4128"), Color("4d3226"), 0.85, 0.2, 1.5],
	"net": [Pattern.PLAIN, Color("e8e8e6"), Color("e8e8e6"), 0.8, 0.0, 0.0],
	"paint_grey": [Pattern.PLAIN, Color("8a9095"), Color("8a9095"), 0.55, 0.1, 0.5],
	"paint_blue": [Pattern.PLAIN, Color("1f5fa8"), Color("1f5fa8"), 0.5, 0.0, 0.5],
	"paint_green": [Pattern.PLAIN, Color("2f7a4a"), Color("2f7a4a"), 0.6, 0.0, 0.5],
	"court_red": [Pattern.PLASTER, Color("a5452f"), Color("93402e"), 0.9, 0.0, 0.5],
	"court_green": [Pattern.PLASTER, Color("2f6b4c"), Color("2a5f45"), 0.9, 0.0, 0.5],
	"lawn": [Pattern.PLASTER, Color("4f7030"), Color("67853a"), 0.95, 0.0, 6.0],
	"tank": [Pattern.PLAIN, Color("d3dcdf"), Color("d3dcdf"), 0.18, 0.0, 0.1],
	"wood_red": [Pattern.PLANKS, Color("8e2c20"), Color("6e2219"), 0.8, 0.0, 1.0],
	"hay": [Pattern.PLASTER, Color("c9a24c"), Color("a37f34"), 0.95, 0.0, 3.0],
	"plant": [Pattern.PLAIN, Color("4c7a2c"), Color("4c7a2c"), 0.85, 0.0, 0.3],
	"petal": [Pattern.PLAIN, Color("f0b414"), Color("f0b414"), 0.8, 0.0, 0.3],
	"marble": [Pattern.PLASTER, Color("d9d0bd"), Color("b3a68d"), 0.7, 0.0, 1.5],
	"limestone": [Pattern.BRICK_LARGE, Color("c3ad86"), Color("8f7d5e"), 0.92, 0.0, 1.4],
	"panel_dark": [Pattern.PANELS, Color("3e4146"), Color("2a2c31"), 0.5, 0.15, 0.6],
	"panel_grey": [Pattern.PANELS, Color("7f8894"), Color("666b72"), 0.55, 0.1, 0.6],
	"panel_brown": [Pattern.SLATS, Color("6c4433"), Color("3d251b"), 0.55, 0.0, 0.6],
	"panel_green": [Pattern.PANELS, Color("136a58"), Color("0d443a"), 0.5, 0.05, 0.6],
	"panel_cream": [Pattern.PANELS, Color("c3b78e"), Color("8f8667"), 0.6, 0.0, 0.6],
	"paint_cyan": [Pattern.PLAIN, Color("2f9fce"), Color("2f9fce"), 0.6, 0.0, 0.4],
	"panel_sage": [Pattern.PANELS, Color("9ba07f"), Color("6f7359"), 0.7, 0.0, 0.4],
	"fin_dark": [Pattern.PLAIN, Color("5f5e59"), Color("5f5e59"), 0.55, 0.1, 0.3],
	"sedum": [Pattern.PLASTER, Color("5c4a33"), Color("6f7a3e"), 0.95, 0.0, 8.0],
	"skylight": [Pattern.PLAIN, Color("9fc0c4"), Color("9fc0c4"), 0.12, 0.35, 0.1],
	"louvre": [Pattern.PLAIN, Color("c9a32c"), Color("c9a32c"), 0.5, 0.1, 0.4],
	"louvre_dark": [Pattern.PLAIN, Color("7e6428"), Color("7e6428"), 0.55, 0.1, 0.4],
	"alu": [Pattern.PLAIN, Color("8f9399"), Color("8f9399"), 0.42, 0.45, 0.3],
	"alu_light": [Pattern.PLAIN, Color("c9ccd0"), Color("c9ccd0"), 0.4, 0.3, 0.3],
	"sign_white": [Pattern.PLAIN, Color("e6e8ea"), Color("e6e8ea"), 0.4, 0.1, 0.1, 0.22],
	"roof_white": [Pattern.CORRUGATED, Color("e9ebec"), Color("d4d7d9"), 0.5, 0.1, 0.5],
	"alu_dark": [Pattern.PLAIN, Color("5a5d62"), Color("5a5d62"), 0.5, 0.3, 0.3],
	"blind": [Pattern.PLAIN, Color("b9b4a4"), Color("b9b4a4"), 0.35, 0.0, 0.2],
	"granite": [Pattern.PLASTER, Color("9a9c9e"), Color("7e8082"), 0.6, 0.0, 0.5],
	"granite_black": [Pattern.PLASTER, Color("1a1b1e"), Color("26282c"), 0.18, 0.1, 0.2],
	"paver": [Pattern.PAVER, Color("9a8f84"), Color("776d64"), 0.92, 0.0, 1.0],
	"screed": [Pattern.PLASTER, Color("a99d91"), Color("8d8379"), 0.92, 0.0, 0.6],
	"hedge": [Pattern.PLASTER, Color("2c4a26"), Color("46632f"), 0.95, 0.0, 9.0],
	"turf_light": [Pattern.PLASTER, Color("4f8a3c"), Color("5b9646"), 0.95, 0.0, 3.0],
	"turf_dark": [Pattern.PLASTER, Color("2c5b3c"), Color("356845"), 0.95, 0.0, 3.0],
	"rubber_red": [Pattern.PLASTER, Color("7c2f2c"), Color("6a2623"), 0.95, 0.0, 1.0],
	"court_sage": [Pattern.PLASTER, Color("6f8d7c"), Color("66816f"), 0.85, 0.0, 0.5],
	"court_wine": [Pattern.PLASTER, Color("8e3a41"), Color("7f343a"), 0.85, 0.0, 0.5],
	"fence_green": [Pattern.PLAIN, Color("1f5a45"), Color("1f5a45"), 0.5, 0.2, 0.3],
	"trailer": [Pattern.PLAIN, Color("e6e4df"), Color("e6e4df"), 0.45, 0.0, 0.3],
	"window_warm": [Pattern.PLAIN, Color("ffcf8a"), Color("ffcf8a"), 0.3, 0.0, 0.0, 1.0],
	"sign_light": [Pattern.PLAIN, Color("ffb347"), Color("ffb347"), 0.4, 0.0, 0.0, 2.0],
	"flood_light": [Pattern.PLAIN, Color("fffaf0"), Color("fffaf0"), 0.3, 0.0, 0.0, 5.0],
	"neon_red": [Pattern.PLAIN, Color("ff2a1c"), Color("ff2a1c"), 0.4, 0.0, 0.0, 3.0],
	"neon_white": [Pattern.PLAIN, Color("eef4ff"), Color("eef4ff"), 0.4, 0.0, 0.0, 2.5],
	"signal_green": [Pattern.PLAIN, Color("27d06a"), Color("27d06a"), 0.4, 0.0, 0.0, 2.0],
	"car_red": [Pattern.PLAIN, Color("a81a1a"), Color("a81a1a"), 0.22, 0.25, 0.1],
	"car_white": [Pattern.PLAIN, Color("e4e5e6"), Color("e4e5e6"), 0.22, 0.05, 0.1],
	"car_black": [Pattern.PLAIN, Color("16181b"), Color("16181b"), 0.2, 0.3, 0.1],
	"car_silver": [Pattern.PLAIN, Color("9aa1a7"), Color("9aa1a7"), 0.25, 0.7, 0.1],
	"car_blue": [Pattern.PLAIN, Color("1f4678"), Color("1f4678"), 0.22, 0.3, 0.1],
	"car_yellow": [Pattern.PLAIN, Color("e0a61a"), Color("e0a61a"), 0.25, 0.1, 0.1],
	"box_red": [Pattern.PLASTER, Color("a83227"), Color("6d3a2a"), 0.6, 0.15, 0.6],
	"box_grey": [Pattern.PLASTER, Color("7c848a"), Color("6e5c4e"), 0.6, 0.15, 0.6],
	"box_white": [Pattern.PLASTER, Color("d4d2cc"), Color("8a7462"), 0.6, 0.15, 0.6],
	"box_dark": [Pattern.PLASTER, Color("33404d"), Color("5b4437"), 0.6, 0.15, 0.6],
	"box_blue": [Pattern.PLASTER, Color("2a5f94"), Color("5b4437"), 0.6, 0.15, 0.6],
	"front_brick": [Pattern.FACADE, Color("94594a"), Color("e8e2d6"), 0.9, 0.0, 1.0],
	"front_cream": [Pattern.FACADE, Color("d8c8a8"), Color("f2efe8"), 0.9, 0.0, 1.0],
	"front_grey": [Pattern.FACADE, Color("9b9fa3"), Color("2f3439"), 0.85, 0.0, 1.0],
	"front_white": [Pattern.FACADE, Color("e3e1dc"), Color("3a3f45"), 0.85, 0.0, 1.0],
	"front_red": [Pattern.FACADE, Color("b0432f"), Color("f0ece4"), 0.85, 0.0, 1.0],
	"front_glass": [Pattern.CURTAIN, Color("4b5d6e"), Color("22272d"), 0.4, 0.3, 0.6],
	"front_glass_blue": [Pattern.CURTAIN, Color("3f6f93"), Color("c9ced2"), 0.4, 0.3, 0.6],
	"carbon": [Pattern.CARBON, Color("17181a"), Color("34373b"), 0.4, 0.1, 0.3],
	"plastic_white": [Pattern.PLAIN, Color("e6e6e3"), Color("e6e6e3"), 0.35, 0.0, 0.2],
	"plastic_yellow": [Pattern.PLAIN, Color("f2b81c"), Color("f2b81c"), 0.35, 0.0, 0.2],
	"plastic_orange": [Pattern.PLAIN, Color("ee6a1e"), Color("ee6a1e"), 0.35, 0.0, 0.2],
	"plastic_green": [Pattern.PLAIN, Color("2f9a4c"), Color("2f9a4c"), 0.35, 0.0, 0.2],
	"plastic_cyan": [Pattern.PLAIN, Color("1fb2c9"), Color("1fb2c9"), 0.35, 0.0, 0.2],
	"plastic_purple": [Pattern.PLAIN, Color("6f3cc0"), Color("6f3cc0"), 0.35, 0.0, 0.2],
	"plastic_pink": [Pattern.PLAIN, Color("e0528f"), Color("e0528f"), 0.35, 0.0, 0.2],
	"motor_green": [Pattern.PLAIN, Color("2f8a4a"), Color("2f8a4a"), 0.28, 0.85, 0.2],
	"motor_cyan": [Pattern.PLAIN, Color("1f96ac"), Color("1f96ac"), 0.28, 0.85, 0.2],
	"motor_purple": [Pattern.PLAIN, Color("6338ab"), Color("6338ab"), 0.28, 0.85, 0.2],
	"motor_pink": [Pattern.PLAIN, Color("c04a7e"), Color("c04a7e"), 0.28, 0.85, 0.2],
	"plastic_blue": [Pattern.PLAIN, Color("2467c4"), Color("2467c4"), 0.35, 0.0, 0.2],
	"motor_white": [Pattern.PLAIN, Color("c9ccd0"), Color("c9ccd0"), 0.28, 0.85, 0.2],
	"motor_yellow": [Pattern.PLAIN, Color("c99a1a"), Color("c99a1a"), 0.28, 0.85, 0.2],
	"motor_orange": [Pattern.PLAIN, Color("c95a1c"), Color("c95a1c"), 0.28, 0.85, 0.2],
	"motor_blue": [Pattern.PLAIN, Color("2a5fb0"), Color("2a5fb0"), 0.28, 0.85, 0.2],
	"motor_black": [Pattern.PLAIN, Color("26282c"), Color("26282c"), 0.3, 0.8, 0.2],
	"rubber": [Pattern.PLAIN, Color("191a1c"), Color("191a1c"), 0.85, 0.0, 0.3],
	"copper": [Pattern.PLAIN, Color("c4703a"), Color("c4703a"), 0.35, 0.9, 0.2],
	"gold": [Pattern.PLAIN, Color("d8a640"), Color("d8a640"), 0.32, 0.95, 0.2],
	"gilt": [Pattern.PLAIN, Color("d9ac42"), Color("d9ac42"), 0.36, 0.72, 0.15],
	"pcb": [Pattern.PLAIN, Color("123d2c"), Color("123d2c"), 0.45, 0.0, 0.2],
	"wire_red": [Pattern.PLAIN, Color("b51512"), Color("b51512"), 0.4, 0.0, 0.2],
	"plastic_red": [Pattern.PLAIN, Color("d11a1a"), Color("d11a1a"), 0.35, 0.0, 0.2],
	"plastic_black": [Pattern.PLAIN, Color("111214"), Color("111214"), 0.45, 0.0, 0.2],
	"battery_wrap": [Pattern.PLAIN, Color("24272c"), Color("24272c"), 0.38, 0.0, 0.2],
	"motor_red": [Pattern.PLAIN, Color("b3261f"), Color("b3261f"), 0.28, 0.85, 0.2],
}

## Materials a map uses in place of these while it builds something (name -> Material).
static var replacements := {}
static var _materials := {}
static var _textures := {}


static var _night := 0.0


## Lights windows and illuminated gates.
static func set_night(on: bool) -> void:
	_night = 1.0 if on else 0.0
	for material_name: String in _materials:
		_apply_night(material_name, _materials[material_name])


static func _apply_night(material_name: String, material: Material) -> void:
	if material is ShaderMaterial and DEFINITIONS.has(material_name):
		if DEFINITIONS[material_name][0] in [Pattern.FACADE, Pattern.CURTAIN]:
			material.set_shader_parameter("night", _night)
		elif DEFINITIONS[material_name][0] == Pattern.CHEVRON:
			material.set_shader_parameter("glow", 1.1 if _night > 0.0 else 0.12)


static func clear() -> void:
	_materials.clear()
	_textures.clear()


static func get_material(material_name: String) -> Material:
	if replacements.has(material_name):
		return replacements[material_name]
	if _materials.has(material_name):
		return _materials[material_name]
	var material: Material
	match material_name:
		"glass":
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.05, 0.075, 0.09)
			glass.roughness = 0.06
			glass.metallic = 0.4
			glass.metallic_specular = 0.9
			material = glass
		"lens":
			var lens := StandardMaterial3D.new()
			lens.albedo_color = Color(0.02, 0.02, 0.05)
			lens.roughness = 0.03
			lens.clearcoat_enabled = true
			material = lens
		"flag_red", "flag_white", "flag_blue":
			var cloth := ShaderMaterial.new()
			cloth.shader = preload("res://shaders/flag.gdshader")
			cloth.set_shader_parameter("color", {"flag_red": Color("d0101f"), "flag_white": Color("f4f4f2"), "flag_blue": Color("2347a6")}[material_name])
			material = cloth
		"fence_net", "fence_panel":
			var net := ShaderMaterial.new()
			net.shader = preload("res://shaders/fence.gdshader")
			net.set_shader_parameter("panel", material_name == "fence_panel")
			material = net
		"led_red", "led_green", "led_blue", "led_white":
			var led := StandardMaterial3D.new()
			var glow: Color = {"led_red": Color(1, 0.08, 0.03), "led_green": Color(0.05, 1, 0.25), "led_blue": Color(0.08, 0.3, 1),
				"led_white": Color(0.9, 0.95, 1)}[material_name]
			led.albedo_color = glow
			led.emission_enabled = true
			led.emission = glow
			led.emission_energy_multiplier = 4.0
			material = led
		_:
			var d: Array = DEFINITIONS[material_name]
			var shader := ShaderMaterial.new()
			shader.shader = preload("res://shaders/surface.gdshader")
			shader.set_shader_parameter("pattern", d[0])
			shader.set_shader_parameter("color_a", d[1])
			shader.set_shader_parameter("color_b", d[2])
			shader.set_shader_parameter("base_roughness", d[3])
			shader.set_shader_parameter("base_metallic", d[4])
			shader.set_shader_parameter("bump", d[5])
			shader.set_shader_parameter("glow", d[6] if d.size() > 6 else 0.0)
			shader.set_shader_parameter("noise_tex", get_noise())
			material = shader
	_materials[material_name] = material
	_apply_night(material_name, material)
	return material


## Tileable noise. r = broad clouds, g = fine fractal, b = cells (stones).
static func get_noise() -> ImageTexture:
	if _textures.has("noise"):
		return _textures["noise"]
	const SIZE := 256
	var channels: Array[PackedByteArray] = []
	for i in 3:
		var noise := FastNoiseLite.new()
		noise.seed = 11 + i * 7
		if i == 2:
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			noise.frequency = 0.055
			noise.fractal_octaves = 1
		else:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.012 if i == 0 else 0.04
			noise.fractal_octaves = 5
		var image := noise.get_seamless_image(SIZE, SIZE, false, false, 0.2, true)
		image.convert(Image.FORMAT_L8)
		channels.append(image.get_data())
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 3)
	for i in SIZE * SIZE:
		data[i * 3] = channels[0][i]
		data[i * 3 + 1] = channels[1][i]
		data[i * 3 + 2] = channels[2][i]
	var combined := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, data)
	combined.generate_mipmaps()
	_textures["noise"] = ImageTexture.create_from_image(combined)
	return _textures["noise"]
