extends Node
## Autoload "SaveManager": JSON files under user://.


func load_json(path: String, fallback: Dictionary = {}) -> Dictionary:
	if not FileAccess.file_exists(path):
		return fallback
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_warning("SaveManager: %s is not valid JSON, using defaults" % path)
	return fallback


## Writes to a temporary file first, so a crash mid-write cannot destroy the old data.
func save_json(path: String, data: Dictionary) -> bool:
	var directory := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory):
		DirAccess.make_dir_recursive_absolute(directory)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: cannot write %s (error %d)" % [path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(temporary, path)
	if error != OK:
		push_error("SaveManager: cannot replace %s (error %d)" % [path, error])
	return error == OK
