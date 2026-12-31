class_name OutdoorTerrain
extends Node3D
## Rolling ground with matching collision, painted paths, distant hills and grass.

const SIZE := 512.0
const CELL := 2.0
const CELLS := 256            # per side
const CHUNK := 32             # cells per chunk side
const EDGE_HEIGHT := 9.0
const SPLAT := 1024
const GRASS_PATCH := 80.0
## Sculpted ground stays between these heights.
const LOWEST := -14.0
const HIGHEST := 70.0

var height_texture: ImageTexture
var splat_texture: ImageTexture
var ground_material: ShaderMaterial

var _heights := PackedFloat32Array()
var _grass: MultiMeshInstance3D
var _splat_image: Image
var _data := {}
var _edge := EDGE_HEIGHT
var _far_noise := FastNoiseLite.new()
var _mountain_noise := FastNoiseLite.new()
var _chunks := {}             # Vector2i -> [MeshInstance3D, CollisionShape3D]
var _chunk_indices := PackedInt32Array()


func build(data: Dictionary) -> void:
	_data = data
	_edge = data.get("edge_height", EDGE_HEIGHT)
	_far_noise.seed = 91
	_far_noise.frequency = 0.0016
	_far_noise.fractal_octaves = 4
	_mountain_noise.seed = int(data.get("seed", 1))
	_mountain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_mountain_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_mountain_noise.frequency = 0.0009
	_mountain_noise.fractal_octaves = 4
	_generate_heights(data)
	_paint_splat(data)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/worn_ground.gdshader") if data.get("theme", "") == "ruins" else preload("res://shaders/terrain.gdshader")
	_set_ground_parameters(material)
	ground_material = material
	_build_chunks(material)
	_build_far_land()
	_build_grass()
	if data.has("water_level"):
		_build_water(data["water_level"])


func get_height(x: float, z: float) -> float:
	var fx := clampf((x + SIZE * 0.5) / CELL, 0.0, CELLS - 0.001)
	var fz := clampf((z + SIZE * 0.5) / CELL, 0.0, CELLS - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	fx -= ix
	fz -= iz
	var row := CELLS + 1
	var a := _heights[iz * row + ix]
	var b := _heights[iz * row + ix + 1]
	var c := _heights[(iz + 1) * row + ix]
	var d := _heights[(iz + 1) * row + ix + 1]
	# Same diagonal split as the mesh, so objects sit exactly on the triangles.
	if fx + fz < 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


func get_splat(x: float, z: float) -> Color:
	var image_position := (Vector2(x, z) / SIZE + Vector2(0.5, 0.5)) * SPLAT
	return _splat_image.get_pixel(clampi(int(image_position.x), 0, SPLAT - 1),
		clampi(int(image_position.y), 0, SPLAT - 1))


func is_grass_shown() -> bool:
	return _grass.visible


## Grass density: fraction of the full clump pool.
func set_grass_density(fraction: float) -> void:
	fraction *= float(_data.get("grass", 1.0))
	_grass.visible = fraction > 0.0
	_grass.multimesh.visible_instance_count = int(_grass.multimesh.instance_count * fraction)


func set_wind(wind: Vector3) -> void:
	(_grass.material_override as ShaderMaterial).set_shader_parameter("wind", wind)


func _generate_heights(data: Dictionary) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = int(data.get("seed", 1))
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.0085
	noise.fractal_octaves = 4
	var row := CELLS + 1
	_heights.resize(row * row)
	for iz in row:
		for ix in row:
			var x := ix * CELL - SIZE * 0.5
			var z := iz * CELL - SIZE * 0.5
			var n := noise.get_noise_2d(x, z)
			# Gentle in the flying area, hilly towards the edge of the map.
			var from_center := Vector2(x, z + 50.0).length()
			var h := n * lerpf(1.6, 13.0, smoothstep(75.0, 190.0, from_center)) \
				+ smoothstep(110.0, 240.0, from_center) * 7.0
			h *= float(data.get("relief", 1.0))
			var edge := maxf(absf(x), absf(z))
			h = _shape_height(x, z, h, noise)
			_heights[iz * row + ix] = lerpf(h, edge_level(x, z), smoothstep(225.0, 256.0, edge))

	var pads: Array = [[data["spawn"]["position"], 9.0]]
	for b: Dictionary in data.get("buildings", []):
		pads.append([b["position"], float(b["pad_radius"])])
	for pad: Array in pads:
		_flatten(Vector2(pad[0][0], pad[0][1]), pad[1])
	if data.has("level_yard"):
		_level_yard(data["level_yard"])
	if data.get("shape", "") == "coast":
		_cut_coast(noise)
	for stroke: Array in data.get("strokes", []):
		_sculpt(stroke)


## Large landforms on top of the noise. data["shape"] names one.
func _shape_height(x: float, z: float, h: float, noise: FastNoiseLite) -> float:
	match _data.get("shape", ""):
		"canyon":
			# Two rock steps on either side of a winding dry river.
			var c: Dictionary = _data["canyon"]
			var d := INF
			for points: Array in c["lines"]:
				for i in points.size() - 1:
					var a := Vector2(points[i][0], points[i][1])
					var b := Vector2(points[i + 1][0], points[i + 1][1])
					d = minf(d, Vector2(x, z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b)))
			d += noise.get_noise_2d(x * 2.6 + 90.0, z * 2.6) * 11.0 + noise.get_noise_2d(x * 7.0, z * 7.0) * 3.0
			var half := float(c["width"]) * 0.5
			return h * 0.22 + smoothstep(half, half + 5.0, d) * 13.0 + smoothstep(half + 15.0, half + 21.0, d) * 13.0
		"slope":
			return h * 0.55 + edge_level(x, z) - _edge
	return h


## Height at the border of the detailed terrain, where the far land takes over.
func edge_level(_x: float, z: float) -> float:
	match _data.get("shape", ""):
		"slope":
			return _edge - z * 0.13
		"coast":
			return lerpf(-9.0, _edge, smoothstep(-10.0, 60.0, z - float(_data["shore_z"])))
	return _edge


## Sea in front of a straight quay at shore_z.
func _cut_coast(noise: FastNoiseLite) -> void:
	var row := CELLS + 1
	var shore: float = _data["shore_z"]
	for iz in row:
		var z := iz * CELL - SIZE * 0.5
		if z > shore:
			continue
		for ix in row:
			var x := ix * CELL - SIZE * 0.5
			_heights[iz * row + ix] = -9.0 + noise.get_noise_2d(x, z) * 1.5


## Flat building ground at height 0 with embankments around it.
func _level_yard(yard: Dictionary) -> void:
	var half := Vector2(yard["half_size"][0], yard["half_size"][1])
	var middle := Vector2(yard.get("center", [0, 0])[0], yard.get("center", [0, 0])[1])
	var row := CELLS + 1
	for iz in row:
		for ix in row:
			var p := Vector2(ix * CELL - SIZE * 0.5, iz * CELL - SIZE * 0.5)
			var outside := ((p - middle).abs() - half).max(Vector2.ZERO).length()
			var i := iz * row + ix
			_heights[i] = lerpf(0.0, _heights[i], smoothstep(4.0, 60.0, outside))


## Levels a disc at the average height of its centre, with a soft edge.
func _flatten(center: Vector2, radius: float) -> void:
	var level := get_height(center.x, center.y)
	var reach := radius * 1.9
	var row := CELLS + 1
	var low := ((center - Vector2.ONE * reach + Vector2.ONE * SIZE * 0.5) / CELL).floor()
	var high := ((center + Vector2.ONE * reach + Vector2.ONE * SIZE * 0.5) / CELL).ceil()
	for iz in range(maxi(int(low.y), 0), mini(int(high.y), CELLS) + 1):
		for ix in range(maxi(int(low.x), 0), mini(int(high.x), CELLS) + 1):
			var p := Vector2(ix * CELL - SIZE * 0.5, iz * CELL - SIZE * 0.5)
			var weight := smoothstep(reach, radius * 1.05, p.distance_to(center))
			var i := iz * row + ix
			_heights[i] = lerpf(_heights[i], level, weight)


func _paint_splat(data: Dictionary) -> void:
	var bytes := PackedByteArray()
	bytes.resize(SPLAT * SPLAT * 3)
	# Mown flying field (green channel).
	var field: Dictionary = data.get("flight_field", {"center": [0, 0], "half_size": [0, 0]})
	var c := Vector2(field["center"][0], field["center"][1])
	var half := Vector2(field["half_size"][0], field["half_size"][1])
	if half != Vector2.ZERO:
		_paint_rounded_rect(bytes, 1, c, half, 10.0)
	if data.has("level_yard"):
		# Paved: no grass or trees grow here.
		var paved: Array = data["level_yard"]["half_size"]
		var at: Array = data["level_yard"].get("center", [0, 0])
		if data["level_yard"].get("paved", true):
			_paint_rounded_rect(bytes, 2, Vector2(at[0], at[1]), Vector2(paved[0], paved[1]), 2.0)
	_paint_disc(bytes, 1, Vector2(data["spawn"]["position"][0], data["spawn"]["position"][1]), 13.0, 3.0)
	for area: Array in data.get("hard_areas", []):   # [x, z, half width, half depth]
		_paint_rounded_rect(bytes, 2, Vector2(area[0], area[1]), Vector2(area[2], area[3]), 0.5)
	# Launch pad: marked as paved, so no grass grows through it.
	_paint_disc(bytes, 2, Vector2(data["spawn"]["position"][0], data["spawn"]["position"][1]), 2.0, 0.5)
	for path: Dictionary in data.get("paths", []):
		_paint_path(bytes, path)
	for b: Dictionary in data.get("buildings", []):
		var p := Vector2(b["position"][0], b["position"][1])
		_paint_disc(bytes, 0, p, float(b["pad_radius"]) * 0.72, 2.5)
	for stroke: Array in data.get("strokes", []):
		_paint_stroke(bytes, stroke)
	_splat_image = Image.create_from_data(SPLAT, SPLAT, false, Image.FORMAT_RGB8, bytes)
	var with_mipmaps := _splat_image.duplicate() as Image
	with_mipmaps.generate_mipmaps()
	splat_texture = ImageTexture.create_from_image(with_mipmaps)


# --- brushes of the map designer ------------------------------------------------

## stroke: [brush, x, z, radius, strength]. Changes heights only.
func _sculpt(stroke: Array) -> void:
	var brush: String = stroke[0]
	if not brush in ["raise", "lower", "flat", "smooth"]:
		return
	var center := Vector2(stroke[1], stroke[2])
	var radius := float(stroke[3])
	var amount := float(stroke[4])
	var row := CELLS + 1
	var area := _get_cells(center, radius)
	var before := _heights.duplicate() if brush == "smooth" else PackedFloat32Array()
	for iz in range(area.position.y, area.end.y + 1):
		for ix in range(area.position.x, area.end.x + 1):
			var p := Vector2(ix * CELL - SIZE * 0.5, iz * CELL - SIZE * 0.5)
			var d := p.distance_to(center) / radius
			# The rim joins the far land and must keep its height.
			var weight := (1.0 - smoothstep(0.0, 1.0, d)) * smoothstep(252.0, 236.0, maxf(absf(p.x), absf(p.y)))
			if weight <= 0.0:
				continue
			var i := iz * row + ix
			match brush:
				"raise": _heights[i] += amount * weight
				"lower": _heights[i] -= amount * weight
				"flat": _heights[i] = lerpf(_heights[i], amount, clampf(weight * 3.0, 0.0, 1.0))
				"smooth":
					var sum := 0.0
					for oz: int in [-1, 0, 1]:
						for ox: int in [-1, 0, 1]:
							sum += before[clampi(iz + oz, 0, CELLS) * row + clampi(ix + ox, 0, CELLS)]
					_heights[i] = lerpf(_heights[i], sum / 9.0, clampf(weight * amount, 0.0, 1.0))
			_heights[i] = clampf(_heights[i], LOWEST, HIGHEST)


func _paint_stroke(bytes: PackedByteArray, stroke: Array) -> void:
	var center := Vector2(stroke[1], stroke[2])
	var radius := float(stroke[3])
	match stroke[0]:
		"path": _paint_disc(bytes, 0, center, radius, 0.9)
		"lawn": _paint_disc(bytes, 1, center, radius, 1.5)
		"paved": _paint_disc(bytes, 2, center, radius, 0.4)
		"clean":
			var s := SPLAT / SIZE
			var middle := (center + Vector2.ONE * SIZE * 0.5) * s
			var reach := int(ceilf(radius * s))
			for y in range(maxi(int(middle.y) - reach, 0), mini(int(middle.y) + reach + 1, SPLAT)):
				for x in range(maxi(int(middle.x) - reach, 0), mini(int(middle.x) + reach + 1, SPLAT)):
					if Vector2(x + 0.5, y + 0.5).distance_to(middle) < reach:
						for channel in 3:
							bytes[(y * SPLAT + x) * 3 + channel] = 0


## Applies a stroke to the ground on screen.
func apply_stroke(stroke: Array) -> void:
	if stroke[0] in ["raise", "lower", "flat", "smooth"]:
		_sculpt(stroke)
		_refresh_chunks(_get_cells(Vector2(stroke[1], stroke[2]), stroke[3]))
	elif stroke[0] != "clear":
		var bytes := _splat_image.get_data()
		_paint_stroke(bytes, stroke)
		_splat_image.set_data(SPLAT, SPLAT, false, Image.FORMAT_RGB8, bytes)
		var with_mipmaps := _splat_image.duplicate() as Image
		with_mipmaps.generate_mipmaps()
		splat_texture.update(with_mipmaps)


## Collision and grass follow once a stroke is finished.
func finish_strokes(strokes: Array) -> void:
	var touched := {}
	for stroke: Array in strokes:
		if stroke[0] in ["raise", "lower", "flat", "smooth"]:
			var cells := _get_cells(Vector2(stroke[1], stroke[2]), stroke[3])
			for key in _get_chunks(cells):
				touched[key] = true
	if touched.is_empty():
		return
	for key: Vector2i in touched:
		_chunks[key][1].shape = (_chunks[key][0].mesh as ArrayMesh).create_trimesh_shape()
	var image := Image.create_from_data(CELLS + 1, CELLS + 1, false, Image.FORMAT_RF, _heights.to_byte_array())
	image.convert(Image.FORMAT_RH)
	height_texture.update(image)


func _get_cells(center: Vector2, radius: float) -> Rect2i:
	var low := ((center - Vector2.ONE * radius + Vector2.ONE * SIZE * 0.5) / CELL).floor()
	var high := ((center + Vector2.ONE * radius + Vector2.ONE * SIZE * 0.5) / CELL).ceil()
	var from := Vector2i(clampi(int(low.x), 0, CELLS), clampi(int(low.y), 0, CELLS))
	return Rect2i(from, Vector2i(clampi(int(high.x), 0, CELLS), clampi(int(high.y), 0, CELLS)) - from)


func _get_chunks(cells: Rect2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	# One cell more on every side, because normals look at their neighbours.
	for cz in range(maxi(cells.position.y - 1, 0) / CHUNK, mini(cells.end.y + 1, CELLS - 1) / CHUNK + 1):
		for cx in range(maxi(cells.position.x - 1, 0) / CHUNK, mini(cells.end.x + 1, CELLS - 1) / CHUNK + 1):
			found.append(Vector2i(cx, cz))
	return found


func _refresh_chunks(cells: Rect2i) -> void:
	for key in _get_chunks(cells):
		_chunks[key][0].mesh = _build_chunk_mesh(key.x, key.y)


func _paint_disc(bytes: PackedByteArray, channel: int, center: Vector2, radius: float, soft: float) -> void:
	var s := SPLAT / SIZE
	var middle := (center + Vector2.ONE * SIZE * 0.5) * s
	var reach := int(ceilf((radius + soft) * s))
	for y in range(maxi(int(middle.y) - reach, 0), mini(int(middle.y) + reach + 1, SPLAT)):
		for x in range(maxi(int(middle.x) - reach, 0), mini(int(middle.x) + reach + 1, SPLAT)):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(middle) / s
			var value := int(255.0 * smoothstep(radius + soft, radius - soft * 0.5, d))
			var i := (y * SPLAT + x) * 3 + channel
			if value > bytes[i]:
				bytes[i] = value


func _paint_rounded_rect(bytes: PackedByteArray, channel: int, center: Vector2, half: Vector2, corner: float) -> void:
	var s := SPLAT / SIZE
	var low := ((center - half + Vector2.ONE * SIZE * 0.5) * s).floor()
	var high := ((center + half + Vector2.ONE * SIZE * 0.5) * s).ceil()
	for y in range(int(low.y) - 4, int(high.y) + 5):
		for x in range(int(low.x) - 4, int(high.x) + 5):
			var p := Vector2(x + 0.5, y + 0.5) / s - Vector2.ONE * SIZE * 0.5 - center
			var q := p.abs() - half + Vector2.ONE * corner
			var d := q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - corner
			var i := (y * SPLAT + x) * 3 + channel
			bytes[i] = maxi(bytes[i], int(255.0 * smoothstep(0.8, -0.8, d)))


func _paint_path(bytes: PackedByteArray, path: Dictionary) -> void:
	var curve := Curve2D.new()
	var points: Array = path["points"]
	for i in points.size():
		var p := Vector2(points[i][0], points[i][1])
		var before: Array = points[maxi(i - 1, 0)]
		var after: Array = points[mini(i + 1, points.size() - 1)]
		var tangent := Vector2(after[0] - before[0], after[1] - before[1]) / 6.0
		curve.add_point(p, -tangent, tangent)
	var length := curve.get_baked_length()
	var travelled := 0.0
	while travelled < length:
		_paint_disc(bytes, 0, curve.sample_baked(travelled), float(path["width"]) * 0.5, 0.9)
		travelled += 0.6


func _normal_at(ix: int, iz: int) -> Vector3:
	var row := CELLS + 1
	var left := _heights[iz * row + maxi(ix - 1, 0)]
	var right := _heights[iz * row + mini(ix + 1, CELLS)]
	var back := _heights[maxi(iz - 1, 0) * row + ix]
	var front := _heights[mini(iz + 1, CELLS) * row + ix]
	return Vector3(left - right, CELL * 2.0, back - front).normalized()


func _build_chunks(material: Material) -> void:
	var indices := PackedInt32Array()
	var side := CHUNK + 1
	for z in CHUNK:
		for x in CHUNK:
			var a := z * side + x
			indices.append_array(PackedInt32Array([a, a + 1, a + side, a + 1, a + side + 1, a + side]))
	_chunk_indices = indices
	var body := StaticBody3D.new()
	add_child(body)
	for cz in CELLS / CHUNK:
		for cx in CELLS / CHUNK:
			var mesh := _build_chunk_mesh(cx, cz)
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			instance.material_override = material
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(instance)
			var shape := CollisionShape3D.new()
			shape.shape = mesh.create_trimesh_shape()
			body.add_child(shape)
			_chunks[Vector2i(cx, cz)] = [instance, shape]


func _build_chunk_mesh(cx: int, cz: int) -> ArrayMesh:
	var row := CELLS + 1
	var side := CHUNK + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for z in side:
		for x in side:
			var ix := cx * CHUNK + x
			var iz := cz * CHUNK + z
			vertices.append(Vector3(ix * CELL - SIZE * 0.5, _heights[iz * row + ix], iz * CELL - SIZE * 0.5))
			normals.append(_normal_at(ix, iz))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = _chunk_indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Coarse hills outside the flyable area. No collision: the drone is returned
## before it can get there.
func _build_far_land() -> void:
	# Jagged mountains need a finer mesh than rolling hills.
	var fine: bool = _data.get("theme", "") == "ruins"
	var STEP := 40.0 if fine else 64.0
	var HALF := 64 if fine else 28
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var side := HALF * 2 + 1
	for z in range(-HALF, HALF + 1):
		for x in range(-HALF, HALF + 1):
			vertices.append(Vector3(x * STEP, far_height(x * STEP, z * STEP), z * STEP))
	for z in HALF * 2:
		for x in HALF * 2:
			if absf(x + 0.5 - HALF) * STEP < SIZE * 0.5 and absf(z + 0.5 - HALF) * STEP < SIZE * 0.5:
				continue  # covered by the detailed terrain
			var a := z * side + x
			indices.append_array(PackedInt32Array([a, a + 1, a + side, a + 1, a + side + 1, a + side]))
	var normals := PackedVector3Array()
	for v in vertices:
		var e := STEP * 0.5
		normals.append(Vector3(
			far_height(v.x - e, v.z) - far_height(v.x + e, v.z), STEP,
			far_height(v.x, v.z - e) - far_height(v.x, v.z + e)).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/terrain.gdshader")
	_set_ground_parameters(material)
	material.set_shader_parameter("far_land", true)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func far_height(x: float, z: float) -> float:
	var d := maxf(absf(x), absf(z)) - SIZE * 0.5
	var base := edge_level(clampf(x, -SIZE * 0.5, SIZE * 0.5), clampf(z, -SIZE * 0.5, SIZE * 0.5))
	if d <= 0.0:
		return base
	var ridge := 1.0 - absf(_far_noise.get_noise_2d(x, z)) * 2.0
	var hills: Array = _data.get("far_hills", [35.0, 130.0])
	var rise := smoothstep(0.0, 900.0, d) * (float(hills[0]) + maxf(ridge, 0.0) * float(hills[1]))
	if _data.get("theme", "") == "ruins":
		var peaks := clampf(_mountain_noise.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)
		return base + smoothstep(60.0, 1700.0, d) * (float(hills[0]) + pow(peaks, 1.7) * float(hills[1]))
	match _data.get("shape", ""):
		"canyon":
			# Table mountains: flat tops, steep sides.
			var mesa := smoothstep(0.02, 0.09, _far_noise.get_noise_2d(x * 2.2 + 400.0, z * 2.2))
			return base + smoothstep(60.0, 260.0, d) * mesa * (45.0 + 40.0 * _far_noise.get_noise_2d(z, x))
		"coast":
			var inland := smoothstep(-60.0, 300.0, z - float(_data["shore_z"]))
			return lerpf(-9.0, maxf(base, 3.0) + rise, inland)
	return base + rise


func _build_water(level: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/water.gdshader")
	material.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
	plane.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = plane
	instance.position.y = level
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _set_ground_parameters(material: ShaderMaterial) -> void:
	material.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
	material.set_shader_parameter("splat_tex", splat_texture)
	material.set_shader_parameter("terrain_size", SIZE)
	material.set_shader_parameter("asphalt", 1.0 if _data.get("custom", false) else 0.0)
	material.set_shader_parameter("theme", ["meadow", "desert", "snow", "autumn", "ruins"].find(_data.get("theme", "meadow")))


func _build_grass() -> void:
	# Half floats: 32-bit float textures cannot be filtered on every GPU.
	var image := Image.create_from_data(CELLS + 1, CELLS + 1, false, Image.FORMAT_RF,
		_heights.to_byte_array())
	image.convert(Image.FORMAT_RH)
	height_texture = ImageTexture.create_from_image(image)

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _grass_clump()
	const PER_SIDE := 210
	multimesh.instance_count = PER_SIDE * PER_SIDE
	var order := range(PER_SIDE * PER_SIDE)
	# Shuffled, so that drawing only the first part thins the grass evenly.
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	var spacing := GRASS_PATCH / PER_SIDE
	for i in order.size():
		var cell: int = order[i]
		var p := Vector3((cell % PER_SIDE + rng.randf()) * spacing, 0.0,
			(cell / PER_SIDE + rng.randf()) * spacing)
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/grass.gdshader")
	_set_ground_parameters(material)
	material.set_shader_parameter("height_tex", height_texture)
	material.set_shader_parameter("patch_size", GRASS_PATCH)
	_grass = MultiMeshInstance3D.new()
	_grass.multimesh = multimesh
	_grass.material_override = material
	_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves the clumps, so the engine must not cull by their old place.
	_grass.custom_aabb = AABB(Vector3(-SIZE, -50, -SIZE), Vector3(SIZE * 2, 200, SIZE * 2))
	add_child(_grass)


func _grass_clump() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	for i in 9:
		var root := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		var facing := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
		var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.14
		var height := rng.randf_range(0.20, 0.38)
		var w := facing * rng.randf_range(0.013, 0.021)
		var mid := root + lean * 0.35 + Vector3.UP * height * 0.6
		var top := root + lean + Vector3.UP * height
		for v: Array in [[root - w, 0.0], [root + w, 0.0], [mid + w * 0.8, 0.6],
				[root - w, 0.0], [mid + w * 0.8, 0.6], [mid - w * 0.8, 0.6],
				[mid - w * 0.8, 0.6], [mid + w * 0.8, 0.6], [top, 1.0]]:
			vertices.append(v[0])
			uvs.append(Vector2(0, v[1]))
			normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
