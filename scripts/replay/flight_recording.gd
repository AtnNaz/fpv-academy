class_name FlightRecording
extends RefCounted
## One recorded flight: what the drone did, 40 times a second. Holds the result of
## the physics, not the stick input, so a replay stays right when flight
## parameters change later.

const RATE := 40.0
const STEP := 1.0 / RATE
## Longer flights keep their last ten minutes.
const LIMIT := 600.0
const FIELDS := 16
## Offsets inside a sample.
const POSITION := 0
const ATTITUDE := 3
const MOTORS := 7
const STICKS := 11
const FLAGS := 15
const ARMED := 1
const CUT := 2            # the drone was put somewhere else just before this sample
const VERSION := 1

class State:
	var position := Vector3.ZERO
	var attitude := Quaternion.IDENTITY
	var velocity := Vector3.ZERO
	var motors := PackedFloat32Array([0, 0, 0, 0])
	var sticks := PackedFloat32Array([0, 0, 0, 0])   # roll, pitch, yaw -1..1, throttle 0..1
	var armed := false

## Where saved replays are kept; the tests use a folder of their own.
static var user_dir := "user://replays/"

## map, drone, tuning, activity, title, pilot, date, weather, gates, default_gates, ground
var info := {}
var samples := PackedFloat32Array()
var impacts := []         # [[seconds, strength 0..1], ...]
var path := ""            # empty until saved


func get_count() -> int:
	return samples.size() / FIELDS


func get_length() -> float:
	return maxf(get_count() - 1, 0) * STEP


func get_position(index: int) -> Vector3:
	var o := index * FIELDS
	return Vector3(samples[o], samples[o + 1], samples[o + 2])


func is_cut(index: int) -> bool:
	return (int(samples[index * FIELDS + FLAGS]) & CUT) != 0


## Speed between a sample and the next, 0 across a cut.
func get_speed(index: int) -> float:
	return _velocity(index).length()


func add(position: Vector3, attitude: Quaternion, motors: Array, sticks: Array, armed: bool, cut: bool) -> void:
	samples.append_array(PackedFloat32Array([position.x, position.y, position.z, attitude.x, attitude.y, attitude.z, attitude.w,
		motors[0], motors[1], motors[2], motors[3], sticks[0], sticks[1], sticks[2], sticks[3],
		(ARMED if armed else 0) | (CUT if cut else 0)]))


func drop_first(count: int) -> void:
	samples = samples.slice(count * FIELDS)
	var kept := []
	for hit: Array in impacts:
		if hit[0] >= count * STEP:
			kept.append([hit[0] - count * STEP, hit[1]])
	impacts = kept


## The drone at any moment, smooth between two samples.
func at(time: float) -> State:
	var s := State.new()
	var last := get_count() - 1
	if last < 0:
		return s
	var exact := clampf(time * RATE, 0.0, last)
	var i := mini(int(exact), last)
	var j := mini(i + 1, last)
	var t := exact - i
	if j == i or is_cut(j):
		j = i
		t = 0.0
	var a := i * FIELDS
	var b := j * FIELDS
	# A curve through four samples: straight pieces would make the camera twitch.
	var before := i - 1 if i > 0 and not is_cut(i) else i
	var after := j + 1 if j < last and not is_cut(j + 1) else j
	s.position = get_position(i).cubic_interpolate(get_position(j), get_position(before), get_position(after), t)
	s.attitude = _attitude(a).slerp(_attitude(b), t)
	s.velocity = _velocity(i).lerp(_velocity(j), t)
	for k in 4:
		s.motors[k] = lerpf(samples[a + MOTORS + k], samples[b + MOTORS + k], t)
		s.sticks[k] = lerpf(samples[a + STICKS + k], samples[b + STICKS + k], t)
	s.armed = (int(samples[a + FLAGS]) & ARMED) != 0
	return s


func _attitude(o: int) -> Quaternion:
	var q := Quaternion(samples[o + 3], samples[o + 4], samples[o + 5], samples[o + 6])
	return q.normalized() if q.length_squared() > 0.01 else Quaternion.IDENTITY


func _velocity(index: int) -> Vector3:
	var next := index + 1
	if next < get_count() and not is_cut(next):
		return (get_position(next) - get_position(index)) * RATE
	if index > 0 and not is_cut(index):
		return (get_position(index) - get_position(index - 1)) * RATE
	return Vector3.ZERO


# --- files ------------------------------------------------------------------------

func save() -> bool:
	if not DirAccess.dir_exists_absolute(user_dir):
		DirAccess.make_dir_recursive_absolute(user_dir)
	var target := "%sreplay_%d.fpvr" % [user_dir, int(Time.get_unix_time_from_system() * 1000.0)]
	var file := FileAccess.open_compressed(target, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return false
	# The description comes first, so that a list needs only the start of a file.
	file.store_var({"version": VERSION, "length": get_length(), "info": info})
	file.store_var({"samples": samples, "impacts": impacts})
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(target)
		return false
	path = target
	return true


## Descriptions of all saved replays, newest first: {path, length, info}.
static func list() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(user_dir):
		return found
	for file in DirAccess.get_files_at(user_dir):
		if file.ends_with(".fpvr"):
			var head := _read(user_dir + file, false)
			if not head.is_empty():
				found.append({"path": user_dir + file, "length": head["length"], "info": head["info"]})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["path"] > b["path"])
	return found


## Returns null when the file is damaged or was made by a newer version.
static func load_file(from: String) -> FlightRecording:
	var data := _read(from, true)
	if data.is_empty():
		return null
	var r := FlightRecording.new()
	r.path = from
	r.info = data["info"]
	r.samples = data["samples"]
	for hit: Variant in data["impacts"]:
		if hit is Array and hit.size() == 2 and hit[0] is float and hit[1] is float:
			r.impacts.append(hit)
	return r


static func delete(which: String) -> void:
	if which.begins_with(user_dir) and which.ends_with(".fpvr") and FileAccess.file_exists(which):
		DirAccess.remove_absolute(which)


static func _read(from: String, everything: bool) -> Dictionary:
	var file := FileAccess.open_compressed(from, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null or file.get_length() < 8:
		return {}
	var head: Variant = file.get_var()
	if not head is Dictionary or head.get("version") != VERSION or not head.get("info") is Dictionary or not head.get("length") is float:
		return {}
	for key: String in ["map", "drone"]:
		if not head["info"].get(key) is String:
			return {}
	if not everything:
		return head
	var body: Variant = file.get_var()
	if not body is Dictionary or not body.get("samples") is PackedFloat32Array or not body.get("impacts") is Array:
		return {}
	var values: PackedFloat32Array = body["samples"]
	if values.size() < 2 * FIELDS or values.size() % FIELDS != 0 or values.size() > int(LIMIT * RATE * 1.2) * FIELDS:
		return {}
	for v in values:
		if not is_finite(v) or absf(v) > 100000.0:
			return {}
	head["samples"] = values
	head["impacts"] = body["impacts"]
	return head
