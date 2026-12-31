class_name VideoLink
extends Node3D
## The picture on its way from the drone to the pilot, who stands where the flight began.
## It suffers when something solid stands between the two: walls, hills, trees. Distance does
## not matter, and the picture never goes completely: one can always fly on.
## Only the picture suffers; the sticks always reach the drone, as with a real radio, whose
## control link carries much further.

const RATE := 1.0 / 20.0
const EYES := 1.6                 # m, height of the pilot's antenna above the start
const WORST := 0.27               # strength of the noise behind the thickest obstacle
const FELT := 5.0                 # dB of loss at which the first noise shows ...
const FULL := 42.0                # ... and at which it does not get any worse
const WALL := 14.0                # dB for everything solid in the way ...
const SOLID := 0.6                # ... and for every metre between the first and the last
const LEAVES := 1.3               # dB for every metre through the crown of a tree
const LEAVES_MOST := 18.0
const MOST := 46.0
const SURFACES := 6               # that many are looked at
const BLOCKS := 1 | Mover.LAYER   # the map and what moves on it
const CELL := 24.0

var active := false:
	set(value):
		active = value
		if not value:
			noise = 0.0
			quality = 1.0
var noise := 0.0                  # 0 clear picture .. 1 snow, for the screen
var quality := 1.0                # 0..1, for the pilot to read

var _drone: Drone
var _home := Vector3.ZERO
var _home_wanted := true
var _crowns := {}                 # cell -> Array of [middle, radii]
var _wait := 0.0
var _target := 0.0
var _flicker := FastNoiseLite.new()
var _time := 0.0


func setup(drone: Drone) -> void:
	_drone = drone
	_flicker.frequency = 1.0


## A flight begins: the pilot stands where the drone does.
func begin(environment: Node3D) -> void:
	_home_wanted = true
	noise = 0.0
	quality = 1.0
	_target = 0.0
	_find_crowns(environment)


func _physics_process(delta: float) -> void:
	if _drone == null or _drone.is_teleporting():
		return
	# Also while it is switched off, or it would take the place where it is switched on.
	if _home_wanted:
		_home_wanted = false
		_home = _drone.global_position + Vector3.UP * EYES
	if not active:
		return
	_time += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = RATE
		var weak := get_weakness(_home, _drone.global_position)
		quality = 1.0 - weak * 0.7
		# A weak signal also comes and goes.
		_target = weak * WORST * (1.0 + 0.3 * _flicker.get_noise_1d(_time * 3.0))
	noise = lerpf(noise, _target, 1.0 - exp(-delta * 5.0))


## 0 = nothing in between, 1 = as bad as it gets.
func get_weakness(from: Vector3, to: Vector3) -> float:
	return smoothstep(FELT, FULL, get_loss(from, to))


## What stands between two places takes from the signal, in dB.
func get_loss(from: Vector3, to: Vector3) -> float:
	var along := to - from
	if along.length() < 1.0:
		return 0.0
	var side := along.cross(Vector3.UP).normalized() if absf(along.normalized().y) < 0.98 else Vector3.RIGHT
	# Three ways beside each other: a corner fades in, and a post hardly counts.
	var loss := 0.0
	for offset: Vector3 in [Vector3.ZERO, side * 0.9, -side * 0.9]:
		loss += minf(_solid_loss(from + offset, to + offset) + _leaf_loss(from + offset, to + offset), MOST) / 3.0
	return loss


func _solid_loss(from: Vector3, to: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var step := (to - from).normalized() * 0.05
	var at := from
	var hits := 0
	var first := Vector3.ZERO
	while hits < SURFACES:
		if at.distance_squared_to(to) < 0.01 or (to - at).dot(step) <= 0.0:
			break
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, to, BLOCKS))
		if hit.is_empty():
			break
		if hits == 0:
			first = hit["position"]
		hits += 1
		at = (hit["position"] as Vector3) + step
	# From the other end: how deep it is. Ground can only be hit from above.
	var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(to, from, BLOCKS))
	if hits == 0:
		return 0.0 if back.is_empty() else WALL
	return hits * WALL + (0.0 if back.is_empty() else first.distance_to(back["position"])) * SOLID


## Only the trunks of the trees can be hit, so their crowns are worked out here.
func _leaf_loss(from: Vector3, to: Vector3) -> float:
	if _crowns.is_empty():
		return 0.0
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var steps := ceili(a.distance_to(b) / (CELL * 0.5)) + 1
	var seen := {}
	var metres := 0.0
	for i in steps + 1:
		var on := a.lerp(b, float(i) / steps)
		# A crown is listed where its middle is but reaches a little into the next cell.
		for corner: Vector2 in [Vector2(-3.2, -3.2), Vector2(3.2, -3.2), Vector2(-3.2, 3.2), Vector2(3.2, 3.2)]:
			var cell := Vector2i(((on + corner) / CELL).floor())
			if seen.has(cell):
				continue
			seen[cell] = true
			for crown: Array in _crowns.get(cell, []):
				metres += _chord(from, to, crown[0], crown[1])
		if metres * LEAVES >= LEAVES_MOST:
			return LEAVES_MOST
	return metres * LEAVES


## Metres of the way that lie inside a crown, an upright egg around its middle.
static func _chord(from: Vector3, to: Vector3, middle: Vector3, radii: Vector2) -> float:
	var squash := Vector3(1.0 / radii.x, 1.0 / radii.y, 1.0 / radii.x)
	var a := (from - middle) * squash
	var d := (to - from) * squash
	var length := d.length_squared()
	if length < 1e-6:
		return 0.0
	var half := a.dot(d)
	var root := half * half - length * (a.length_squared() - 1.0)
	if root <= 0.0:
		return 0.0
	var reach := sqrt(root)
	return maxf(clampf((-half + reach) / length, 0.0, 1.0) - clampf((-half - reach) / length, 0.0, 1.0), 0.0) * from.distance_to(to)


## A trunk is a cylinder of four fifths of the height of its tree, see OutdoorVegetation.
func _find_crowns(environment: Node3D) -> void:
	_crowns.clear()
	for body in get_tree().get_nodes_in_group("trees"):
		if not environment.is_ancestor_of(body):
			continue
		for node in body.get_children():
			var trunk := (node as CollisionShape3D).shape as CylinderShape3D if node is CollisionShape3D else null
			if trunk == null or trunk.height < 2.0:
				continue
			var height := trunk.height / 0.8
			var middle := (node as Node3D).global_position + Vector3.UP * height * 0.2
			var radii := Vector2(clampf(height * 0.24, 0.8, 3.2), height * 0.36)
			var cell := Vector2i((Vector2(middle.x, middle.z) / CELL).floor())
			if not _crowns.has(cell):
				_crowns[cell] = []
			_crowns[cell].append([middle, radii])
