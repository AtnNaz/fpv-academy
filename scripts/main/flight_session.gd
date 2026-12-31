class_name FlightSession
extends Node
## Measures one flight. The analytics screen will read these values.

var drone: Drone
var ground_level := 0.0

var flight_time := 0.0        # seconds with motors armed
var altitude := 0.0           # m above the starting point
var maximum_speed := 0.0      # m/s
var maximum_altitude := 0.0
var distance := 0.0           # m flown
var impact_count := 0


func track(target: Drone) -> void:
	drone = target
	drone.impact.connect(func(_speed: float) -> void: impact_count += 1)


func restart(new_ground_level: float) -> void:
	ground_level = new_ground_level
	flight_time = 0.0
	maximum_speed = 0.0
	maximum_altitude = 0.0
	distance = 0.0
	impact_count = 0


func get_average_speed() -> float:
	return distance / flight_time if flight_time > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	if drone == null:
		return
	altitude = drone.global_position.y - ground_level
	if not drone.armed:
		return
	var speed := drone.get_speed()
	flight_time += delta
	distance += speed * delta
	maximum_speed = maxf(maximum_speed, speed)
	maximum_altitude = maxf(maximum_altitude, altitude)


## Everything the statistics keep about this flight, plain JSON types only.
func get_summary(activity: String, map: String, drone_id: String) -> Dictionary:
	return {"date": Time.get_datetime_string_from_system(), "activity": activity, "map": map, "drone": drone_id,
		"duration": flight_time, "distance": distance, "max_speed": maximum_speed,
		"average_speed": get_average_speed(), "max_altitude": maximum_altitude, "collisions": impact_count}
