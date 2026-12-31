class_name ParkEnvironment
extends OutdoorEnvironment
## Outdoor training park: terrain, vegetation, buildings and gates.


func _build_structures() -> void:
	var structures := ParkStructures.new()
	add_child(structures)
	structures.build(terrain, data)
