class_name MountainEnvironment
extends OutdoorEnvironment
## Ski resort: a groomed slope with a running cable car, chalets, pine forest and
## a frozen lake in falling snow.

const ROPE_SIDE := 2.1
const SPEED := 3.2

var _cabins: Array[AnimatableBody3D] = []
var _path := Curve3D.new()
var _travelled := 0.0


func _build_structures() -> void:
	add_pad()
	for b: Dictionary in data["buildings"]:
		var p: Array = b["position"]
		if b["type"] == "chalet":
			props.put_at("chalet", ground(p[0], p[1]) + Vector3.UP * 0.1, b["heading_deg"])
			var glow := Basis(Vector3.UP, deg_to_rad(b["heading_deg"])) * Vector3(0, 2.6, -5.6)
			add_night_lamp(ground(p[0], p[1]) + glow, 14.0, 2.5)
		elif b["type"] == "lake":
			_lake(p, b["pad_radius"])
	for s: Array in data["snowmen"]:
		props.put_at("snowman", ground(s[0], s[1]), s[2])
	_lift()
	_piste()


func _lake(p: Array, radius: float) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.1
	disc.radial_segments = 64
	disc.material = mat("ice")
	var ice := MeshInstance3D.new()
	ice.mesh = disc
	ice.position = ground(p[0], p[1])
	add_child(ice)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = 0.1
	shape.shape = cylinder
	body.position = ice.position
	body.add_child(shape)
	add_child(body)


## Poles and safety nets along the groomed slope.
func _piste() -> void:
	var kit := MeshKit.new()
	var field: Dictionary = data["flight_field"]
	var x: float = field["half_size"][0] + 2.0
	var near: float = field["center"][1] + field["half_size"][1]
	var far: float = field["center"][1] - field["half_size"][1]
	for s: float in [-1.0, 1.0]:
		var previous := Vector3.INF
		for i in int((near - far) / 9.0) + 1:
			var p := ground(s * x, near - i * 9.0)
			kit.rod(mat("paint_red" if s > 0 else "paint_green"), p, p + Vector3.UP * 1.7, 0.035, 8, true)
			if previous != Vector3.INF and i % 4 != 0:
				for h: float in [0.35, 0.75, 1.15]:
					kit.rod(mat("plastic_orange"), previous + Vector3.UP * h, p + Vector3.UP * h, 0.012, 4)
				var middle := (previous + p) * 0.5 + Vector3.UP * 0.75
				var along := (p - previous).normalized()
				var side := along.cross(Vector3.UP).normalized()
				kit.solid(Transform3D(Basis(side, side.cross(along), -along), middle), Vector3(0.05, 0.9, previous.distance_to(p)))
			previous = p
	kit.attach(self)


func _lift() -> void:
	var line: Dictionary = data["lift"]
	var x: float = line["x"]
	var low := ground(x, line["from_z"])
	var high := ground(x, line["to_z"])
	var count := int(line["pylons"])
	var tops: Array[Vector3] = [low + Vector3.UP * 5.4]
	for i in count:
		var p := ground(x, lerpf(line["from_z"], line["to_z"], (i + 1.0) / (count + 1)))
		props.put_at("lift_pylon", p - Vector3.UP * 0.1, 0.0)
		tops.append(p + Vector3.UP * 12.6)
	tops.append(high + Vector3.UP * 5.4)
	var kit := MeshKit.new()
	var up := PackedVector3Array()
	var down := PackedVector3Array()
	for i in tops.size() - 1:
		for k in 10:
			var t := k / 10.0
			var p := tops[i].lerp(tops[i + 1], t) - Vector3.UP * sin(PI * t) * 0.9
			up.append(p + Vector3.RIGHT * ROPE_SIDE)
			down.append(p - Vector3.RIGHT * ROPE_SIDE)
	up.append(tops[-1] + Vector3.RIGHT * ROPE_SIDE)
	down.append(tops[-1] - Vector3.RIGHT * ROPE_SIDE)
	for rope: PackedVector3Array in [up, down]:
		for i in rope.size() - 1:
			kit.rod(mat("steel_dark"), rope[i], rope[i + 1], 0.028, 5, true)
	kit.attach(self)
	_station(low, 0.0)
	_station(high, 180.0)
	for p in up:
		_path.add_point(p)
	for i in range(1, 6):   # round the wheel at the top
		_path.add_point(tops[-1] + Vector3(cos(PI * i / 6.0), 0, -sin(PI * i / 6.0)) * ROPE_SIDE)
	down.reverse()
	for p in down:
		_path.add_point(p)
	for i in range(1, 6):
		_path.add_point(tops[0] + Vector3(-cos(PI * i / 6.0), 0, sin(PI * i / 6.0)) * ROPE_SIDE)
	_path.add_point(up[0])
	var cabins := int(_path.get_baked_length() / 46.0)
	for i in cabins:
		var body := AnimatableBody3D.new()
		body.collision_layer = Mover.LAYER
		body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		var skin := MeshInstance3D.new()
		skin.mesh = PropBatch.get_mesh("gondola", ["car_red", "car_white", "car_yellow"][i % 3])
		body.add_child(skin)
		PropBatch.add_shapes(body, PropBatch.get_item("gondola"), Transform3D.IDENTITY)
		add_child(body)
		_cabins.append(body)
	_move_cabins()


## Open hall with the return wheel. Local -Z faces the slope.
func _station(at_ground: Vector3, heading: float) -> void:
	var kit := MeshKit.new()
	var x := Transform3D(Basis(Vector3.UP, deg_to_rad(heading)), at_ground)
	kit.box(mat("concrete"), x * at(0, 0.0, 2), Vector3(10, 1.0, 14), 0.05, true)
	for sx: float in [-4.6, 4.6]:
		for z: float in [-4.0, 2.0, 8.0]:
			kit.box(mat("wood_dark"), x * at(sx, 3.8, z), Vector3(0.35, 7.0, 0.35), 0.03, true)
		kit.box(mat("wood_light"), x * at(sx, 1.9, 5.0), Vector3(0.14, 2.9, 6.0), 0.0, true)
	kit.box(mat("wood_light"), x * at(0, 3.6, 8.2), Vector3(9.4, 6.4, 0.16), 0.0, true)
	for s: float in [-1.0, 1.0]:
		var slope := Basis(Vector3.BACK, -s * 0.35)
		kit.box(mat("wood_dark"), x * Transform3D(slope, Vector3(s * 2.8, 8.2, 2.0)), Vector3(6.2, 0.18, 14.6), 0.0, true)
		kit.box(mat("snow"), x * Transform3D(slope, Vector3(s * 2.9, 8.45, 2.0)), Vector3(6.2, 0.32, 14.4), 0.12)
	kit.lathe(mat("paint_red"), x * at(0, 5.3, 0), PackedVector2Array([Vector2(0.3, -0.1), Vector2(1.95, -0.1), Vector2(2.12, -0.14), Vector2(2.08, 0.0), Vector2(2.12, 0.14), Vector2(1.95, 0.1), Vector2(0.3, 0.1)]), 32)
	kit.rod(mat("steel_dark"), x * Vector3(0, 0, 0), x * Vector3(0, 7.6, 0), 0.2, 12, true)
	kit.attach(self)
	add_night_lamp(x * Vector3(0, 4.6, 4.0), 16.0, 3.0)


func _physics_process(delta: float) -> void:
	_travelled += delta * SPEED
	_move_cabins()


func _move_cabins() -> void:
	var length := _path.get_baked_length()
	for i in _cabins.size():
		var s := fposmod(_travelled + i * length / _cabins.size(), length)
		_cabins[i].transform = Transform3D(Basis.IDENTITY, _path.sample_baked(s))
