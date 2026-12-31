class_name RemotePilot
extends RaceOpponent
## The drone of another computer in the own race. It follows the messages of its pilot, a
## tenth of a second behind, so that there is nearly always a later one to move towards.

const BEHIND := 0.1
const GUESS := 0.25           # s it flies on by itself when messages are missing
const REACH := 0.8            # m to the camera; nearer than that it is left out

static var _models: Array[String] = []

var pilot: LanRoom.Pilot

var _visual := DroneVisual.new()
var _tag := Label3D.new()


func setup_remote(new_pilot: LanRoom.Pilot, start: Transform3D, same_drone: bool) -> void:
	pilot = new_pilot
	var look := check_look({} if same_drone else pilot.look)
	if same_drone:
		look["accent"] = pilot.color()
	var config := DroneLibrary.build("freestyle", DroneLibrary.get_preset("freestyle")["tuning"])
	config.arm_length = look["arm"]
	drone = ReplayDrone.new()
	drone.config = config
	add_child(drone)
	drone.apply_config(config)
	drone.global_transform = start
	add_child(_visual)
	_visual.setup(drone)
	_visual.rebuild({"model": look["model"]}, look["accent"], look["blades"], look)
	_tag.text = pilot.name
	_tag.font_size = 44
	_tag.outline_size = 14
	_tag.pixel_size = 0.0008
	_tag.fixed_size = true
	_tag.no_depth_test = true
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.modulate = SurfaceLibrary.DEFINITIONS["plastic_" + pilot.color()][1]
	_tag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_tag)


func go() -> void:
	pass


func _physics_process(_delta: float) -> void:
	pass


func _process(_delta: float) -> void:
	gates_passed = pilot.passed if pilot.place != LanRoom.Place.GONE else -1
	finished = pilot.place == LanRoom.Place.FINISHED
	var here := pilot.place != LanRoom.Place.GONE and pilot.place != LanRoom.Place.LOBBY
	if here and not pilot.samples.is_empty():
		_follow(Time.get_ticks_msec() / 1000.0 - pilot.offset - BEHIND)
	var view := get_viewport().get_camera_3d() if is_inside_tree() else null
	if view != null and view.global_position.distance_to(drone.global_position) < REACH:
		here = false              # it would fill the picture of whoever flies through it
	_visual.visible = here
	_tag.visible = here
	_tag.global_position = drone.global_position + Vector3.UP * (0.35 + drone.config.arm_length)


func _follow(time: float) -> void:
	var samples := pilot.samples
	var i := samples.size() - 1
	while i > 0 and samples[i][0] > time:
		i -= 1
	var a := samples[i]
	var state := FlightRecording.State.new()
	if i + 1 < samples.size():
		var b := samples[i + 1]
		var t := clampf((time - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
		state.position = (a[1] as Vector3).lerp(b[1], t)
		state.attitude = (a[2] as Quaternion).slerp(b[2], t)
		state.velocity = (a[3] as Vector3).lerp(b[3], t)
	else:
		state.position = a[1] + a[3] * clampf(time - a[0], 0.0, GUESS)
		state.attitude = a[2]
		state.velocity = a[3]
	state.motors = PackedFloat32Array(a[4])
	state.armed = a[5]
	(drone as ReplayDrone).show_state(state)


## What the others need to know to draw a drone.
static func describe_look(id: String) -> Dictionary:
	var tuning := DroneLibrary.get_tuning(id)
	var frame := DroneLibrary.get_drone_frame(id)
	var look := DroneLibrary.get_look(id).duplicate(true)
	look.merge({"model": frame["model"], "arm": float(frame["arm_length_m"]), "accent": DroneLibrary.get_preset(id)["accent"],
		"blades": int(tuning["prop_blades"])}, true)
	return look


## Only values this computer can draw are taken over.
static func check_look(d: Dictionary) -> Dictionary:
	if _models.is_empty():
		for f: Variant in SaveManager.load_json("res://data/drones/frames.json").values():
			if f is Dictionary and f.has("model"):
				_models.append(f["model"])
	var pick := func(key: String, allowed: Array, usual: Variant) -> Variant:
		return d[key] if d.has(key) and typeof(d[key]) == typeof(allowed[0]) and d[key] in allowed else usual
	var arm: float = d["arm"] if d.get("arm") is float and is_finite(d["arm"]) else 0.11
	var look := {"model": pick.call("model", _models, DroneLibrary.get_frame("race_x")["model"]), "arm": clampf(arm, 0.03, 0.8),
		"accent": pick.call("accent", DroneDesign.COLORS, "red"), "blades": pick.call("blades", [2, 3, 4], 3),
		"body": pick.call("body", DroneDesign.BODY_COLORS, "carbon"), "prop": pick.call("prop", DroneDesign.COLORS, ""),
		"prop_rear": pick.call("prop_rear", DroneDesign.COLORS, "")}
	if d.get("led") is String and d["led"] in DroneDesign.LED_COLORS:
		look["led"] = d["led"]
	return look
