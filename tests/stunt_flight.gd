class_name StuntFlight
extends Node3D
## One stunt: a real drone, spawned in the air at the start of its route.

var drone: Drone
var visual := DroneVisual.new()
var pilot := StuntPilot.new()
var finished := false
var hits: Array = []           # [time, speed lost]
var clock := 0.0

var _launched := 0


func setup(stunt: Dictionary, environment: SimEnvironment) -> void:
	var tuning: Dictionary = (DroneLibrary.get_preset("racing")["tuning"] as Dictionary).duplicate()
	for axis: String in ["roll", "pitch", "yaw"]:
		tuning["rate_" + axis] = 1150
	drone = preload("res://scenes/drone/drone.tscn").instantiate()
	add_child(drone)
	drone.apply_config(DroneLibrary.build("racing", tuning))
	drone.model.battery.infinite = true
	drone.set_mode(FlightController.Mode.ACRO)
	add_child(visual)
	visual.setup(drone)
	visual.rebuild(DroneLibrary.get_frame("race_x"), "red", 3)
	var points := []
	for p: Array in stunt["points"]:
		var lift := 0.0
		if stunt.get("terrain", false):
			lift = environment.get_ground_height(p[0], p[2])
		elif stunt.has("ground_at"):
			lift = environment.get_ground_height(stunt["ground_at"][0], stunt["ground_at"][1])
		points.append([p[0], p[1] + lift, p[2], p[3]])
	pilot.setup(drone, points)
	pilot.rolls = stunt.get("rolls", [])
	drone.impact.connect(func(speed: float) -> void: hits.append([snappedf(clock, 0.01), snappedf(speed, 0.1)]))
	drone.reset_to(pilot.get_start())


func _physics_process(delta: float) -> void:
	if finished or drone.is_teleporting():
		return
	if _launched < 2:
		# Hand over at flying speed, so no take-off has to be shown.
		_launched += 1
		drone.linear_velocity = pilot.velocity(0.0)
		drone.set_armed(true)
		drone._has_expected_velocity = false
	pilot.step(delta)
	clock = pilot.time
	finished = clock >= pilot.duration
