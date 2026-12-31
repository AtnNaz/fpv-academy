class_name EnvironmentManager
extends Node3D
## Loads a map by id from data/maps/, owns the active environment and computes
## the wind acting on every drone.

const BUILT_IN: Array[String] = ["hall", "park", "cosb", "cosb_ultra", "campus", "stadium", "garage", "bando",
	"farm", "airfield", "industrial", "harbour", "city", "ancient", "canyon", "mountain", "salt"]

## All maps of this copy of the project, see _find_maps().
static var MAPS: Array[String] = _find_maps()

var current: SimEnvironment
var current_id := ""
## Weather and wind apply to free flight; lessons and races run in calm, clear air.
var use_conditions := true
var wind := Vector3.ZERO

var _gust_noise := FastNoiseLite.new()
var _time := 0.0


## A map file that is not in BUILT_IN adds itself. This keeps maps possible that are not part of
## the public project: "after" names the map it follows, "texts" holds its names per language.
static func _find_maps() -> Array[String]:
	var maps: Array[String] = BUILT_IN.duplicate()
	for file in DirAccess.get_files_at("res://data/maps"):
		var id := file.get_basename()
		if file.get_extension() != "json" or id in maps:
			continue
		var info: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/" + file))
		if not info is Dictionary:
			continue
		var place := maps.find(info.get("after", ""))
		maps.insert(place + 1 if place >= 0 else maps.size(), id)
		var texts: Dictionary = info.get("texts", {})
		for language: String in texts:
			var translation := Translation.new()
			translation.locale = language
			for key: String in texts[language]:
				translation.add_message(key, texts[language][key])
			TranslationServer.add_translation(translation)
	return maps


static func get_map_info(id: String) -> Dictionary:
	if MapDesign.is_design(id):
		return MapDesign.get_environment(id)
	var info := SaveManager.load_json("res://data/maps/%s.json" % id)
	if not info.has("base"):
		return info
	# Another version of a map: it only names what differs, all the rest is shared.
	var shared := SaveManager.load_json("res://data/maps/%s.json" % info["base"])
	shared.merge(info, true)
	return shared


## The map whose ground, gates and tracks this one shares; the map itself if it stands alone.
static func get_base(id: String) -> String:
	return id if MapDesign.is_design(id) else str(get_map_info(id).get("base", id))


## The version of a map to fly on: the chosen map if it shares its ground with this one.
static func get_chosen_version(id: String) -> String:
	var chosen: String = SettingsManager.get_value("map")
	return chosen if has_map(chosen) and get_base(chosen) == id else id


## Built-in maps followed by the user's own.
static func get_all_maps() -> Array[String]:
	return MAPS + MapDesign.list()


static func has_map(id: String) -> bool:
	return id in MAPS or MapDesign.has(id)


## Text for labels. A map that was deleted may still appear in the statistics.
static func get_map_name(id: String) -> String:
	return get_map_info(id).get("name_key", "MAP_DELETED")


## Maps for races and the track editor. A map made only for speed runs has no
## room for a circuit.
static func get_race_maps() -> Array[String]:
	return get_all_maps().filter(func(id: String) -> bool: return not get_map_info(id).get("speed_only", false))


func load_map(id: String) -> bool:
	return id == current_id or load_data(id, get_map_info(id))


## Also used by the map designer, whose maps are not on disk yet.
func load_data(id: String, data: Dictionary) -> bool:
	if not data.has("script"):
		push_error("EnvironmentManager: unknown map " + id)
		return false
	if current != null:
		remove_child(current)
		current.queue_free()
	current = (load(data["script"]) as GDScript).new()
	current.data = data
	add_child(current)
	current.build(data)
	current.apply_quality(SettingsManager.get_value("graphics_quality"))
	current_id = id
	refresh_conditions()
	return true


func refresh_conditions() -> void:
	if current == null:
		return
	current.apply_weather(SettingsManager.get_value("weather") if use_conditions else "clear")
	current.set_visual_wind(_get_steady_wind())


func _ready() -> void:
	_gust_noise.frequency = 1.0
	SettingsManager.changed.connect(func(key: String, value: Variant) -> void:
		if current == null:
			return
		if key == "graphics_quality":
			current.apply_quality(value)
		elif key in ["weather", "wind_speed", "wind_direction"]:
			refresh_conditions())


func _get_steady_wind() -> Vector3:
	if current == null or current.is_indoor() or not use_conditions:
		return Vector3.ZERO
	return Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(SettingsManager.get_value("wind_direction"))) \
		* float(SettingsManager.get_value("wind_speed"))


func _physics_process(delta: float) -> void:
	_time += delta
	var steady := _get_steady_wind()
	if steady == Vector3.ZERO:
		wind = Vector3.ZERO
		return
	# Gusts change strength and direction over a few seconds.
	var gusts: float = SettingsManager.get_value("wind_gusts")
	var strength := 1.0 + gusts * _gust_noise.get_noise_1d(_time * 0.45) * 1.6
	var turn := gusts * _gust_noise.get_noise_1d(_time * 0.3 + 500.0) * 0.7
	wind = steady.rotated(Vector3.UP, turn) * maxf(strength, 0.0)
	wind.y = steady.length() * gusts * _gust_noise.get_noise_1d(_time * 0.8 + 900.0) * 0.25
