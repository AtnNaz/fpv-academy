class_name TrackGenerator
extends RefCounted
## Draws a new race track on any map. The same seed always gives the same track,
## so a whole class can fly the track of the day.

const HEIGHTS := {"square": 3.95, "start": 3.5, "arch": 3.8, "tower": 6.8}
const HALF_WIDTHS := {"square": 1.9, "start": 3.2, "arch": 2.2, "tower": 1.9}

var _env: SimEnvironment
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()


static func get_daily_seed() -> int:
	return hash("day " + Time.get_date_string_from_system())


## The physics world must already know the map. Returns null when nothing fits.
func generate(environment: SimEnvironment, map: String, seed_value: int) -> TrackData:
	_env = environment
	_space = environment.get_world_3d().direct_space_state
	_rng.seed = seed_value
	for attempt in 160:
		var centers := _draw_loop(1.0 - attempt / 400.0)
		var track := _place_gates(map, centers) if not centers.is_empty() else null
		if track != null:
			return track
	# Narrow maps: vary the line that is known to fit, less and less.
	for attempt in 600:
		var track := _place_gates(map, _vary_known_line(6.0 * (1.0 - attempt / 600.0)))
		if track != null:
			return track
	return null


## The map's own gates, moved, thinned out, and flown from another gate or backwards.
## A map without gates of its own can name the places in "race_line".
func _vary_known_line(shift: float) -> Array[Vector3]:
	var places: Array = _env.data.get("race_line", (_env.data["gates"] as Array).map(func(g: Dictionary) -> Array: return g["position"]))
	var known: Array = places.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))
	if known.size() < 4:
		return []   # a map of the user need not have gates
	if _rng.randf() < 0.5:
		known.reverse()
	var first := _rng.randi() % known.size()
	var skipped := _rng.randi() % known.size() if known.size() > 6 and _rng.randf() < 0.6 else -1
	var centers: Array[Vector3] = []
	for i in known.size():
		if i == skipped:
			continue
		var p: Vector2 = known[(first + i) % known.size()] + Vector2(_rng.randf_range(-shift, shift), _rng.randf_range(-shift, shift))
		centers.append(Vector3(p.x, _env.get_ground_height(p.x, p.y), p.y))
	for i in centers.size():
		if not _is_dry_and_level(centers[i]) or centers[i].distance_to(centers[i - 1]) < TrackData.MIN_SPACING + 1.0 or not _is_open(centers[i - 1], centers[i]):
			return []
	return centers


func _draw_loop(ease: float) -> Array[Vector3]:
	var count := _rng.randi_range(6, 7) if _env.is_indoor() else _rng.randi_range(7, 10)
	var reach := Vector2.ZERO
	var middle := Vector2.ZERO
	if _env.data.has("bounds_half_size_m"):
		var half: Array = _env.data["bounds_half_size_m"]
		reach = Vector2(half[0], half[1]) * 0.62
	else:
		var r := minf(float(_env.data.get("mission_radius_m", 90.0)) * 0.62, 62.0)
		reach = Vector2(r, r) * _rng.randf_range(0.7, 1.0)
		var spawn: Array = _env.data["spawn"]["position"]
		middle = Vector2(spawn[0], spawn[1]) + Vector2.from_angle(_rng.randf() * TAU) * r * 0.5
		if _env.data.has("track_ground"):       # x, z, radius of open ground, where the start has none
			var open: Array = _env.data["track_ground"]
			reach = Vector2.ONE * float(open[2]) * _rng.randf_range(0.75, 1.0)
			middle = Vector2(open[0], open[1]) + Vector2.from_angle(_rng.randf() * TAU) * float(open[2]) * 0.2
	var direction := 1.0 if _rng.randf() < 0.5 else -1.0
	var first := _rng.randf() * TAU
	var centers: Array[Vector3] = []
	for i in count:
		var found := Vector3.INF
		for k in 14:
			var a := first + direction * TAU * (i + _rng.randf_range(-0.28, 0.28)) / count
			var p := middle + Vector2(cos(a) * reach.x, sin(a) * reach.y) * _rng.randf_range(0.5, 1.15)
			var at := Vector3(p.x, _env.get_ground_height(p.x, p.y), p.y)
			if not _is_dry_and_level(at) or not _env.is_inside_bounds(at + Vector3.UP * 3.0):
				continue
			if not centers.is_empty() and (centers[-1].distance_to(at) < 9.0 * ease or not _is_open(centers[-1], at)):
				continue
			found = at
			break
		if found == Vector3.INF:
			return []
		centers.append(found)
	if centers[-1].distance_to(centers[0]) < 9.0 * ease or not _is_open(centers[-1], centers[0]):
		return []
	return centers


func _place_gates(map: String, centers: Array[Vector3]) -> TrackData:
	if centers.is_empty():
		return null
	var count := centers.size()
	var track := TrackData.new()
	track.map = map
	for i in count:
		var before := centers[i - 1]
		var after := centers[(i + 1) % count]
		var way := (centers[i] - before).normalized() + (after - centers[i]).normalized()
		if way.length() < 0.5:
			return null            # a hairpin nobody could fly
		var gate := TrackData.Gate.new()
		gate.position = Vector3(centers[i].x, 0, centers[i].z)
		gate.heading = rad_to_deg(atan2(-way.x, -way.z))
		var wanted: Array = ["start"] if i == 0 else ["square", "arch", "square", "tower", "arch"]
		var pick := _rng.randi() % wanted.size()
		for k in wanted.size():
			var type: String = wanted[(pick + k) % wanted.size()]
			if _fits(type, centers[i], gate.heading):
				gate.type = type
				track.gates.append(gate)
				break
		if track.gates.size() <= i:
			return null
	var forward := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(track.gates[0].heading))
	for distance: float in [9.0, 7.0, 5.5]:
		var start := centers[0] - forward * distance
		start.y = _env.get_ground_height(start.x, start.z)
		if _is_dry_and_level(start) and _is_open(start, centers[0]) and _is_clear_box(start + Vector3.UP * 1.0, Vector3(4.5, 1.0, 2.5), track.gates[0].heading):
			track.start_position = Vector2(start.x, start.z)
			track.start_heading = track.gates[0].heading
			return track if track.validate(_env).is_empty() else null
	return null


func _is_dry_and_level(p: Vector3) -> bool:
	if p.y < float(_env.data.get("water_level", -1000.0)) + 0.5:
		return false
	for d: Vector2 in [Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		if absf(_env.get_ground_height(p.x + d.x, p.z + d.y) - p.y) > 0.9:
			return false
	return true


## Free flight path between two gates, as wide as a careful pilot needs.
func _is_open(a: Vector3, b: Vector3) -> bool:
	var side := (b - a).cross(Vector3.UP).normalized()
	for offset: Vector3 in [Vector3.UP * 2.2, Vector3.UP * 1.5, Vector3.UP * 3.0, Vector3.UP * 2.2 + side * 1.1, Vector3.UP * 2.2 - side * 1.1]:
		if not _space.intersect_ray(PhysicsRayQueryParameters3D.create(a + offset, b + offset, 1)).is_empty():
			return false
	return true


func _fits(type: String, at: Vector3, heading: float) -> bool:
	var tall: float = HEIGHTS[type]
	return _is_clear_box(at + Vector3.UP * (0.75 + tall) * 0.5, Vector3(HALF_WIDTHS[type] * 2.0, tall - 0.75, 3.0), heading)


func _is_clear_box(at: Vector3, size: Vector3, heading: float) -> bool:
	var box := BoxShape3D.new()
	box.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(heading)), at)
	query.collision_mask = 1
	return _space.intersect_shape(query, 1).is_empty()
