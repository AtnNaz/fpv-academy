extends MissionMode
## Search for missing people. There is no marker: only the strength of their
## emergency beacon, which beeps faster the closer the drone gets.

const FIND_RADIUS := 7.0
const HOLD := 2.5

var _people: Array[Node3D] = []
var _total := 0
var _hold := 0.0
var _beep := 0.0
var _range := 90.0


func _prepare() -> void:
	_total = int(by_level(2, 4, 6))
	time_limit = by_level(300, 300, 270)
	_range = 28.0 if environment.is_indoor() else by_level(130, 100, 80)
	var spots := find_landing_spots(_total, 0.8, 10.0 if environment.is_indoor() else 35.0, false, 0.68)
	_total = spots.size()
	for i in spots.size():
		_people.append(_person(spots[i], i))


## A sitting figure on an orange blanket.
func _person(at: Vector3, index: int) -> Node3D:
	var kit := MeshKit.new()
	var blanket := flat_material(Color("ee6a1e"))
	var jacket := flat_material([Color("e22b23"), Color("2f7fd6"), Color("f2b81c")][index % 3])
	var trousers := flat_material(Color("2b3038"))
	var skin := flat_material(Color("c98f6b"))
	kit.box(blanket, Transform3D(Basis.IDENTITY, Vector3(0, 0.015, 0)), Vector3(1.5, 0.03, 1.1), 0.01)
	kit.tube(jacket, PackedVector3Array([Vector3(0, 0.12, 0), Vector3(0, 0.40, 0.02), Vector3(0, 0.62, 0.0)]), PackedFloat32Array([0.17, 0.19, 0.13]), 12)
	kit.lathe(skin, Transform3D(Basis.IDENTITY, Vector3(0, 0.80, 0)), PackedVector2Array([Vector2(0, -0.12), Vector2(0.08, -0.09), Vector2(0.105, 0), Vector2(0.08, 0.09), Vector2(0, 0.125)]), 14)
	kit.lathe(trousers, Transform3D(Basis.IDENTITY, Vector3(0, 0.84, -0.01)), PackedVector2Array([Vector2(0.112, 0), Vector2(0.09, 0.075), Vector2(0, 0.105)]), 14)
	for s: float in [-1.0, 1.0]:
		kit.tube(trousers, PackedVector3Array([Vector3(s * 0.10, 0.12, 0), Vector3(s * 0.17, 0.32, -0.32), Vector3(s * 0.16, 0.05, -0.52)]), PackedFloat32Array([0.09, 0.075, 0.055]), 9)
		kit.tube(jacket, PackedVector3Array([Vector3(s * 0.17, 0.56, 0), Vector3(s * 0.32, 0.78, -0.05), Vector3(s * 0.26, 1.06, -0.05)]), PackedFloat32Array([0.06, 0.05, 0.04]), 8)
		kit.lathe(skin, Transform3D(Basis.IDENTITY, Vector3(s * 0.255, 1.09, -0.05)), PackedVector2Array([Vector2(0, -0.04), Vector2(0.045, 0), Vector2(0, 0.055)]), 8)
	var node := MeshInstance3D.new()
	node.mesh = kit.build_mesh()
	add_child(node)
	node.global_transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at)
	return node


func _nearest() -> Node3D:
	var best: Node3D = null
	for p in _people:
		if best == null or p.global_position.distance_squared_to(drone.global_position) < best.global_position.distance_squared_to(drone.global_position):
			best = p
	return best


func _signal() -> float:
	var p := _nearest()
	return clampf(1.0 - p.global_position.distance_to(drone.global_position) / _range, 0.0, 1.0) if p != null else 0.0


func _tick(delta: float) -> void:
	var person := _nearest()
	if person == null:
		return
	var strength := _signal()
	_beep -= delta
	if strength > 0.0 and _beep <= 0.0:
		_beep = lerpf(1.5, 0.16, strength * strength)
		sound.emit("beacon")
	var flat := Vector2(person.global_position.x - drone.global_position.x, person.global_position.z - drone.global_position.z).length()
	var above := drone.global_position.y - person.global_position.y
	var over := flat < FIND_RADIUS * 0.6 and above < FIND_RADIUS + 4.0 and above > 0.8 and drone.get_speed() < 4.0
	_hold = _hold + delta if over else maxf(_hold - delta * 0.5, 0.0)
	if _hold >= HOLD:
		_hold = 0.0
		_people.erase(person)
		marker.show_zone(person.global_position, 1.2, GuideMarker.WHITE)
		add_score(400, tr("RESCUE_FOUND"))
		sound.emit("success")
		if _people.is_empty():
			add_score(int(get_time_left()) * 5, tr("MISSION_TIME_BONUS"))
			finish(true)


func get_target() -> Variant:
	return null                    # searching is the task


func _time_up_is_success() -> bool:
	return (_total - _people.size()) * 2 >= _total


func get_status() -> Array:
	return [tr("RESCUE_TITLE") % [_total - _people.size(), _total, ceili(get_time_left())],
		tr("RESCUE_HOLD") if _hold > 0.1 else tr("RESCUE_SIGNAL") % roundi(_signal() * 100.0), _hold / HOLD if _hold > 0.1 else _signal()]


func _result_rows() -> Array:
	return [["RESULT_FOUND", "%d / %d" % [_total - _people.size(), _total]]]
