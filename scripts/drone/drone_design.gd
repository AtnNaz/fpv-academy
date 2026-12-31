class_name DroneDesign
extends RefCounted
## A drone put together by the user: frame, size, motors, propellers, battery,
## equipment and colours. make_preset() turns the parts into the same kind of
## preset the built-in drones use, so a design works everywhere a preset does.
##
## Stored next to the workshop changes, in files that start with PREFIX.

const PREFIX := "own_"
## Loaded motors reach about two thirds of KV x voltage. This value makes the
## built-in drones come out with ordinary KV ratings.
const LOAD_FACTOR := 0.657
const SIZE := [0.7, 1.4]
const CELLS := [1, 8]
const COLORS: Array[String] = ["red", "orange", "yellow", "green", "cyan", "blue", "purple", "pink", "white", "black"]
const BODY_COLORS: Array[String] = ["carbon", "white", "red", "orange", "yellow", "green", "blue", "purple"]
const LED_COLORS: Array[String] = ["red", "green", "blue", "white"]
const NAME_LENGTH := 32

static var _parts := {}
static var _bases := {}      # frame -> preset it is taken from


static func is_design(id: String) -> bool:
	return id.begins_with(PREFIX)


static func get_motors() -> Dictionary:
	return _load_parts()["motors"]


static func get_equipment() -> Dictionary:
	return _load_parts()["equipment"]


static func _load_parts() -> Dictionary:
	if _parts.is_empty():
		_parts = SaveManager.load_json("res://data/drones/parts.json")
	return _parts


## The built-in drone that normally flies with this frame.
static func get_base(frame: String) -> String:
	if _bases.is_empty():
		for id in DroneLibrary.PRESETS:
			for f: String in DroneLibrary.get_preset(id)["frames"]:
				if not _bases.has(f):
					_bases[f] = id
		for id in DroneLibrary.PRESETS:
			_bases[DroneLibrary.get_preset(id)["tuning"]["frame"]] = id
	return _bases[frame]


static func get_frames() -> Array:
	get_base("freestyle_x")
	return _bases.keys()


# --- designs -------------------------------------------------------------------

## Parts that suit a frame: those of the built-in drone it belongs to.
static func suggest(frame: String) -> Dictionary:
	var t: Dictionary = DroneLibrary.get_preset(get_base(frame))["tuning"]
	var kv := roundi(float(t["motor_rpm"]) / (float(t["battery_cells"]) * DroneLibrary.CELL_NOMINAL_V * LOAD_FACTOR) / 10.0) * 10
	return {"frame": frame, "size": 1.0, "motor": _matching_motor(frame), "kv": kv, "blades": int(t["prop_blades"]),
		"pitch_in": float(t["prop_pitch_in"]), "cells": int(t["battery_cells"]), "mah": int(t["battery_mah"])}


static func create(title: String, frame := "freestyle_x") -> Dictionary:
	var design := suggest(frame)
	var t: Dictionary = DroneLibrary.get_preset(get_base(frame))["tuning"]
	design["id"] = PREFIX + str(int(Time.get_unix_time_from_system() * 1000.0))
	design["name"] = title
	design["equipment"] = []
	design["colors"] = {"accent": DroneLibrary.get_preset(get_base(frame))["accent"], "body": "carbon", "prop": "", "prop_rear": "", "led": "red"}
	design["tuning"] = {}
	for key: String in t:
		if key == "camera_tilt" or key.begins_with("rate_") or key.begins_with("pid_"):
			design["tuning"][key] = t[key]
	return sanitize(design)


## Designs are plain files that students pass around, so nothing in them is
## trusted: unknown parts are replaced and numbers limited.
static func sanitize(d: Dictionary) -> Dictionary:
	var frame := str(d.get("frame", ""))
	if not frame in get_frames():
		frame = "freestyle_x"
	var usual := suggest(frame)
	var c := {"version": 1, "id": str(d.get("id", "")), "frame": frame}
	c["name"] = str(d.get("name", "")).strip_edges().left(NAME_LENGTH)
	c["size"] = _number(d.get("size"), 1.0, SIZE[0], SIZE[1])
	c["motor"] = str(d.get("motor", ""))
	if not get_motors().has(c["motor"]):
		c["motor"] = usual["motor"]
	var kv: Array = get_motors()[c["motor"]]["kv"]
	c["kv"] = roundi(_number(d.get("kv"), usual["kv"], kv[0], kv[1]))
	c["blades"] = roundi(_number(d.get("blades"), 3, 2, 4))
	var pitch := pitch_limits(frame, c["size"])
	c["pitch_in"] = _number(d.get("pitch_in"), usual["pitch_in"], pitch[0], pitch[1])
	c["cells"] = roundi(_number(d.get("cells"), usual["cells"], CELLS[0], CELLS[1]))
	var mah := capacity_limits(frame)
	c["mah"] = roundi(_number(d.get("mah"), usual["mah"], mah[0], mah[1]))
	c["equipment"] = []
	var wanted: Variant = d.get("equipment", [])
	if wanted is Array:
		for part: String in get_equipment():
			if part in wanted:
				c["equipment"].append(part)
	var colors: Dictionary = d["colors"] if d.get("colors") is Dictionary else {}
	c["colors"] = {
		"accent": str(colors.get("accent")) if str(colors.get("accent")) in COLORS else "red",
		"body": str(colors.get("body")) if str(colors.get("body")) in BODY_COLORS else "carbon",
		"prop": str(colors.get("prop")) if str(colors.get("prop")) in COLORS else "",
		"prop_rear": str(colors.get("prop_rear")) if str(colors.get("prop_rear")) in COLORS else "",
		"led": str(colors.get("led")) if str(colors.get("led")) in LED_COLORS else "red"}
	var tuning: Dictionary = d["tuning"] if d.get("tuning") is Dictionary else {}
	c["tuning"] = {"camera_tilt": _number(tuning.get("camera_tilt"), 20.0, 0.0, 80.0)}
	for axis: String in ["roll", "pitch", "yaw"]:
		c["tuning"]["rate_" + axis] = _number(tuning.get("rate_" + axis), 500.0, 100.0, 1200.0)
		for term: String in ["p", "i", "d"]:
			var key := "pid_%s_%s" % [axis, term]
			c["tuning"][key] = _number(tuning.get(key), 100.0, 30.0, 200.0)
	return c


static func _number(value: Variant, fallback: float, low: float, high: float) -> float:
	var v := float(value) if value is float or value is int else fallback
	return clampf(v if is_finite(v) else fallback, low, high)


## Steepness and capacity are offered around what suits the frame.
static func pitch_limits(frame: String, _size: float) -> Array:
	var usual := float(DroneLibrary.get_preset(get_base(frame))["tuning"]["prop_pitch_in"])
	return [snappedf(usual * 0.6, 0.1), snappedf(usual * 1.7, 0.1)]


static func capacity_limits(frame: String) -> Array:
	var usual := float(DroneLibrary.get_preset(get_base(frame))["tuning"]["battery_mah"])
	return [snappedf(usual * 0.3, 10.0), snappedf(usual * 3.5, 10.0)]


# --- from parts to a preset ----------------------------------------------------------

## Smallest motor that carries the power of the frame's built-in drone.
static func _matching_motor(frame: String) -> String:
	var preset := DroneLibrary.get_preset(get_base(frame))
	var t: Dictionary = preset["tuning"]
	var power := float(preset["battery"]["motor_max_power_w"]) * float(DroneLibrary.BLADES[int(t["prop_blades"])][1])
	var kv := float(t["motor_rpm"]) / (float(t["battery_cells"]) * DroneLibrary.CELL_NOMINAL_V * LOAD_FACTOR)
	for id: String in get_motors():
		var m: Dictionary = get_motors()[id]
		if float(m["max_power_w"]) >= power * 0.98 and kv >= float(m["kv"][0]) and kv <= float(m["kv"][1]):
			return id
	return get_motors().keys()[-1]


static func get_arm_length(design: Dictionary) -> float:
	return float(DroneLibrary.get_frame(design["frame"])["arm_length_m"]) * float(design["size"])


static func get_propeller_inches(design: Dictionary) -> float:
	return DroneVisual.PROPELLER_RADIUS * 2.0 * get_arm_length(design) / DroneVisual.REFERENCE_ARM / 0.0254


## Everything that follows from the choice of motor, propeller and battery.
static func get_powertrain(design: Dictionary) -> Dictionary:
	var base := DroneLibrary.get_preset(get_base(design["frame"]))
	var t: Dictionary = base["tuning"]
	var diameter := get_arm_length(design) / float(DroneLibrary.get_frame(t["frame"])["arm_length_m"])
	var blades: Array = DroneLibrary.BLADES[int(design["blades"])]
	var motor: Dictionary = get_motors()[design["motor"]]
	var rpm := float(design["kv"]) * float(design["cells"]) * DroneLibrary.CELL_NOMINAL_V * LOAD_FACTOR
	var ratio := rpm / float(t["motor_rpm"])
	# Air resists with the cube of speed and the fifth power of diameter.
	var needed := float(base["battery"]["motor_max_power_w"]) * pow(ratio, 3.0) * pow(diameter, 5.0) \
		* float(blades[1]) * float(design["pitch_in"]) / float(t["prop_pitch_in"])
	var limit := float(motor["max_power_w"])
	if needed > limit:
		# A motor that is too small for its propeller never reaches full speed.
		ratio *= pow(limit / needed, 1.0 / 3.0)
		rpm = ratio * float(t["motor_rpm"])
	return {"rpm": rpm, "thrust_g": float(t["motor_thrust_g"]) * ratio * ratio * pow(diameter, 4.0),
		"diameter": diameter, "power_w": minf(needed, limit), "load": needed / limit}


static func get_dry_mass(design: Dictionary) -> float:
	var base: Dictionary = DroneLibrary.get_preset(get_base(design["frame"]))["tuning"]
	var frame := float(base["dry_mass_g"]) - 4.0 * float(get_motors()[_matching_motor(design["frame"])]["mass_g"])
	var mass := maxf(frame, 6.0) * pow(float(design["size"]), 2.2) + 4.0 * float(get_motors()[design["motor"]]["mass_g"])
	for part: String in design["equipment"]:
		mass += float(get_equipment()[part]["mass_g"])
	return mass


static func make_preset(design: Dictionary) -> Dictionary:
	var preset := DroneLibrary.get_preset(get_base(design["frame"])).duplicate(true)
	var reference: Dictionary = preset["tuning"]
	var power := get_powertrain(design)
	var diameter: float = power["diameter"]
	var voltage := float(design["cells"]) / float(reference["battery_cells"])
	var tuning := (design["tuning"] as Dictionary).duplicate()
	tuning["frame"] = design["frame"]
	tuning["dry_mass_g"] = get_dry_mass(design)
	# DroneLibrary.build() applies the battery voltage itself.
	tuning["motor_rpm"] = float(power["rpm"]) / voltage
	tuning["motor_thrust_g"] = float(power["thrust_g"]) / voltage / voltage
	tuning["motor_response_ms"] = float(reference["motor_response_ms"]) * diameter
	tuning["prop_blades"] = int(design["blades"])
	tuning["prop_pitch_in"] = float(design["pitch_in"])
	tuning["battery_cells"] = int(design["cells"])
	tuning["battery_mah"] = int(design["mah"])

	var frame := DroneLibrary.get_frame(design["frame"]).duplicate(true)
	var size := float(design["size"])
	frame["arm_length_m"] = float(frame["arm_length_m"]) * size
	for i in 3:
		frame["collision_size_m"][i] = float(frame["collision_size_m"][i]) * size
		frame["drag_area_m2"][i] = float(frame["drag_area_m2"][i]) * size * size
		for part: String in design["equipment"]:
			frame["drag_area_m2"][i] += float(get_equipment()[part]["drag_area_m2"])
	# What hangs below the frame also touches the ground first.
	var below := 0.0
	for part: String in design["equipment"]:
		below = maxf(below, float(get_equipment()[part].get("below_m", 0.0)))
	frame["collision_size_m"][1] = float(frame["collision_size_m"][1]) + below * 2.0
	preset["battery"]["motor_max_power_w"] = float(preset["battery"]["motor_max_power_w"]) * diameter
	preset["motor"]["torque_per_thrust_m"] = float(preset["motor"]["torque_per_thrust_m"]) * diameter
	preset["motor"]["rotor_inertia_kg_m2"] = float(preset["motor"]["rotor_inertia_kg_m2"]) * pow(diameter, 4.0)
	preset["propeller"]["in_plane_drag"] = float(preset["propeller"]["in_plane_drag"]) * pow(diameter, 3.0)
	var camera: Array = preset["camera"]["position_m"]
	for i in 3:
		camera[i] = float(camera[i]) * diameter
	preset.erase("_note")
	preset["id"] = design["id"]
	preset["name_key"] = design["name"] if design["name"] != "" else "DESIGN_UNNAMED"
	preset["info_key"] = "DESIGN_DRONE_INFO"
	preset["accent"] = design["colors"]["accent"]
	preset["frames"] = [design["frame"]]
	preset["reference"] = reference
	preset["frame_data"] = frame
	preset["base"] = get_base(design["frame"])
	preset["look"] = {"body": design["colors"]["body"], "prop": design["colors"]["prop"], "prop_rear": design["colors"]["prop_rear"],
		"led": design["colors"]["led"],
		"equipment": design["equipment"]}
	preset["tuning"] = tuning
	return preset


## Translation keys of what makes this design fly badly, worst first.
static func get_warnings(design: Dictionary, estimate: Dictionary) -> PackedStringArray:
	var warnings := PackedStringArray()
	if estimate["thrust_ratio"] < 1.05:
		warnings.append("DESIGN_WARN_NO_LIFT")
	elif estimate["thrust_ratio"] < 2.0:
		warnings.append("DESIGN_WARN_WEAK")
	if get_powertrain(design)["load"] > 1.0:
		warnings.append("DESIGN_WARN_MOTOR")
	if estimate["thrust_ratio"] >= 1.05 and estimate["flight_minutes"] < 2.0:
		warnings.append("DESIGN_WARN_BATTERY")
	if estimate["thrust_ratio"] > 14.0:
		warnings.append("DESIGN_WARN_WILD")
	return warnings


# --- files ----------------------------------------------------------------------------

static func list() -> Array[String]:
	var found: Array[String] = []
	if DirAccess.dir_exists_absolute(DroneLibrary.user_dir):
		for file in DirAccess.get_files_at(DroneLibrary.user_dir):
			if file.begins_with(PREFIX) and file.ends_with(".json"):
				found.append(file.get_basename())
	return found


static func load_design(id: String) -> Dictionary:
	var data := SaveManager.load_json(DroneLibrary.user_dir + id.validate_filename() + ".json")
	if data.is_empty():
		return {}
	data["id"] = id   # the file name counts, so a renamed copy is a drone of its own
	return sanitize(data)


static func save_design(design: Dictionary) -> bool:
	DroneLibrary.forget(design["id"])
	return SaveManager.save_json(DroneLibrary.user_dir + str(design["id"]) + ".json", design)


static func remove(id: String) -> void:
	DroneLibrary.forget(id)
	var path := DroneLibrary.user_dir + id.validate_filename() + ".json"
	if is_design(id) and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
