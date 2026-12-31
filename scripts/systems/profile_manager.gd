extends Node
## Autoload "ProfileManager": local student profiles. Nothing leaves this computer.

signal active_changed
signal data_changed

const DIR := "user://profiles/"
const HISTORY_LIMIT := 300

var profiles := {}             # id -> Dictionary
var active_id := ""
var directory := DIR


func _ready() -> void:
	reload()


func reload() -> void:
	profiles.clear()
	if DirAccess.dir_exists_absolute(directory):
		for file in DirAccess.get_files_at(directory):
			if file.ends_with(".json"):
				var data := SaveManager.load_json(directory + file)
				if data.has("id") and data.has("name"):
					profiles[data["id"]] = _complete(data)
	active_id = SettingsManager.get_value("active_profile")
	if not profiles.has(active_id):
		if profiles.is_empty():
			create("Pilot")
		else:
			select(get_sorted()[0]["id"])


func create(profile_name: String) -> String:
	var clean := profile_name.strip_edges().left(40)
	if clean == "":
		return ""
	var id := "p%d" % int(Time.get_unix_time_from_system() * 1000.0)
	while profiles.has(id):
		id += "x"
	profiles[id] = _complete({"id": id, "name": clean, "created": Time.get_datetime_string_from_system()})
	_save(id)
	select(id)
	return id


func remove(id: String) -> void:
	if not profiles.has(id) or profiles.size() <= 1:
		return
	profiles.erase(id)
	DirAccess.remove_absolute(directory + id + ".json")
	for file in DirAccess.get_files_at(directory):
		if file.begins_with(id + "_") and file.ends_with(".ghost"):
			DirAccess.remove_absolute(directory + file)
	if active_id == id:
		select(get_sorted()[0]["id"])
	data_changed.emit()


func select(id: String) -> void:
	active_id = id
	SettingsManager.set_value("active_profile", id)
	active_changed.emit()
	data_changed.emit()


func get_active() -> Dictionary:
	return profiles[active_id]


func get_sorted() -> Array:
	var list := profiles.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return list


## Keeps the best score but counts every attempt. Returns true for a new best.
func record_lesson(lesson_id: String, score: int, passed: bool, duration: float) -> bool:
	var lessons: Dictionary = get_active()["lessons"]
	var entry: Dictionary = lessons.get(lesson_id, {"best_score": 0, "completed": false, "attempts": 0, "best_time": 0.0})
	var better := score > int(entry["best_score"])
	entry["attempts"] = int(entry["attempts"]) + 1
	entry["completed"] = bool(entry["completed"]) or passed
	if better:
		entry["best_score"] = score
		entry["best_time"] = duration
	lessons[lesson_id] = entry
	_save(active_id)
	return better


## Returns {"lap": bool, "total": bool}: which of the two is a new record.
func record_race(result: Dictionary) -> Dictionary:
	var races: Dictionary = get_active()["races"]
	var key: String = result["track"]
	var entry: Dictionary = races.get(key, {})
	var total_key := "best_total_%d" % int(result["laps"])
	var news := {
		"lap": not entry.has("best_lap") or float(result["best_lap"]) < float(entry["best_lap"]),
		"total": not entry.has(total_key) or float(result["total_time"]) < float(entry[total_key])}
	if news["lap"]:
		entry["best_lap"] = result["best_lap"]
	if news["total"]:
		entry[total_key] = result["total_time"]
	entry["track_name"] = result["track_name"]
	entry["track_builtin"] = result["track_builtin"]
	entry["races"] = int(entry.get("races", 0)) + 1
	races[key] = entry
	_save(active_id)
	return news


func get_best_lap(track_id: String) -> float:
	return float(get_active()["races"].get(track_id, {}).get("best_lap", 0.0))


## Best score per mission and level. Returns true for a new best.
func record_mission(result: Dictionary) -> bool:
	var missions: Dictionary = get_active()["missions"]
	var entry: Dictionary = missions.get(result["mission"], {"plays": 0, "best": {}})
	var level := str(int(result["level"]))
	var better := int(result["score"]) > int(entry["best"].get(level, 0))
	entry["plays"] = int(entry["plays"]) + 1
	if better:
		entry["best"][level] = int(result["score"])
	missions[result["mission"]] = entry
	_save(active_id)
	return better


func get_mission_best(mission: String, level: int) -> int:
	return int(get_active()["missions"].get(mission, {}).get("best", {}).get(str(level), 0))


## Record per drone on a timed straight, in m/s; 0 = none yet.
func get_best_speed(drone: String) -> float:
	return float(get_active()["speeds"].get(drone, 0.0))


func record_speed(drone: String, speed: float) -> bool:
	if speed <= get_best_speed(drone):
		return false
	get_active()["speeds"][drone] = speed
	_save(active_id)
	return true


## Best final place per cup; 0 = never finished.
func get_cup_place(cup: String) -> int:
	return int(get_active()["cups"].get(cup, 0))


func record_cup(cup: String, place: int) -> bool:
	var before := get_cup_place(cup)
	if before > 0 and before <= place:
		return false
	get_active()["cups"][cup] = place
	_save(active_id)
	return true


func record_flight(summary: Dictionary) -> void:
	var flights: Array = get_active()["flights"]
	flights.append(summary)
	if flights.size() > HISTORY_LIMIT:
		flights.remove_at(0)
	var totals: Dictionary = get_active()["totals"]
	# Kept separately, so trimming the history does not change them.
	totals["flights"] = int(totals["flights"]) + 1
	totals["time"] = float(totals["time"]) + float(summary["duration"])
	totals["distance"] = float(totals["distance"]) + float(summary["distance"])
	totals["collisions"] = int(totals["collisions"]) + int(summary["collisions"])
	totals["max_speed"] = maxf(totals["max_speed"], summary["max_speed"])
	totals["max_altitude"] = maxf(totals["max_altitude"], summary["max_altitude"])
	_save(active_id)


## One line per student for the teacher's table.
func get_overview(profile: Dictionary) -> Dictionary:
	var completed := 0
	var score := 0
	var scored := 0
	for id: String in profile["lessons"]:
		var l: Dictionary = profile["lessons"][id]
		completed += int(l["completed"])
		if int(l["best_score"]) > 0:
			score += int(l["best_score"])
			scored += 1
	var flights: Array = profile["flights"]
	return {
		"id": profile["id"], "name": profile["name"], "completed": completed,
		"average_score": roundi(float(score) / scored) if scored > 0 else 0,
		"flights": int(profile["totals"]["flights"]), "time": float(profile["totals"]["time"]),
		"collisions": int(profile["totals"]["collisions"]),
		"last": str(flights[-1]["date"]) if not flights.is_empty() else ""}


## Writes the overview as CSV for a spreadsheet. Returns the file path.
func export_overview() -> String:
	var target := "user://exports/"
	DirAccess.make_dir_recursive_absolute(target)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var file := FileAccess.open(target + "ogrenciler_%s.csv" % stamp, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_8(0xEF); file.store_8(0xBB); file.store_8(0xBF)   # lets Excel read Turkish letters
	file.store_csv_line(PackedStringArray([tr("COL_STUDENT"), tr("COL_LESSONS"), tr("COL_AVG_SCORE"),
		tr("COL_FLIGHTS"), tr("COL_MINUTES"), tr("COL_COLLISIONS"), tr("COL_LAST_FLIGHT")]), ";")
	for p: Dictionary in get_sorted():
		var o := get_overview(p)
		var shown: String = o["name"]
		if shown.left(1) in ["=", "+", "-", "@"]:
			shown = "'" + shown   # a spreadsheet would run it as a formula
		file.store_csv_line(PackedStringArray([shown, str(o["completed"]), str(o["average_score"]),
			str(o["flights"]), "%.1f" % (o["time"] / 60.0), str(o["collisions"]), o["last"]]), ";")
	file.close()
	return ProjectSettings.globalize_path(target + "ogrenciler_%s.csv" % stamp)


func _save(id: String) -> void:
	SaveManager.save_json(directory + id + ".json", profiles[id])
	data_changed.emit()


## Fills in anything an older or hand-edited file lacks.
static func _complete(d: Dictionary) -> Dictionary:
	for key: String in ["lessons", "races", "missions", "cups", "speeds", "totals"]:
		if not d.get(key) is Dictionary:
			d[key] = {}
	if not d.get("flights") is Array:
		d["flights"] = []
	for key: String in ["flights", "time", "distance", "collisions", "max_speed", "max_altitude"]:
		if not d["totals"].has(key):
			d["totals"][key] = 0
	return d
