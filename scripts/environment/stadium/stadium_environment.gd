class_name StadiumEnvironment
extends OutdoorEnvironment
## Race arena under floodlights: stands on all sides, light towers, a paddock.

var _floods: Array[SpotLight3D] = []


func _build_structures() -> void:
	add_pad()
	var kit := MeshKit.new()
	for x in range(-3, 4):
		_stand(kit, Vector3(x * 13.0, 0, 43), 0.0)
		_stand(kit, Vector3(x * 13.0, 0, -43), 180.0)
	for z in range(-1, 2):
		_stand(kit, Vector3(64, 0, z * 13.0), 90.0)
		_stand(kit, Vector3(-64, 0, z * 13.0), -90.0)
	# Illuminated boards around the field.
	for i in 30:
		for s: float in [-1.0, 1.0]:
			_board(kit, Transform3D(Basis.IDENTITY, Vector3(-52.2 + i * 3.6, 0, s * 36.0)), i)
			if i < 18:
				_board(kit, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * 56.0, 0, -30.6 + i * 3.6)), i)
	for s: float in [-1.0, 1.0]:
		var sign := Label3D.new()
		sign.text = "FPV AKADEMİ        FPV AKADEMİ        FPV AKADEMİ"
		sign.font = UIStyle.bold()
		sign.font_size = 110
		sign.pixel_size = 0.0075
		sign.outline_size = 0
		sign.transform = Transform3D(Basis(Vector3.UP, 0.0 if s < 0 else PI), Vector3(0, 0.62, s * 35.9))
		add_child(sign)
	_start_truss(kit)
	kit.attach(self)
	for t: Array in [[-38, 60], [38, 60], [-38, -60], [38, -60], [80, 28], [80, -28], [-80, 28], [-80, -28]]:
		_flood(Vector3(t[0], 0, t[1]))
	props.put_at("billboard", Vector3(0, 0, -64), 180.0, "", 2.1)
	# Paddock behind the south stand.
	for i in 6:
		props.put_at("van", Vector3(-24 + i * 6.5, 0, 74), 8.0 * (i % 2), ["car_red", "car_white", "car_black"][i % 3])
		props.put_at("car", Vector3(-22 + i * 5.0, 0, 86), 180.0, ["car_silver", "car_blue", "car_white", "car_red"][i % 4])
	for i in 5:
		props.put_at("street_lamp", Vector3(-30 + i * 17.0, 0, 81), 0.0)
		add_night_lamp(Vector3(-30 + i * 17.0, 7.4, 79.2), 20.0, 4.0)
	add_night_lamp(Vector3(0, 13, -57), 24.0, 6.0, Color.WHITE)
	for i in 4:
		props.put_at("truck", Vector3(34 + i * 6.0, 0, 78), 0.0, ["car_red", "car_black"][i % 2])


func _stand(kit: MeshKit, where: Vector3, heading: float) -> void:
	props.put_at("grandstand", where, heading)
	kit.box(mat("concrete"), Transform3D(Basis(Vector3.UP, deg_to_rad(heading)), where + Basis(Vector3.UP, deg_to_rad(heading)) * Vector3(0, -0.03, 3.0)), Vector3(13, 0.12, 10.5), 0.0, true)


func _board(kit: MeshKit, x: Transform3D, i: int) -> void:
	kit.box(mat("paint_dark"), x * at(0, 0.55, 0), Vector3(3.5, 1.0, 0.14), 0.02, true)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("neon_red" if i % 2 == 0 else "neon_white"), x * at(0, 0.12, s * 0.08), Vector3(3.4, 0.06, 0.02), 0.0)
		kit.box(mat("neon_red" if i % 2 == 0 else "neon_white"), x * at(0, 1.0, s * 0.08), Vector3(3.4, 0.06, 0.02), 0.0)


## Lattice bridge over the start line.
func _start_truss(kit: MeshKit) -> void:
	var g: Array = data["gates"][0]["position"]
	var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(data["gates"][0]["heading_deg"])), Vector3(g[0], 0, g[1]))
	for s: float in [-1.0, 1.0]:
		for dx: float in [-0.35, 0.35]:
			for dz: float in [-0.35, 0.35]:
				kit.rod(mat("steel"), turn * Vector3(s * 7.0 + dx, 0, dz), turn * Vector3(s * 7.0 + dx, 8.6, dz), 0.04, 6)
		for k in 11:
			kit.rod(mat("steel"), turn * Vector3(s * 7.0 - 0.35, k * 0.78, 0.35), turn * Vector3(s * 7.0 + 0.35, (k + 1) * 0.78, 0.35), 0.025, 5)
			kit.rod(mat("steel"), turn * Vector3(s * 7.0 + 0.35, k * 0.78, -0.35), turn * Vector3(s * 7.0 - 0.35, (k + 1) * 0.78, -0.35), 0.025, 5)
		kit.solid(turn * at(s * 7.0, 4.3, 0), Vector3(0.8, 8.6, 0.8))
	kit.box(mat("paint_dark"), turn * at(0, 7.6, 0), Vector3(14.8, 1.6, 0.8), 0.04, true)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("neon_red"), turn * at(0, 8.35, s * 0.42), Vector3(14.4, 0.07, 0.03), 0.0)
		kit.box(mat("neon_red"), turn * at(0, 6.85, s * 0.42), Vector3(14.4, 0.07, 0.03), 0.0)
		var sign := Label3D.new()
		sign.text = "FPV AKADEMİ"
		sign.font = UIStyle.bold()
		sign.font_size = 160
		sign.pixel_size = 0.0075
		sign.outline_size = 0
		sign.transform = turn * Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3(0, 7.6, s * 0.43))
		add_child(sign)


func _flood(where: Vector3) -> void:
	var to := -where.normalized()
	props.put_at("flood_tower", where, rad_to_deg(atan2(-to.x, -to.z)))
	var lamp := SpotLight3D.new()
	add_child(lamp)
	lamp.position = where + Vector3.UP * 22.0 + to * 1.6
	lamp.look_at(Vector3(where.x * 0.28, 0, where.z * 0.28))
	lamp.spot_range = 130.0
	lamp.spot_angle = 46.0
	lamp.spot_attenuation = 0.6
	lamp.light_energy = 9.0
	lamp.light_color = Color(0.96, 0.98, 1.0)
	lamp.shadow_enabled = where.x < 0.0 and absf(where.z) > 40.0
	lamp.set_meta("allowed", true)
	_floods.append(lamp)


func apply_weather(id: String) -> void:
	super(id)
	for lamp in _floods:
		lamp.visible = _is_night


func apply_quality(quality: int) -> void:
	super(quality)
	for lamp in _floods:
		lamp.shadow_enabled = quality >= 2 and lamp.position.x < 0.0 and absf(lamp.position.z) > 40.0
