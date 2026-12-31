class_name CustomEnvironment
extends OutdoorEnvironment
## A map designed by the user. The ground comes from OutdoorTerrain, everything on
## it from the design's object list. While editing, MapEditor shows the objects.

const MAX_LAMPS := 24


func _build_structures() -> void:
	add_pad()
	if data.get("editing", false):
		return
	var lamps := 0
	for o: Dictionary in data["objects"]:
		var type: String = o["type"]
		var x := ObjectCatalog.get_transform(o, self)
		if ObjectCatalog.GATES.has(type) or type in ObjectCatalog.TREES:
			continue   # default gates and vegetation
		if ObjectCatalog.is_block(type):
			var node := ObjectCatalog.create_node(o)
			node.transform = x
			add_child(node)
			continue
		props.put(type, x, o["color"] if o["color"] != "" else "car_red")
		if ObjectCatalog.ROTORS.has(type):
			var rotor: Array = ObjectCatalog.ROTORS[type]
			var spinner := Spinner.new()
			add_child(spinner)
			spinner.setup(rotor[0], x * Transform3D(Basis.IDENTITY, rotor[1]), rotor[2])
		if ObjectCatalog.LAMPS.has(type) and lamps < MAX_LAMPS:
			lamps += 1
			add_night_lamp(x * (ObjectCatalog.LAMPS[type] as Vector3), 18.0 if type == "street_lamp" else 45.0, 3.0 if type == "street_lamp" else 6.0)


func _build_default_gates() -> void:
	add_child(default_gates)
	if data.get("editing", false):
		return
	for o: Dictionary in data["objects"]:
		if ObjectCatalog.GATES.has(o["type"]):
			var gate := ObjectCatalog.create_node(o)
			gate.transform = ObjectCatalog.get_transform(o, self)
			default_gates.add_child(gate)


## New trees after the ground or the objects have changed.
func rebuild_vegetation(design: Dictionary, quality: int) -> void:
	data["objects"] = design["objects"]
	data["strokes"] = design["strokes"]
	remove_child(vegetation)
	vegetation.queue_free()
	vegetation = OutdoorVegetation.new()
	add_child(vegetation)
	vegetation.build(terrain, data)
	vegetation.set_detail(GraphicsQuality.pick(VEGETATION_DETAIL, quality))
