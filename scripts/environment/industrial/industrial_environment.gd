class_name IndustrialEnvironment
extends OutdoorEnvironment
## Industrial training yard: paved plant with buildings at several heights,
## surrounded by wooded hills.


func _build_structures() -> void:
	var structures := IndustrialStructures.new()
	structures.props = props
	add_child(structures)
	structures.build(data)
