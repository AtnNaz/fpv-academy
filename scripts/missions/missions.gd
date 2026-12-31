class_name Missions
extends RefCounted
## List of all missions. drone: suggested preset.

const LIST: Array[Dictionary] = [
	{"id": "tricks", "script": "res://scripts/missions/trick_mission.gd", "drone": "freestyle"},
	{"id": "balloons", "script": "res://scripts/missions/balloon_mission.gd", "drone": "freestyle"},
	{"id": "rings", "script": "res://scripts/missions/ring_mission.gd", "drone": "racing"},
	{"id": "delivery", "script": "res://scripts/missions/delivery_mission.gd", "drone": "cargo"},
	{"id": "rescue", "script": "res://scripts/missions/rescue_mission.gd", "drone": "rescue"},
	{"id": "inspection", "script": "res://scripts/missions/inspection_mission.gd", "drone": "cinewhoop"},
	{"id": "landing", "script": "res://scripts/missions/landing_mission.gd", "drone": "trainer"},
	{"id": "chase", "script": "res://scripts/missions/chase_mission.gd", "drone": "racing"},
	{"id": "fire", "script": "res://scripts/missions/fire_mission.gd", "drone": "sprayer"},
	{"id": "survey", "script": "res://scripts/missions/survey_mission.gd", "drone": "scout"},
	{"id": "pylons", "script": "res://scripts/missions/pylon_mission.gd", "drone": "racing"},
	{"id": "limbo", "script": "res://scripts/missions/limbo_mission.gd", "drone": "light"},
	{"id": "drawing", "script": "res://scripts/missions/drawing_mission.gd", "drone": "light"},
	{"id": "speed", "script": "res://scripts/missions/speed_mission.gd", "drone": "speed", "outdoor": true},
]


static func get_info(id: String) -> Dictionary:
	for m in LIST:
		if m["id"] == id:
			return m
	return {}


static func create(id: String, level: int) -> MissionMode:
	var mission: MissionMode = (load(get_info(id)["script"]) as GDScript).new()
	mission.id = id
	mission.level = level as MissionMode.Level
	return mission


static func name_key(id: String) -> String:
	return "MISSION_" + id.to_upper()


static func is_allowed(id: String, map: String) -> bool:
	var info := EnvironmentManager.get_map_info(map)
	if info.get("speed_only", false):
		return id == "speed"
	return not (get_info(id).get("outdoor", false) and info.get("indoor", false))
