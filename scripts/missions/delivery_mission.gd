extends MissionMode
## Pick up parcels at the depot and set them down on marked pads. The load has
## real mass: the drone hovers higher on the throttle and brakes later.

const REACH := 1.7
const HOLD := 0.8

var _pads: Array[Vector3] = []
var _depot := Vector3.ZERO
var _index := 0
var _loaded := false
var _hold := 0.0
var _load_mass := 0.0
var _parcel: MeshInstance3D
var _roughest := 0.0


func _prepare() -> void:
	var count := int(by_level(3, 5, 7))
	time_limit = by_level(300, 330, 330)
	_depot = _spawn.origin
	_pads = sort_route(find_landing_spots(count, 2.2 if not environment.is_indoor() else 1.4, 9.0 if environment.is_indoor() else 26.0, level != Level.EASY, 0.55), _depot)
	# As much as this drone can lift and still climb with some reserve.
	var ratio := 4.0 * drone.config.motor_max_thrust / (drone.config.mass * 9.81)
	_load_mass = drone.config.mass * clampf((ratio - 1.9) * 0.28, 0.08, 1.1)
	var kit := MeshKit.new()
	ParkStructures._crate(kit, Vector3.ZERO, 1.0)
	_parcel = add_mesh(kit.build_mesh(), null, Vector3.ZERO)
	_parcel.scale = Vector3.ONE * _parcel_size()
	_show_step()


func _parcel_size() -> float:
	return clampf(drone.config.arm_length * 1.25, 0.09, 0.34)


func _show_step() -> void:
	marker.show_zone(_pads[_index] if _loaded else _depot, 1.5, GuideMarker.RED if _loaded else GuideMarker.WHITE)


func _tick(delta: float) -> void:
	var place := _pads[_index] if _loaded else _depot
	var here := drone.global_position
	var near := Vector2(here.x - place.x, here.z - place.z).length() < REACH and here.y - place.y < 2.2 and here.y > place.y - 0.5
	_hold = _hold + delta if near and drone.get_speed() < 1.6 else maxf(_hold - delta, 0.0)
	if _loaded:
		var hang := drone.config.collision_size.y * 0.5 + _parcel_size() + 0.02
		_parcel.global_transform = Transform3D(Basis(drone.global_basis.get_rotation_quaternion()).scaled(Vector3.ONE * _parcel_size()), here - drone.global_basis.y * hang)
		if drone.is_crashed:
			_loaded = false          # back to the depot for another one
			drone.set_payload(0.0)
			message.emit(tr("DELIVERY_LOST"), 2.5)
			_show_step()
			return
	else:
		_parcel.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * _parcel_size()), _depot + Vector3(0.9, 0, 0.9))
	if _hold < HOLD:
		return
	_hold = 0.0
	if not _loaded:
		_loaded = true
		drone.set_payload(_load_mass)
		message.emit(tr("DELIVERY_PICKED") % roundi(_load_mass * 1000.0), 2.0)
		sound.emit("step")
		_show_step()
		return
	_loaded = false
	drone.set_payload(0.0)
	var off := Vector2(here.x - place.x, here.z - place.z).length()
	add_score(300 + int((1.0 - off / REACH) * 200.0), tr("DELIVERY_DONE"))
	sound.emit("lap")
	burst(place + Vector3.UP * 0.3, Color("f2b81c"), 16)
	_index += 1
	if _index >= _pads.size():
		add_score(int(get_time_left()) * 5, tr("MISSION_TIME_BONUS"))
		finish(true)
	else:
		_show_step()


func _time_up_is_success() -> bool:
	return _index * 2 >= _pads.size()


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())],
		tr("DELIVERY_GO") % [_index + 1, _pads.size()] if _loaded else tr("DELIVERY_FETCH"), _hold / HOLD]


func _result_rows() -> Array:
	return [["RESULT_PARCELS", "%d / %d" % [_index, _pads.size()]], ["RESULT_LOAD", "%d g" % roundi(_load_mass * 1000.0)]]
