class_name Championship
extends RefCounted
## Several races against the same three rivals, with points for every place.

const POINTS: Array[int] = [10, 6, 4, 2]
const LAPS := 2
const RIVALS := 3
const CUPS := {
	"rookie": ["park_beginner", "campus_lap", "hall_sprint", "stadium_night"],
	"city": ["industrial_yard", "garage_loop", "harbour_docks", "city_circuit"],
	"extreme": ["park_forest", "canyon_run", "city_circuit", "mountain_slalom", "stadium_night"],
}

var id := ""
var index := 0
## Points so far: the player first, then the rivals.
var points: Array[int] = [0, 0, 0, 0]


static func name_key(cup: String) -> String:
	return "CUP_" + cup.to_upper()


func _init(cup: String) -> void:
	id = cup


func get_race_count() -> int:
	return CUPS[id].size()


func get_track() -> TrackData:
	for track in TrackData.list_all():
		if track.builtin and track.id == CUPS[id][index]:
			track.map = EnvironmentManager.get_chosen_version(track.map)
			return track
	return null


## order: entrants in the order they arrived, 0 = player.
func record(order: Array) -> void:
	for place in order.size():
		points[order[place]] += POINTS[place]
	index += 1


func is_over() -> bool:
	return index >= get_race_count()


## Entrants by points. On equal points the player comes first.
func get_standings() -> Array:
	var list := range(points.size())
	list.sort_custom(func(a: int, b: int) -> bool: return points[a] > points[b] if points[a] != points[b] else a < b)
	return list


func get_place() -> int:
	return get_standings().find(0) + 1
