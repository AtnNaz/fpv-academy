class_name DroneLibrary
extends RefCounted
## Drone presets plus the user's workshop changes, combined into a DroneConfig.
##
## A preset holds fixed properties and default "tuning" values. The workshop only
## edits tuning; build() derives mass, inertia, thrust, power and drag from it, so
## every change reaches the simulation.

const PRESETS: Array[String] = ["micro", "nano", "trainer", "toothpick", "light", "cinewhoop", "freestyle", "racing",
	"longrange", "scout", "rescue", "speed", "cinelift", "cargo", "sprayer"]

const PROP_COLORS: Array[String] = ["prop_front", "prop_rear"]

## LiPo packs weigh roughly this much per watt-hour.
const BATTERY_G_PER_WH := 7.4
const CELL_NOMINAL_V := 3.7
## Blade count -> [static thrust, drag torque and power, rotor inertia], 3 blades = 1.
const BLADES := { 2: [0.88, 0.84, 0.72], 3: [1.0, 1.0, 1.0], 4: [1.09, 1.17, 1.28] }

## Where workshop changes are kept; the tests use a folder of their own.
static var user_dir := "user://drones/"
static var _presets := {}
static var _frames := {}
static var _tunings := {}


static func get_preset(id: String) -> Dictionary:
	if not _presets.has(id):
		if DroneDesign.is_design(id):
			var design := DroneDesign.load_design(id)
			_presets[id] = DroneDesign.make_preset(design) if not design.is_empty() else get_preset("freestyle")
		else:
			_presets[id] = SaveManager.load_json("res://data/drones/%s.json" % id)
			# Propeller colours are chosen by the user; empty means the drone's own.
			for key in PROP_COLORS:
				_presets[id]["tuning"][key] = ""
	return _presets[id]


## Built-in drones followed by the user's own designs.
static func get_all() -> Array[String]:
	return PRESETS + DroneDesign.list()


static func has(id: String) -> bool:
	return id in PRESETS or (DroneDesign.is_design(id) and FileAccess.file_exists(user_dir + id.validate_filename() + ".json"))


## Drops what is cached about a drone after its file has changed.
static func forget(id: String) -> void:
	_presets.erase(id)
	_tunings.erase(id)


static func get_frame(id: String) -> Dictionary:
	if _frames.is_empty():
		_frames = SaveManager.load_json("res://data/drones/frames.json")
	return _frames[id]


## The preset's defaults overlaid with saved changes. Returns the shared copy.
static func get_tuning(id: String) -> Dictionary:
	if DroneDesign.is_design(id):
		return get_preset(id)["tuning"]
	if not _tunings.has(id):
		var tuning: Dictionary = (get_preset(id)["tuning"] as Dictionary).duplicate()
		var saved := SaveManager.load_json(user_dir + id + ".json")
		for key: String in saved:
			if tuning.has(key) and (saved[key] is String) == (tuning[key] is String):
				tuning[key] = saved[key]
		for key in PROP_COLORS:
			if not tuning[key] in DroneDesign.COLORS:
				tuning[key] = ""
		if not tuning["frame"] in get_preset(id)["frames"]:
			tuning["frame"] = get_preset(id)["tuning"]["frame"]
		_tunings[id] = tuning
	return _tunings[id]


static func save_tuning(id: String) -> void:
	if DroneDesign.is_design(id):
		var design := DroneDesign.load_design(id)
		for key: String in design.get("tuning", {}):
			design["tuning"][key] = get_tuning(id)[key]
		if not design.is_empty():
			DroneDesign.save_design(design)
		return
	SaveManager.save_json(user_dir + id + ".json", get_tuning(id))


## Whether anything about this drone differs from how it came.
static func is_changed(id: String) -> bool:
	var tuning := get_tuning(id)
	var original: Dictionary = get_preset(id)["tuning"]
	var keys := original.keys()
	if DroneDesign.is_design(id):
		var design := DroneDesign.load_design(id)
		if design.is_empty():
			return false
		original = get_preset(DroneDesign.get_base(design["frame"]))["tuning"]
		keys = design["tuning"].keys()
	for key: String in keys:
		if original[key] is String:
			if tuning[key] != original[key]:
				return true
		elif not is_equal_approx(float(tuning[key]), float(original[key])):
			return true
	return false


static func reset_tuning(id: String) -> void:
	if DroneDesign.is_design(id):
		var design := DroneDesign.load_design(id)
		var usual: Dictionary = get_preset(DroneDesign.get_base(design["frame"]))["tuning"]
		for key: String in design["tuning"]:
			design["tuning"][key] = usual[key]
		DroneDesign.save_design(design)
		return
	_tunings.erase(id)
	if FileAccess.file_exists(user_dir + id + ".json"):
		DirAccess.remove_absolute(user_dir + id + ".json")


static func get_battery_mass(tuning: Dictionary) -> float:
	return float(tuning["battery_cells"]) * CELL_NOMINAL_V * float(tuning["battery_mah"]) / 1000.0 \
		* BATTERY_G_PER_WH / 1000.0


static func build(id: String, tuning: Dictionary = {}) -> DroneConfig:
	var preset := get_preset(id)
	# A design is measured against the built-in drone its frame comes from.
	var defaults: Dictionary = preset.get("reference", preset["tuning"])
	var t := tuning if not tuning.is_empty() else get_tuning(id)
	var frame := get_drone_frame(id, t)
	var d := preset.duplicate(true)

	var mass := float(t["dry_mass_g"]) / 1000.0 + get_battery_mass(t)
	var arm: float = frame["arm_length_m"]
	var k: Array = frame["inertia_factor"]
	d["mass_kg"] = mass
	d["arm_length_m"] = arm
	d["inertia_kg_m2"] = {"pitch": k[0] * mass * arm * arm, "yaw": k[1] * mass * arm * arm,
		"roll": k[2] * mass * arm * arm}
	d["collision_size_m"] = frame["collision_size_m"]
	var area: Array = frame["drag_area_m2"]
	d["aero"]["drag_area_m2"] = {"side": area[0], "top": area[1], "front": area[2]}

	# A motor turns at a fixed speed per volt, so more cells mean more speed;
	# thrust grows with speed squared and power with speed cubed.
	var voltage := float(t["battery_cells"]) / float(defaults["battery_cells"])
	var speed := float(t["motor_rpm"]) / float(defaults["motor_rpm"])
	var pitch := float(t["prop_pitch_in"]) / float(defaults["prop_pitch_in"])
	var thrust := float(t["motor_thrust_g"]) / float(defaults["motor_thrust_g"])
	var blades: Array = BLADES[int(t["prop_blades"])]
	# A steeper propeller pushes a little harder standing still, needs clearly
	# more torque, and keeps pulling up to a higher airspeed.
	var static_pitch := pow(pitch, 0.35)
	var motor: Dictionary = d["motor"]
	motor["max_rpm"] = float(t["motor_rpm"]) * voltage
	motor["max_thrust_n"] = float(t["motor_thrust_g"]) * 0.00981 * voltage * voltage * blades[0] * static_pitch
	motor["spin_up_time_s"] = float(t["motor_response_ms"]) / 1000.0 * lerpf(1.0, blades[2], 0.5)
	motor["spin_down_time_s"] = motor["spin_up_time_s"] * float(motor["spin_down_factor"])
	motor["rotor_inertia_kg_m2"] = float(motor["rotor_inertia_kg_m2"]) * blades[2]
	motor["torque_per_thrust_m"] = float(motor["torque_per_thrust_m"]) * blades[1] / blades[0] * pitch / static_pitch
	d["propeller"]["pitch_m"] = float(t["prop_pitch_in"]) * 0.0254
	d["propeller"]["in_plane_drag"] = float(d["propeller"]["in_plane_drag"]) * blades[1]

	var battery: Dictionary = d["battery"]
	battery["motor_max_power_w"] = float(battery["motor_max_power_w"]) * thrust * speed \
		* voltage * voltage * voltage * blades[1] * pitch
	battery["cells"] = int(t["battery_cells"])
	battery["capacity_mah"] = float(t["battery_mah"])
	# Resistance adds up over cells in series and falls with cell size.
	battery["internal_resistance_ohm"] = float(battery["internal_resistance_ohm"]) * voltage \
		* float(defaults["battery_mah"]) / float(t["battery_mah"])

	for axis: String in ["roll", "pitch", "yaw"]:
		d["rates_deg_s"][axis]["max"] = float(t["rate_" + axis])
		for term: String in ["p", "i", "d"]:
			d["pid"][axis][term] = float(d["pid"][axis][term]) * float(t["pid_%s_%s" % [axis, term]]) / 100.0
	if preset.has("base"):
		_match_gains(d, preset)
	return DroneConfig.from_dict(d)


## Choices that only change how a drone looks, for DroneVisual.
static func get_look(id: String) -> Dictionary:
	if DroneDesign.is_design(id):
		return get_preset(id).get("look", {})
	var tuning := get_tuning(id)
	return {"prop": tuning["prop_front"], "prop_rear": tuning["prop_rear"]}


static func get_drone_frame(id: String, tuning := {}) -> Dictionary:
	var preset := get_preset(id)
	return preset["frame_data"] if preset.has("frame_data") else get_frame((tuning if not tuning.is_empty() else get_tuning(id))["frame"])


## A design keeps the feel of the drone its frame comes from: the same stick
## movement must turn it as hard, whatever its thrust and weight are.
static func _match_gains(d: Dictionary, preset: Dictionary) -> void:
	var usual := build(preset["base"], get_preset(preset["base"])["tuning"])
	var thrust := float(d["motor"]["max_thrust_n"]) / usual.motor_max_thrust
	var arm := float(d["arm_length_m"]) / usual.arm_length
	var inertia: Dictionary = d["inertia_kg_m2"]
	var power := {
		"roll": thrust * arm * usual.inertia.z / float(inertia["roll"]),
		"pitch": thrust * arm * usual.inertia.x / float(inertia["pitch"]),
		"yaw": thrust * float(d["motor"]["torque_per_thrust_m"]) / usual.torque_per_thrust * usual.inertia.y / float(inertia["yaw"])}
	for axis: String in power:
		var gain := clampf(1.0 / maxf(power[axis], 0.001), 0.08, 12.0)
		for term: String in ["p", "i", "d", "ff"]:
			d["pid"][axis][term] = float(d["pid"][axis].get(term, 0.0)) * gain


## Headline figures for the workshop, measured on the real physics model.
static func estimate(config: DroneConfig) -> Dictionary:
	const DT := 1.0 / 240.0
	var physics := QuadcopterPhysics.new()
	physics.setup(config)
	physics.flight.mode = FlightController.Mode.ACRO
	var hover := config.hover_throttle()
	for i in 120:
		physics.step(DT, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO, 0, 0, 0, hover, true, false)
	var minutes := config.battery_capacity_mah / 1000.0 / maxf(physics.battery.current, 0.01) * 60.0

	# Level full-throttle run: tilt just enough that thrust still carries the weight.
	physics.reset()
	physics.battery.infinite = true
	var velocity := Vector3.ZERO
	var tilt := deg_to_rad(45.0)
	for i in 240 * 7:
		var attitude := Basis(Vector3.RIGHT, -tilt)
		physics.step(DT, attitude, velocity, Vector3.ZERO, 0, 0, 0, 1.0, true, false)
		velocity.z += physics.force.z / config.mass * DT
		tilt = clampf(tilt + (physics.force.y / config.mass - 9.81) * 0.02 * DT * 10.0, 0.1, deg_to_rad(85))
	return {
		"mass_g": config.mass * 1000.0,
		"thrust_ratio": 4.0 * config.motor_max_thrust / (config.mass * 9.81),
		"hover_percent": hover * 100.0,
		"flight_minutes": minutes,
		"top_speed_kmh": -velocity.z * 3.6}
