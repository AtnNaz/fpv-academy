class_name OutdoorVegetation
extends Node3D
## Scatters trees, bushes and rocks. Plants of one kind in one map cell share a
## MultiMesh per level of detail, so drawing cost follows distance, not count.

const CELL := 64.0
const VARIANTS := 2
## Start distance of each level of detail (metres).
const LOD_START: Array[float] = [0.0, 75.0, 190.0]

var tree_count := 0

var _terrain: OutdoorTerrain
var _rng := RandomNumberGenerator.new()
var _groups := {}         # [kind, variant, cell] -> Array[Transform3D]
var _lods: Array = []     # [MultiMeshInstance3D, lod]
var _far: Array[MultiMeshInstance3D] = []
var _taken: PackedVector3Array = []   # x, z, radius
var _body: StaticBody3D
var _options := {}
var _water := -1000.0
## On the user's own maps every tree is drawn first and left out afterwards where
## something stands, so that placing one object does not move the whole forest.
var _stable := false
var _blocked: PackedVector3Array = []   # x, z, radius


func build(terrain: OutdoorTerrain, data: Dictionary) -> void:
	_terrain = terrain
	_rng.seed = int(data.get("seed", 1)) + 5
	_options = data.get("vegetation", {})
	_body = StaticBody3D.new()
	_body.add_to_group("trees")
	add_child(_body)
	_water = data.get("water_level", -1000.0)
	_stable = data.get("custom", false)
	if _stable:
		_block(data)
	else:
		_reserve(data)
	for t: Array in data.get("extra_trees", []):
		_place(TreeFactory.NAMES.find(t[0]) as TreeFactory.Kind, Vector2(t[1], t[2]), t[3])
	_scatter_trees()
	_scatter_bushes()
	_scatter_rocks()
	_scatter_far_forest()
	# While a map is being edited, the editor shows the placed trees itself.
	for o: Dictionary in data.get("objects", []) if not data.get("editing", false) else []:
		if o["type"] in ObjectCatalog.TREES:
			_plant(o)
	_commit_groups()
	if data.get("editing", false):
		_body.collision_layer = 0   # the mouse must reach the ground between the trees


## Shorter LOD distances on lower quality.
func set_detail(scale_factor: float) -> void:
	for entry: Array in _lods:
		var instance: MultiMeshInstance3D = entry[0]
		var lod: int = entry[1]
		instance.visibility_range_begin = LOD_START[lod] * scale_factor
		instance.visibility_range_end = LOD_START[lod + 1] * scale_factor if lod < 2 else 0.0
	# The distant forest is scattered at random, so its first part is a thinner one.
	for forest in _far:
		forest.multimesh.visible_instance_count = int(forest.multimesh.instance_count * minf(scale_factor / 0.45, 1.0) ** 1.5)


func _reserve(data: Dictionary) -> void:
	_reserve_tracks(data.get("base", data["id"]))
	for a: Array in data.get("clear_areas", []):
		_taken.append(Vector3(a[0], a[1], a[2]))
	for b: Dictionary in data.get("buildings", []):
		_taken.append(Vector3(b["position"][0], b["position"][1], float(b["pad_radius"]) * 1.15))
	for g: Dictionary in data.get("gates", []):
		var center := Vector2(g["position"][0], g["position"][1])
		_taken.append(Vector3(center.x, center.y, 6.0))
		# Keep the approach on both sides of a gate open.
		var forward := Vector2.UP.rotated(-deg_to_rad(g["heading_deg"]))
		for d: float in [-16.0, -9.0, 9.0, 16.0]:
			var p := center + forward * d
			_taken.append(Vector3(p.x, p.y, 5.0))


## Built-in tracks and lessons use this ground too, so their lines stay open.
func _reserve_tracks(map_id: String) -> void:
	for track in TrackData.list_all():
		if not track.builtin or track.map != map_id:
			continue
		for i in track.gates.size():
			var a := track.gates[i].position
			var b := track.gates[(i + 1) % track.gates.size()].position
			for k in 9:
				var p := a.lerp(b, k / 8.0)
				_taken.append(Vector3(p.x, p.z, 5.0))


## Where the trees of a designed map have to give way.
func _block(data: Dictionary) -> void:
	var spawn: Array = data["spawn"]["position"]
	_blocked.append(Vector3(spawn[0], spawn[1], 11.0))
	for o: Dictionary in data["objects"]:
		var radius := ObjectCatalog.get_radius(o) + 1.8
		_blocked.append(Vector3(o["x"], o["z"], radius))
		if ObjectCatalog.GATES.has(o["type"]) and o["type"] != "flag":
			# Keep the approach on both sides of a gate open.
			var forward := Vector2.UP.rotated(-deg_to_rad(o["yaw"]))
			for d: float in [-16.0, -9.0, 9.0, 16.0]:
				_blocked.append(Vector3(o["x"] + forward.x * d, o["z"] + forward.y * d, 5.0))
	for s: Array in data["strokes"]:
		if s[0] == "clear":
			_blocked.append(Vector3(s[1], s[2], s[3]))


func _is_blocked(p: Vector2, radius: float) -> bool:
	for b in _blocked:
		if Vector2(b.x, b.y).distance_squared_to(p) < (b.z + radius * 0.5) * (b.z + radius * 0.5):
			return true
	for offset: Vector2 in [Vector2.ZERO, Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		var splat := _terrain.get_splat(p.x + offset.x, p.y + offset.y)
		if maxf(maxf(splat.r, splat.g), splat.b) > 0.1:
			return true
	return not _is_on_dry_slope(p)


## A tree the user placed. It stays where it is, even in water or on a road.
func _plant(o: Dictionary) -> void:
	var kind := TreeFactory.NAMES.find(o["type"]) as TreeFactory.Kind
	var p := Vector2(o["x"], o["z"])
	var size := float(o["scale"])
	_add_tree(kind, 0, Transform3D(Basis(Vector3.UP, deg_to_rad(o["yaw"])).scaled(Vector3.ONE * size),
		Vector3(p.x, _terrain.get_height(p.x, p.y) + float(o["y"]) - 0.05, p.y)), size)


func _is_free(p: Vector2, radius: float) -> bool:
	for t in _taken:
		if Vector2(t.x, t.y).distance_squared_to(p) < (t.z + radius) * (t.z + radius):
			return false
	if _stable:
		return true
	for offset: Vector2 in [Vector2.ZERO, Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		var splat := _terrain.get_splat(p.x + offset.x, p.y + offset.y)
		if splat.r > 0.1 or splat.g > 0.1 or splat.b > 0.1:
			return false
	return true


## Neither on a cliff nor under water.
func _is_gentle(p: Vector2) -> bool:
	return _stable or _is_on_dry_slope(p)


func _is_on_dry_slope(p: Vector2) -> bool:
	var h := _terrain.get_height(p.x, p.y)
	return h > _water + 0.6 and absf(_terrain.get_height(p.x + 1.5, p.y) - h) < 1.4 and absf(_terrain.get_height(p.x, p.y + 1.5) - h) < 1.4


func _place(kind: TreeFactory.Kind, p: Vector2, size: float) -> void:
	var y := _terrain.get_height(p.x, p.y)
	var xform := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(
		Vector3(size, size * _rng.randf_range(0.92, 1.1), size)), Vector3(p.x, y - 0.05, p.y))
	var variant := _rng.randi() % VARIANTS
	if kind != TreeFactory.Kind.BUSH:
		tree_count += 1
	if not _stable or not _is_blocked(p, 2.6 if kind != TreeFactory.Kind.BUSH else 0.8):
		_add_tree(kind, variant, xform, size)


func _add_tree(kind: TreeFactory.Kind, variant: int, xform: Transform3D, size: float) -> void:
	var p := xform.origin
	var key := [kind, variant, Vector2i((Vector2(p.x, p.z) / CELL).floor())]
	if not _groups.has(key):
		_groups[key] = []
	_groups[key].append(xform)
	if kind != TreeFactory.Kind.BUSH:
		var trunk := CylinderShape3D.new()
		trunk.radius = float(TreeFactory.TRUNK_RADII[kind]) * size
		trunk.height = float(TreeFactory.HEIGHTS[kind]) * size * 0.8
		var node := CollisionShape3D.new()
		node.shape = trunk
		node.position = p + Vector3.UP * (0.05 + trunk.height * 0.5)
		_body.add_child(node)


func _scatter_trees() -> void:
	var groves := FastNoiseLite.new()
	groves.seed = 44
	groves.frequency = 0.013
	var attempts := 0
	while tree_count < int(_options.get("trees", 620)) and attempts < 9000:
		attempts += 1
		var p := Vector2(_rng.randf_range(-246, 246), _rng.randf_range(-246, 246))
		var from_center := (p + Vector2(0, 50)).length()
		# Groves in the park, dense forest towards the border.
		var density := smoothstep(0.02, 0.35, groves.get_noise_2d(p.x, p.y)) * 0.8
		density = maxf(density, smoothstep(150.0, 215.0, from_center))
		density = maxf(density, 0.05)
		if _rng.randf() > density or not _is_free(p, 2.6) or not _is_gentle(p):
			continue
		var pine := groves.get_noise_2d(p.x * 0.7 + 300.0, p.y * 0.7) > 0.0
		var kind := TreeFactory.Kind.PINE if pine else TreeFactory.Kind.OAK
		var chance := _rng.randf()
		if chance < 0.2:
			kind = TreeFactory.Kind.BIRCH
		elif chance < 0.3 and not pine:
			kind = TreeFactory.Kind.POPLAR
		if _options.has("mix"):
			kind = _pick(_options["mix"])
		_place(kind, p, _rng.randf_range(0.72, 1.2))
		_taken.append(Vector3(p.x, p.y, 1.6))


## Kind by weight, from {"pine": 3, "birch": 1}.
func _pick(weights: Dictionary) -> TreeFactory.Kind:
	var total := 0.0
	for w: float in weights.values():
		total += w
	var at := _rng.randf() * total
	for name: String in weights:
		at -= weights[name]
		if at <= 0.0:
			return TreeFactory.NAMES.find(name) as TreeFactory.Kind
	return TreeFactory.Kind.OAK


func _scatter_bushes() -> void:
	var placed := 0
	for i in 2500:
		if placed >= int(_options.get("bushes", 240)):
			break
		var p := Vector2(_rng.randf_range(-200, 200), _rng.randf_range(-220, 180))
		if _is_free(p, 0.8) and _is_gentle(p):
			_place(TreeFactory.Kind.BUSH, p, _rng.randf_range(0.6, 1.3))
			placed += 1


func _scatter_rocks() -> void:
	var meshes: Array[ArrayMesh] = [_rock(1), _rock(2), _rock(3)]
	var transforms: Array = [[], [], []]
	for i in 700:
		var p := Vector2(_rng.randf_range(-190, 190), _rng.randf_range(-210, 170))
		if not _is_free(p, 0.6) or _rng.randf() > 0.16 or not _is_gentle(p):
			continue
		var size := pow(_rng.randf(), 2.5) * 1.3 + 0.18
		var xform := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size),
			Vector3(p.x, _terrain.get_height(p.x, p.y), p.y))
		if _stable and _is_blocked(p, 0.6):
			continue
		transforms[i % 3].append(xform)
		if size > 0.35:
			var shape := SphereShape3D.new()
			shape.radius = size * 0.62
			var node := CollisionShape3D.new()
			node.shape = shape
			node.position = xform.origin
			_body.add_child(node)
	for i in 3:
		var instance := _multimesh(meshes[i], transforms[i])
		instance.visibility_range_end = 160.0
		add_child(instance)


func _rock(seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.6
	var kit := MeshKit.new()
	var material := SurfaceLibrary.get_material(_options.get("rock", "rock"))
	var at := func(u: int, v: int) -> Vector3:
		var a := TAU * (u % 12) / 12.0
		var b := PI * v / 7.0
		var d := Vector3(cos(a) * sin(b), cos(b), sin(a) * sin(b))
		return d * Vector3(1, 0.68, 0.85) * (0.72 + 0.55 * noise.get_noise_3dv(d * 1.4))
	for v in 7:
		for u in 12:
			var a: Vector3 = at.call(u, v)
			var b: Vector3 = at.call(u + 1, v)
			var c: Vector3 = at.call(u + 1, v + 1)
			var d: Vector3 = at.call(u, v + 1)
			var uv := Vector2(u, v) * 0.4
			for t: Array in [[a, b, c], [a, c, d]]:
				var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0])
				if n.length_squared() < 1e-9:
					continue
				n = n.normalized() * signf(n.dot(t[0] + t[1] + t[2]))
				kit.triangle(material, t[0], t[1], t[2], n, n, n, uv, uv + Vector2(0.4, 0), uv + Vector2(0.4, 0.4))
	return kit.build_mesh()


## Cheap trees on the hills beyond the playable area.
func _scatter_far_forest() -> void:
	var weights: Dictionary = _options.get("far_mix", {"pine": 0.6, "oak": 0.4})
	var transforms := {}
	for i in int(_options.get("far_trees", 5200)):
		var angle := _rng.randf() * TAU
		var p := Vector2.from_angle(angle) * lerpf(262.0, 760.0, pow(_rng.randf(), 1.5))
		if maxf(absf(p.x), absf(p.y)) < 260.0:
			continue
		var y := _terrain.far_height(p.x, p.y)
		if y < _water + 1.0:
			continue
		var kind := _pick(weights)
		if not transforms.has(kind):
			transforms[kind] = []
		var size := _rng.randf_range(0.9, 1.5)
		transforms[kind].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size),
			Vector3(p.x, y - 1.2, p.y)))
	for kind: TreeFactory.Kind in transforms:
		var instance := _multimesh(TreeFactory.create(kind, 2, 0), transforms[kind])
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		_far.append(instance)


func _commit_groups() -> void:
	var meshes := {}
	for key: Array in _groups:
		for lod in 3:
			var mesh_key := [key[0], key[1], lod]
			if not meshes.has(mesh_key):
				meshes[mesh_key] = TreeFactory.create(key[0], lod, key[1])
			var instance := _multimesh(meshes[mesh_key], _groups[key])
			if lod == 2:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(instance)
			_lods.append([instance, lod])
	set_detail(1.0)
	_groups.clear()


func _multimesh(mesh: Mesh, transforms: Array) -> MultiMeshInstance3D:
	# Instances are stored relative to their centre, because visibility ranges
	# are measured from the node.
	var center := Vector3.ZERO
	for t: Transform3D in transforms:
		center += t.origin
	if not transforms.is_empty():
		center /= transforms.size()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		var t: Transform3D = transforms[i]
		t.origin -= center
		multimesh.set_instance_transform(i, t)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.position = center
	return instance
