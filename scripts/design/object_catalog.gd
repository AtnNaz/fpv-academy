class_name ObjectCatalog
extends RefCounted
## Everything that can be placed on the user's own maps: racing gates, building
## blocks of any size, trees, and the models of tools/blender/props.py.
##
## An object is a dictionary: type, x, z, y (above the ground), yaw in degrees,
## size (blocks: width, height, depth in metres) or scale, and color.

const CATEGORIES: Array[String] = ["gates", "blocks", "trees", "buildings", "nature", "vehicles", "street", "industry"]

const GATES := {"gate_square": "square", "gate_arch": "arch", "gate_tower": "tower", "gate_start": "start", "flag": ""}
## type -> usual size
const BLOCKS := {"box": [4, 4, 4], "ramp": [4, 3, 6], "cylinder": [3, 6, 3], "cone_block": [4, 5, 4], "ring": [5, 5, 0.5],
	"tunnel": [5, 4, 10], "arch_block": [6, 5, 1.5], "platform": [6, 0.4, 6]}
const TREES: Array[String] = ["oak", "pine", "birch", "poplar", "palm", "linden", "bush"]
const PROPS := {
	"buildings": ["farmhouse", "barn", "chalet", "windmill", "lighthouse", "control_tower", "water_tower", "grandstand", "aqueduct", "column", "column_broken_a", "ruin_block"],
	"nature": ["boulder_a", "boulder_b", "rock_arch", "rock_spire", "cactus_a", "cactus_b", "hedge", "sunflower", "hay_round", "snowman"],
	"vehicles": ["car", "suv", "van", "bus", "truck", "tractor", "forklift", "plane", "airliner", "helicopter", "boat", "cargo_ship"],
	"street": ["street_lamp", "traffic_light", "bus_stop", "billboard", "bench", "litter_bin", "barrier", "cone", "goal", "basket", "flood_tower"],
	"industry": ["container", "container_open", "tower_crane", "harbour_crane", "turbine", "generator", "chiller", "headframe", "pallet_boxes", "buoy"]}

## Rotors that turn: [model, position, speed].
const ROTORS := {"windmill": ["windmill_sails", Vector3(0, 8.6, -3.35), 0.55], "turbine": ["turbine_rotor", Vector3(0, 42, -2.6), 0.95]}
## Models with a painted part.
const PAINTED: Array[String] = ["car", "suv", "van", "bus", "truck", "tractor", "forklift", "plane", "airliner", "helicopter", "boat",
	"cargo_ship", "barrier", "container", "container_open", "harbour_crane", "buoy"]
const PAINTS: Array[String] = ["car_red", "car_white", "car_black", "car_silver", "car_blue", "car_yellow", "paint_green"]
const STONES: Array[String] = ["rock", "sandstone"]
const FRONTS: Array[String] = ["front_brick", "front_white", "front_cream", "front_glass_blue"]
const BLOCK_MATERIALS: Array[String] = ["concrete", "brick", "wood_light", "wood_dark", "metal_sheet", "steel", "limestone", "rock", "asphalt",
	"front_brick", "front_white", "front_cream", "front_glass_blue", "paint_red", "paint_white", "paint_yellow", "paint_blue", "paint_green",
	"paint_dark", "gate_fabric", "hedge", "neon_red", "neon_white"]
## Lamps that burn at night: height and forward reach of the bulb.
const LAMPS := {"street_lamp": Vector3(0, 7.6, -1.6), "flood_tower": Vector3(0, 21.5, -2.0)}

static var _reach := {}


static func get_types(category: String) -> Array:
	match category:
		"gates": return GATES.keys()
		"blocks": return BLOCKS.keys()
		"trees": return TREES
	return PROPS.get(category, [])


static func has(type: String) -> bool:
	return get_category(type) != ""


static func get_category(type: String) -> String:
	for c in CATEGORIES:
		if type in get_types(c):
			return c
	return ""


static func name_key(type: String) -> String:
	return "OBJ_" + type.to_upper()


static func get_colors(type: String) -> Array[String]:
	if BLOCKS.has(type):
		return BLOCK_MATERIALS
	if type.begins_with("boulder") or type.begins_with("rock_"):
		return STONES
	return PAINTS if type in PAINTED else ([] as Array[String])


static func is_block(type: String) -> bool:
	return BLOCKS.has(type)


static func create(type: String) -> Dictionary:
	var o := {"type": type, "x": 0.0, "z": 0.0, "y": 0.0, "yaw": 0.0, "scale": 1.0, "color": ""}
	if BLOCKS.has(type):
		o["size"] = (BLOCKS[type] as Array).map(func(v: Variant) -> float: return float(v))
	var colors := get_colors(type)
	if not colors.is_empty():
		o["color"] = colors[0]
	return o


## Radius on the ground, for clearing trees and levelling.
static func get_radius(o: Dictionary) -> float:
	var type: String = o["type"]
	if BLOCKS.has(type):
		return Vector2(o["size"][0], o["size"][2]).length() * 0.5
	if type in TREES:
		return 1.2
	if GATES.has(type):
		return 3.5 if type != "flag" else 1.0
	if not _reach.has(type):
		var box: AABB = PropBatch.get_mesh(type, "car_red").get_aabb()
		_reach[type] = maxf(Vector2(box.size.x, box.size.z).length() * 0.5, 0.3)
	return _reach[type] * float(o["scale"])


## Big models with a floor look wrong on a slope.
static func wants_level_ground(type: String) -> bool:
	return get_category(type) in ["buildings", "industry", "vehicles"] and not type in ["boat", "cargo_ship", "buoy", "cone"] \
		and get_radius(create(type)) > 2.2


static func get_transform(o: Dictionary, environment: SimEnvironment) -> Transform3D:
	var size := 1.0 if BLOCKS.has(o["type"]) else float(o["scale"])
	return Transform3D(Basis(Vector3.UP, deg_to_rad(o["yaw"])).scaled(Vector3.ONE * size),
		Vector3(o["x"], environment.get_ground_height(o["x"], o["z"]) + float(o["y"]), o["z"]))


# --- nodes --------------------------------------------------------------------------

## A complete object with collision at the origin. Its bodies use `layer`.
static func create_node(o: Dictionary, layer := 1) -> Node3D:
	var type: String = o["type"]
	var node: Node3D
	if GATES.has(type):
		node = GateBuilder.create_flag() if type == "flag" else GateBuilder.create(GATES[type])
	elif BLOCKS.has(type):
		node = _create_block(o)
	elif type in TREES:
		node = Node3D.new()
		var tree := MeshInstance3D.new()
		tree.mesh = TreeFactory.create(TreeFactory.NAMES.find(type) as TreeFactory.Kind, 0, 0)
		node.add_child(tree)
		var body := StaticBody3D.new()
		body.add_to_group("trees")
		var trunk := CylinderShape3D.new()
		trunk.radius = maxf(float(TreeFactory.TRUNK_RADII[TreeFactory.NAMES.find(type)]), 0.3)
		trunk.height = float(TreeFactory.HEIGHTS[TreeFactory.NAMES.find(type)]) * 0.8
		var shape := CollisionShape3D.new()
		shape.shape = trunk
		shape.position.y = trunk.height * 0.5
		body.add_child(shape)
		node.add_child(body)
	else:
		node = Node3D.new()
		var skin := MeshInstance3D.new()
		skin.mesh = PropBatch.get_mesh(type, o["color"] if o["color"] != "" else "car_red")
		node.add_child(skin)
		var body := StaticBody3D.new()
		PropBatch.add_shapes(body, PropBatch.get_item(type), Transform3D.IDENTITY)
		node.add_child(body)
		if ROTORS.has(type):
			var rotor := MeshInstance3D.new()
			rotor.mesh = PropBatch.get_mesh(ROTORS[type][0], "")
			rotor.position = ROTORS[type][1]
			node.add_child(rotor)
	for body in node.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = layer
	return node


static func _create_block(o: Dictionary) -> Node3D:
	var node := Node3D.new()
	var skin := MeshInstance3D.new()
	skin.mesh = _block_mesh(o["type"], Vector3(o["size"][0], o["size"][1], o["size"][2]), SurfaceLibrary.get_material(o["color"]))
	node.add_child(skin)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	if o["type"] in ["box", "platform"]:
		var box := BoxShape3D.new()
		box.size = Vector3(o["size"][0], o["size"][1], o["size"][2])
		shape.shape = box
		shape.position.y = box.size.y * 0.5
	else:
		shape.shape = skin.mesh.create_trimesh_shape()
		(shape.shape as ConcavePolygonShape3D).backface_collision = true
	body.add_child(shape)
	node.add_child(body)
	return node


## All blocks stand on y = 0.
static func _block_mesh(type: String, size: Vector3, m: Material) -> ArrayMesh:
	var kit := MeshKit.new()
	var half := size * 0.5
	var at := func(x: float, y: float, z: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
	match type:
		"ramp":
			# Rises towards -Z, the direction a block faces.
			var side := PackedVector2Array([Vector2(half.z, 0), Vector2(-half.z, 0), Vector2(-half.z, size.y)])
			kit.plate(m, Transform3D(Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP), Vector3.ZERO), side, size.x)
		"cylinder", "cone_block":
			var r := minf(half.x, half.z)
			kit.lathe(m, Transform3D.IDENTITY, PackedVector2Array([Vector2(0, 0), Vector2(r, 0), Vector2(r, 0), Vector2(r, size.y), Vector2(r, size.y), Vector2(0, size.y)])
				if type == "cylinder" else PackedVector2Array([Vector2(0, 0), Vector2(r, 0), Vector2(r, 0), Vector2(0.02, size.y)]), 32)
		"ring":
			var points := PackedVector3Array()
			var radii := PackedFloat32Array()
			var tube := clampf(size.z * 0.5, 0.1, minf(half.x, half.y) * 0.45)
			for i in 41:
				var a := TAU * i / 40.0
				points.append(Vector3(cos(a) * (half.x - tube), half.y + sin(a) * (half.y - tube), 0))
				radii.append(tube)
			kit.tube(m, points, radii, 14, false)
		"tunnel":
			var wall := clampf(size.x * 0.06, 0.15, 0.6)
			for x: float in [-half.x + wall * 0.5, half.x - wall * 0.5]:
				kit.box(m, at.call(x, half.y, 0), Vector3(wall, size.y, size.z), 0.02)
			kit.box(m, at.call(0, size.y - wall * 0.5, 0), Vector3(size.x - wall * 2.0, wall, size.z), 0.0)
		"arch_block":
			# A wall with a round-topped opening.
			var inner := half.x * 0.68
			var spring := maxf(size.y - half.x * 0.32 - inner, 0.05)
			var outline := PackedVector2Array([Vector2(half.x, 0), Vector2(half.x, size.y), Vector2(-half.x, size.y), Vector2(-half.x, 0), Vector2(-inner, 0)])
			for i in 17:
				var a := PI - PI * i / 16.0
				outline.append(Vector2(cos(a) * inner, spring + sin(a) * minf(inner, size.y - spring - 0.1)))
			outline.append(Vector2(inner, 0))
			kit.plate(m, Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3.ZERO), outline, size.z)
		_:
			kit.box(m, at.call(0, half.y, 0), size, minf(0.03, size.y * 0.1))
			if m in FRONTS.map(SurfaceLibrary.get_material):
				# Windows belong on the walls, not on the roof.
				kit.box(SurfaceLibrary.get_material("concrete"), at.call(0, size.y + 0.02, 0), Vector3(size.x, 0.06, size.z), 0.0)
	return kit.build_mesh()
