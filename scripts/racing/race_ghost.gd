class_name RaceGhost
extends Node3D
## The student's own best lap on this track, flown again as a see-through drone.
## A lap is stored only when it beats the stored one.

const RATE := 1.0 / 20.0

var best_time := INF

var _samples := PackedFloat32Array()     # best lap: x y z  qx qy qz qw, 20 per second
var _new := PackedFloat32Array()
var _clock := 0.0
var _file := ""
var _mark := 0
var _skin := MeshInstance3D.new()
var _drone: Drone


func setup(track: TrackData, drone: Drone) -> void:
	_drone = drone
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ghostly := StandardMaterial3D.new()
	ghostly.albedo_color = Color(0.45, 0.8, 1.0, 0.34)
	ghostly.emission_enabled = true
	ghostly.emission = Color(0.25, 0.6, 1.0)
	ghostly.emission_energy_multiplier = 0.6
	ghostly.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_skin.mesh = DroneVisual.get_frame_mesh(DroneLibrary.get_frame("race_x")["model"])
	_skin.material_override = ghostly
	_skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin.hide()
	add_child(_skin)
	# An edited track has a different mark, so an old lap no longer counts.
	_mark = hash(JSON.stringify(track.to_dict()["gates"]))
	if track.id == "" or ProfileManager.active_id == "":
		return
	_file = "%s%s_%s.ghost" % [ProfileManager.directory, ProfileManager.active_id, track.id.validate_filename()]
	if not FileAccess.file_exists(_file):
		return
	var stored: Variant = FileAccess.open(_file, FileAccess.READ).get_var()
	if stored is Dictionary and stored.get("mark", 0) == _mark and stored.get("samples") is PackedFloat32Array:
		best_time = stored["time"]
		_samples = stored["samples"]


func start_lap() -> void:
	_clock = 0.0
	_new.clear()
	_skin.visible = _samples.size() >= 14


## time: with penalties. Returns true when this lap is the new ghost.
func finish_lap(time: float) -> bool:
	if time >= best_time or _new.size() < 14:
		return false
	best_time = time
	_samples = _new.duplicate()
	if _file != "":
		var f := FileAccess.open(_file, FileAccess.WRITE)
		if f != null:
			f.store_var({"mark": _mark, "time": time, "samples": _samples})
	return true


func hide_ghost() -> void:
	_skin.hide()


func advance(delta: float) -> void:
	if int(_clock / RATE) >= _new.size() / 7:
		var p := _drone.global_position
		var q := _drone.global_basis.get_rotation_quaternion()
		_new.append_array(PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w]))
	_clock += delta


func _process(_delta: float) -> void:
	if not _skin.visible:
		return
	var at := _clock / RATE
	var i := int(at)
	if (i + 1) * 7 + 6 >= _samples.size():
		_skin.hide()
		return
	var t := at - i
	var a := i * 7
	var b := a + 7
	_skin.global_position = Vector3(_samples[a], _samples[a + 1], _samples[a + 2]).lerp(Vector3(_samples[b], _samples[b + 1], _samples[b + 2]), t)
	_skin.quaternion = Quaternion(_samples[a + 3], _samples[a + 4], _samples[a + 5], _samples[a + 6]).normalized().slerp(
		Quaternion(_samples[b + 3], _samples[b + 4], _samples[b + 5], _samples[b + 6]).normalized(), t)
