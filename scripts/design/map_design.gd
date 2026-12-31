class_name MapDesign
extends RefCounted
## The user's own maps: one JSON file each in user://maps/. A design holds what
## was chosen, placed and sculpted; to_environment() turns it into the data that
## OutdoorEnvironment builds every map from.

const PREFIX := "own_"
const THEMES: Array[String] = ["meadow", "autumn", "desert", "snow"]
const BRUSHES: Array[String] = ["raise", "lower", "flat", "smooth", "path", "paved", "lawn", "clean", "clear"]
const TIMES: Array[String] = ["clear", "overcast", "sunset", "mist", "night"]
const NAME_LENGTH := 40
## Starting points besides empty land; written by tools/map_templates.py.
const TEMPLATES: Array[String] = ["race", "obstacles", "lake", "city", "farm", "desert", "snow"]
const MAX_OBJECTS := 500
const MAX_STROKES := 4000
const RADIUS := 235.0
const BLOCK_SIZE := [0.2, 60.0]
const SCALE := [0.3, 4.0]
const HEIGHT := [-10.0, 80.0]

## Looks per theme, taken over from the built-in maps with the same ground.
const LOOKS := {
	"meadow": {"vegetation": {"bushes": 240}},
	"autumn": {"vegetation": {"bushes": 200}},
	"desert": {"grass": 0, "vegetation": {"bushes": 200, "far_trees": 0, "rock": "sandstone", "mix": {"palm": 1}},
		"sky": {"zenith": "2a5fae", "horizon": "dcc3a0", "fog_color": "cfb08c", "fog": 0.0009, "color": "ffe4bd", "energy": 2.0,
			"exposure": 1.05, "below": "8a6242", "clouds": 0.36}},
	"snow": {"grass": 0, "snowfall": true, "far_hills": [90, 380], "vegetation": {"bushes": 80, "mix": {"pine": 9, "birch": 1}, "far_mix": {"pine": 1}},
		"sky": {"zenith": "3f74b8", "horizon": "c9d8e8", "fog_color": "c3d0de", "fog": 0.0016, "energy": 1.5, "ambient": 0.8,
			"exposure": 0.78, "below": "9fb0c2", "clouds": 0.6}}}

## The tests use a folder of their own.
static var user_dir := "user://maps/"
static var _cache := {}      # id -> environment data


static func is_design(id: String) -> bool:
	return id.begins_with(PREFIX)


static func create(title: String, theme := "meadow") -> Dictionary:
	return sanitize({"id": PREFIX + str(int(Time.get_unix_time_from_system() * 1000.0)), "name": title, "theme": theme,
		"trees": 60 if theme == "desert" else 350, "seed": randi() % 10000})


## A new map that starts as a copy of a template.
static func create_from(template: String) -> Dictionary:
	var design := create("")
	if template in TEMPLATES:
		design.merge(SaveManager.load_json("res://data/map_templates/%s.json" % template), true)
	return sanitize(design)


## Maps are plain files that students pass around, so nothing in them is trusted.
static func sanitize(d: Dictionary) -> Dictionary:
	var c := {"version": 1, "id": str(d.get("id", "")), "name": str(d.get("name", "")).strip_edges().left(NAME_LENGTH)}
	c["theme"] = str(d.get("theme")) if str(d.get("theme")) in THEMES else "meadow"
	c["time"] = str(d.get("time")) if str(d.get("time")) in TIMES else "clear"
	c["seed"] = roundi(number(d.get("seed"), 1, 0, 99999))
	c["relief"] = snappedf(number(d.get("relief"), 1.0, 0.0, 2.5), 0.01)
	c["trees"] = roundi(number(d.get("trees"), 350, 0, 800))
	c["water"] = d.get("water") is bool and d["water"]
	c["water_level"] = snappedf(number(d.get("water_level"), -1.5, -8.0, 6.0), 0.01)
	var spawn: Dictionary = d["spawn"] if d.get("spawn") is Dictionary else {}
	c["spawn"] = {"x": _coordinate(spawn.get("x")), "z": _coordinate(spawn.get("z")), "yaw": number(spawn.get("yaw"), 0, -360, 360)}
	c["objects"] = []
	if d.get("objects") is Array:
		for o: Variant in d["objects"]:
			if o is Dictionary and ObjectCatalog.has(str(o.get("type", ""))) and c["objects"].size() < MAX_OBJECTS:
				c["objects"].append(_sanitize_object(o))
	c["strokes"] = []
	if d.get("strokes") is Array:
		for s: Variant in d["strokes"]:
			if s is Array and s.size() == 5 and str(s[0]) in BRUSHES and c["strokes"].size() < MAX_STROKES:
				c["strokes"].append([str(s[0]), _coordinate(s[1]), _coordinate(s[2]), snappedf(number(s[3], 5, 0.5, 60), 0.01),
					snappedf(number(s[4], 0, -20, 80), 0.01)])
	return c


static func _sanitize_object(o: Dictionary) -> Dictionary:
	var c := ObjectCatalog.create(str(o["type"]))
	c["x"] = _coordinate(o.get("x"))
	c["z"] = _coordinate(o.get("z"))
	c["y"] = snappedf(number(o.get("y"), 0, HEIGHT[0], HEIGHT[1]), 0.01)
	c["yaw"] = snappedf(number(o.get("yaw"), 0, -360, 360), 0.1)
	c["scale"] = snappedf(number(o.get("scale"), 1, SCALE[0], SCALE[1]), 0.01)
	if str(o.get("color")) in ObjectCatalog.get_colors(c["type"]):
		c["color"] = str(o["color"])
	if c.has("size") and o.get("size") is Array and o["size"].size() == 3:
		for i in 3:
			c["size"][i] = snappedf(number(o["size"][i], c["size"][i], BLOCK_SIZE[0], BLOCK_SIZE[1]), 0.01)
	return c


static func number(value: Variant, fallback: float, low: float, high: float) -> float:
	var v := float(value) if value is float or value is int else fallback
	return clampf(v if is_finite(v) else fallback, low, high)


static func _coordinate(value: Variant) -> float:
	return snappedf(number(value, 0.0, -RADIUS, RADIUS), 0.01)


## Data in the form of the files in data/maps/.
static func to_environment(design: Dictionary, editing := false) -> Dictionary:
	var look: Dictionary = LOOKS[design["theme"]].duplicate(true)
	var spawn: Dictionary = design["spawn"]
	var data := {
		"id": design["id"], "name_key": design["name"] if design["name"] != "" else "DESIGN_UNNAMED", "info_key": "DESIGN_MAP_INFO",
		"script": "res://scripts/environment/custom/custom_environment.gd", "custom": true, "editing": editing,
		"theme": design["theme"], "seed": design["seed"], "relief": design["relief"], "edge_height": 9.0 * float(design["relief"]),
		"bounds_radius_m": RADIUS, "ceiling_m": 170, "mission_radius_m": 105,
		"spawn": {"position": [spawn["x"], spawn["z"]], "heading_deg": spawn["yaw"]},
		"usual_weather": design["time"], "objects": design["objects"], "strokes": design["strokes"], "gates": [], "flags": []}
	data.merge(look)
	data["vegetation"]["trees"] = design["trees"]
	if design["water"]:
		data["water_level"] = design["water_level"]
	for o: Dictionary in design["objects"]:
		if ObjectCatalog.GATES.has(o["type"]) and o["type"] != "flag":
			data["gates"].append({"type": ObjectCatalog.GATES[o["type"]], "position": [o["x"], o["z"]], "heading_deg": o["yaw"], "height": o["y"]})
	return data


# --- files ----------------------------------------------------------------------------

static func list() -> Array[String]:
	var found: Array[String] = []
	if DirAccess.dir_exists_absolute(user_dir):
		for file in DirAccess.get_files_at(user_dir):
			if file.begins_with(PREFIX) and file.ends_with(".json"):
				found.append(file.get_basename())
	return found


static func has(id: String) -> bool:
	return is_design(id) and FileAccess.file_exists(user_dir + id.validate_filename() + ".json")


static func load_design(id: String) -> Dictionary:
	var data := SaveManager.load_json(user_dir + id.validate_filename() + ".json")
	if data.is_empty():
		return {}
	data["id"] = id   # the file name counts, so a renamed copy is a map of its own
	return sanitize(data)


static func get_environment(id: String) -> Dictionary:
	if not _cache.has(id):
		var design := load_design(id)
		if design.is_empty():
			return {}
		_cache[id] = to_environment(design)
	return _cache[id]


static func save_design(design: Dictionary) -> bool:
	_cache.erase(design["id"])
	return SaveManager.save_json(user_dir + str(design["id"]) + ".json", design)


static func remove(id: String) -> void:
	_cache.erase(id)
	if not has(id):
		return
	DirAccess.remove_absolute(user_dir + id + ".json")
	if FileAccess.file_exists(user_dir + id + ".jpg"):
		DirAccess.remove_absolute(user_dir + id + ".jpg")


## Forgets loaded files, so that maps copied into the folder are read again.
static func forget_all() -> void:   # not "reload", which every script already has
	_cache.clear()


static func get_picture(id: String) -> Texture2D:
	var path := user_dir + id.validate_filename() + ".jpg"
	if not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	return ImageTexture.create_from_image(image)
