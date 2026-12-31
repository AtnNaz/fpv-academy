class_name TrackData
extends RefCounted
## A race track: start position and ordered gates. Gate 0 is the start/finish line.

const BUILTIN_DIR := "res://data/tracks/"
const USER_DIR := "user://tracks/"
const MIN_GATES := 3
const MIN_SPACING := 5.0

class Gate:
	var type := "square"
	var position := Vector3.ZERO   # x and z on the map, y above the ground
	var heading := 0.0             # degrees; 0 = fly towards -Z

	func get_transform(environment: SimEnvironment) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, deg_to_rad(heading)), Vector3(position.x,
			environment.get_ground_height(position.x, position.z) + position.y, position.z))

var id := ""
var title := ""
var map := "park"
var builtin := false
var start_position := Vector2.ZERO
var start_heading := 0.0
var gates: Array[Gate] = []


static func from_dict(d: Dictionary) -> TrackData:
	var t := TrackData.new()
	t.id = str(d.get("id", ""))
	t.title = str(d.get("name", ""))
	t.map = str(d.get("map", "park"))
	var start: Dictionary = d.get("start", {})
	var p: Array = start.get("position", [0, 0])
	t.start_position = Vector2(p[0], p[1])
	t.start_heading = start.get("heading_deg", 0.0)
	for g: Dictionary in d.get("gates", []):
		var gate := Gate.new()
		gate.type = str(g.get("type", "square"))
		if not GateZone.OPENINGS.has(gate.type):
			gate.type = "square"
		var at: Array = g.get("position", [0, 0, 0])
		gate.position = Vector3(at[0], at[1], at[2])
		gate.heading = g.get("heading_deg", 0.0)
		t.gates.append(gate)
	return t


func to_dict() -> Dictionary:
	var list := []
	for g in gates:
		list.append({"type": g.type, "heading_deg": snappedf(g.heading, 0.1), "position": [
			snappedf(g.position.x, 0.01), snappedf(g.position.y, 0.01), snappedf(g.position.z, 0.01)]})
	return {"version": 1, "id": id, "name": title, "map": EnvironmentManager.get_base(map), "gates": list, "start": {
		"position": [snappedf(start_position.x, 0.01), snappedf(start_position.y, 0.01)],
		"heading_deg": snappedf(start_heading, 0.1)}}


func get_start(environment: SimEnvironment) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(start_heading)), Vector3(start_position.x,
		environment.get_ground_height(start_position.x, start_position.y) + 0.08, start_position.y))


## Translation keys of everything that prevents racing. Empty means valid.
func validate(environment: SimEnvironment) -> PackedStringArray:
	var problems := PackedStringArray()
	if gates.size() < MIN_GATES:
		problems.append("TRACK_ERR_GATES")
	var start := Vector3(start_position.x, 0, start_position.y)
	if not environment.is_inside_bounds(start + Vector3.UP * 2.0):
		problems.append("TRACK_ERR_START_BOUNDS")
	for i in gates.size():
		var at := gates[i].position
		if not environment.is_inside_bounds(at + Vector3.UP * 2.0):
			problems.append("TRACK_ERR_GATE_BOUNDS")
			break
	for i in gates.size():
		var next := gates[(i + 1) % gates.size()]
		if gates.size() > 1 and gates[i].position.distance_to(next.position) < MIN_SPACING:
			problems.append("TRACK_ERR_SPACING")
			break
	if not gates.is_empty():
		var first := gates[0]
		var forward := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(first.heading))
		var gap := first.position - start
		gap.y = 0.0
		# The start must lie on the side the first gate is entered from.
		if gap.length() < 4.0 or gap.normalized().dot(forward) < 0.3:
			problems.append("TRACK_ERR_START_SIDE")
	return problems


static func list_all() -> Array[TrackData]:
	var tracks: Array[TrackData] = []
	for directory: String in [BUILTIN_DIR, USER_DIR]:
		if not DirAccess.dir_exists_absolute(directory):
			continue
		for file in DirAccess.get_files_at(directory):
			if not file.ends_with(".json"):
				continue
			var data := SaveManager.load_json(directory + file)
			if data.is_empty():
				continue
			var t := from_dict(data)
			t.id = file.get_basename()
			t.builtin = directory == BUILTIN_DIR
			# A track goes with its map; if that was deleted it can not be flown.
			if t.builtin or EnvironmentManager.has_map(t.map):
				tracks.append(t)
	return tracks


func save_custom() -> bool:
	if id == "" or builtin:
		id = "track_%d" % int(Time.get_unix_time_from_system() * 1000.0)
		builtin = false
	return SaveManager.save_json(USER_DIR + id + ".json", to_dict())


func delete_custom() -> void:
	if not builtin and FileAccess.file_exists(USER_DIR + id + ".json"):
		DirAccess.remove_absolute(USER_DIR + id + ".json")


## Built-in names are translation keys; a user's own name stays as typed.
func get_display_name() -> String:
	return TranslationServer.translate(title) if builtin else title
