class_name Updater
extends Node
## Looks for a newer release on GitHub, fetches its package, checks it and puts it in the place
## of this one. Only two public files are read; nothing about the computer or the pilot is sent.
##
## Every release carries update.json, written by tools/make_release.sh:
##   {"version": "1.2.3", "notes": {"tr": "...", "en": "..."},
##    "files": {"windows": {"name": "...", "size": 123, "sha256": "..."}, "linux": ..., "macos": ...}}
## The new application is unpacked beside the old one and the two change places by renaming, so
## that an interruption never leaves half a program. The old one is deleted at the next start.

signal changed                 # stage or progress

enum Stage { IDLE, CHECKING, CURRENT, AVAILABLE, LOADING, UNPACKING, READY, FAILED }

const SYSTEMS := {"Windows": "windows", "Linux": "linux", "macOS": "macos"}
const MANIFEST := "update.json"
const MAX_MANIFEST := 65536
const MAX_PACKAGE := 2000000000
const STALLED := 40000         # ms without a single byte before the download is given up
const HEADERS: PackedStringArray = ["User-Agent: FPVAcademy"]   # the usual one names the system
const WORK := ".fpvacademy-update"   # beside the application, so that renaming is enough

## Where the releases are. Tests put a server of their own here.
static var home := "https://github.com/AtnNaz/fpv-academy/releases"

var stage := Stage.IDLE
var version := ""              # of the newer release
var error := ""                # translation key, with FAILED
var progress := 0.0            # 0..1 while loading
var size := 0                  # bytes of the package
var stalled := STALLED
var folder := "user://update/"
var application := get_application()    # what is replaced: a file, on macOS the .app folder
var system: String = SYSTEMS.get(OS.get_name(), "")

var _notes := {}
var _file := {}
var _request: HTTPRequest
var _thread: Thread
var _received := 0
var _heard := 0                # when the last byte came


## Only an exported package can replace itself, and only where a package for it exists.
static func can_update() -> bool:
	return OS.has_feature("template") and not OS.has_feature("selftest") and SYSTEMS.has(OS.get_name()) \
		and (OS.get_name() == "macOS" or OS.has_feature("x86_64"))


static func get_current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version"))


static func get_application() -> String:
	var path := OS.get_executable_path()
	if OS.get_name() == "macOS" and path.get_base_dir().ends_with(".app/Contents/MacOS"):
		return path.get_base_dir().get_base_dir().get_base_dir()
	return path


static func get_page() -> String:
	return home + "/latest"


## "0.10.0" is newer than "0.9.9". Anything that is not three numbers is never newer.
static func is_newer(candidate: String, current: String) -> bool:
	var a := _numbers(candidate)
	var b := _numbers(current)
	return not a.is_empty() and not b.is_empty() and a > b


static func _numbers(text: String) -> Array:
	var form := RegEx.create_from_string("^(\\d{1,4})\\.(\\d{1,4})\\.(\\d{1,4})\\z").search(text)
	return [] if form == null else [int(form.get_string(1)), int(form.get_string(2)), int(form.get_string(3))]


## Checks everything that comes from outside. Returns {} if a value is missing or odd.
static func read_manifest(text: String, for_system: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if not data.get("version") is String or _numbers(data["version"]).is_empty() or not data.get("files") is Dictionary:
		return {}
	var file: Variant = data["files"].get(for_system)
	if not file is Dictionary or not file.get("name") is String or not file.get("sha256") is String or not file.get("size") is float:
		return {}
	if RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9._-]{0,99}\\z").search(file["name"]) == null \
			or RegEx.create_from_string("^[0-9a-f]{64}\\z").search(file["sha256"]) == null \
			or file["size"] < 1.0 or file["size"] > MAX_PACKAGE:
		return {}
	var notes := {}
	if data.get("notes") is Dictionary:
		for language: Variant in data["notes"]:
			if language is String and data["notes"][language] is String:
				notes[language] = data["notes"][language].left(1500)
	return {"version": data["version"], "notes": notes, "file": {"name": file["name"], "sha256": file["sha256"], "size": int(file["size"])}}


func get_notes() -> String:
	return _notes.get(TranslationServer.get_locale().left(2), _notes.get("tr", ""))


func is_busy() -> bool:
	return stage in [Stage.CHECKING, Stage.LOADING, Stage.UNPACKING]


# --- looking ----------------------------------------------------------------------

func check() -> void:
	if is_busy() or stage == Stage.READY:
		return
	_set_stage(Stage.CHECKING)
	_open_request()
	_request.timeout = 15.0
	_request.body_size_limit = MAX_MANIFEST
	_request.request_completed.connect(_on_manifest)
	if _request.request(home + "/latest/download/" + MANIFEST, HEADERS) != OK:
		_fail("UPDATE_ERR_OFFLINE")


func _on_manifest(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_close_request()
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("UPDATE_ERR_OFFLINE")
		return
	var found := read_manifest(body.get_string_from_utf8(), system) if code == 200 else {}
	if found.is_empty():
		_fail("UPDATE_ERR_ANSWER")
		return
	version = found["version"]
	_notes = found["notes"]
	_file = found["file"]
	size = _file["size"]
	_set_stage(Stage.AVAILABLE if is_newer(version, get_current_version()) else Stage.CURRENT)


# --- fetching ---------------------------------------------------------------------

## Fetches and unpacks. Afterwards the stage is READY, and swap() finishes the work.
func install() -> void:
	if _file.is_empty() or is_busy() or not is_newer(version, get_current_version()):
		return
	progress = 0.0
	var problem := _prepare()
	if problem != "":
		_fail(problem)
		return
	_received = 0
	_heard = Time.get_ticks_msec()
	_open_request()
	# Not in a thread: that one waits inside the connection, and cancelling a download that has
	# stopped would hang the game. A megabyte per picture is fast enough.
	_request.download_chunk_size = 1048576
	_request.download_file = _get_archive()
	_request.body_size_limit = size
	_request.request_completed.connect(_on_package)
	_set_stage(Stage.LOADING)
	if _request.request("%s/download/v%s/%s" % [home, version, _file["name"]], HEADERS) != OK:
		_fail("UPDATE_ERR_OFFLINE")


func cancel() -> void:
	if stage != Stage.LOADING:
		return
	_close_request()
	_clear_download()
	_set_stage(Stage.AVAILABLE)


## Finds out before the download whether the application may be replaced at all.
func _prepare() -> String:
	if "/AppTranslocation/" in application:
		return "UPDATE_ERR_MOVE"           # macOS runs a fresh download from a read-only copy
	remove_tree(_get_work())
	if DirAccess.make_dir_recursive_absolute(_get_work()) != OK:
		return "UPDATE_ERR_FOLDER"
	DirAccess.make_dir_recursive_absolute(folder)
	_clear_download()
	# The archive, its content and the old version exist at the same time for a moment.
	var space := DirAccess.open(folder)
	if space == null or space.get_space_left() < size * 5:
		return "UPDATE_ERR_SPACE"
	return ""


func _on_package(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_close_request()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("UPDATE_ERR_DOWNLOAD")
		return
	progress = 1.0
	_set_stage(Stage.UNPACKING)
	_thread = Thread.new()
	_thread.start(_check_and_unpack.bind(ProjectSettings.globalize_path(_get_archive()), _file["sha256"], system, application))


func _process(_delta: float) -> void:
	if stage == Stage.LOADING and _request != null:
		var received := _request.get_downloaded_bytes()
		if received != _received:
			_heard = Time.get_ticks_msec()
			_received = received
			progress = clampf(float(received) / size, 0.0, 1.0)
			changed.emit()
		if Time.get_ticks_msec() - _heard > stalled:
			_close_request()
			_fail("UPDATE_ERR_DOWNLOAD")
	elif stage == Stage.UNPACKING and not _thread.is_alive():
		var problem: String = _thread.wait_to_finish()
		_thread = null
		_clear_download()
		if problem == "":
			_set_stage(Stage.READY)
		else:
			_fail(problem)


# --- unpacking and changing places ------------------------------------------------------

func _get_archive() -> String:
	return folder + "package"


func _get_work() -> String:
	return application.get_base_dir().path_join(WORK)


## Runs in a thread. Returns the translation key of the problem, "" if all went well.
static func _check_and_unpack(archive: String, sha256: String, for_system: String, target: String) -> String:
	if FileAccess.get_sha256(archive) != sha256:
		return "UPDATE_ERR_DAMAGED"
	var work := target.get_base_dir().path_join(WORK)
	var content := work.path_join("content")
	DirAccess.make_dir_recursive_absolute(content)
	var wanted := ""
	match for_system:
		"windows":
			wanted = _take_from_zip(archive, content)
		"linux":
			if OS.execute("tar", ["-xzf", archive, "-C", content]) == 0:
				wanted = _find(content, ".x86_64")
		"macos":
			if OS.execute("/usr/bin/ditto", ["-x", "-k", archive, content]) == 0:
				wanted = _find(content, ".app")
	if wanted == "":
		return "UPDATE_ERR_DAMAGED"
	if for_system == "linux":
		FileAccess.set_unix_permissions(wanted, 0x1ed)      # rwxr-xr-x
	return "" if DirAccess.rename_absolute(wanted, work.path_join("new")) == OK else "UPDATE_ERR_FOLDER"


## The one program in the archive; its path inside does not matter.
static func _take_from_zip(archive: String, content: String) -> String:
	var zip := ZIPReader.new()
	if zip.open(archive) != OK:
		return ""
	var wanted := ""
	for path in zip.get_files():
		if path.get_extension().to_lower() == "exe":
			var bytes := zip.read_file(path)
			var file := FileAccess.open(content.path_join("program"), FileAccess.WRITE)
			if file != null and bytes.size() > 2 and bytes.slice(0, 2).get_string_from_ascii() == "MZ" and file.store_buffer(bytes):
				wanted = content.path_join("program")
			break
	zip.close()
	return wanted


## The entry with this ending, directly in the folder or one level deeper.
static func _find(content: String, ending: String) -> String:
	for place: String in [content] + Array(DirAccess.get_directories_at(content)).map(func(d: String) -> String: return content.path_join(d)):
		for entry in DirAccess.get_directories_at(place) if ending == ".app" else DirAccess.get_files_at(place):
			if entry.ends_with(ending):
				return place.path_join(entry)
	return ""


## Puts the new application in the place of this one. The caller must quit at once: from here
## on the files of the running application are gone. Returns false if nothing was changed.
func swap() -> bool:
	if stage != Stage.READY:
		return false
	var fresh := _get_work().path_join("new")
	var old := _get_work().path_join("old")
	var inside := OS.get_executable_path().trim_prefix(application) if system == "macos" and application == get_application() else ""
	if not FileAccess.file_exists(fresh + inside) and not DirAccess.dir_exists_absolute(fresh + inside):
		_fail("UPDATE_ERR_DAMAGED")
		return false
	if not _rename(application, old):
		_fail("UPDATE_ERR_FOLDER")
		return false
	if not _rename(fresh, application):
		_rename(old, application)
		_fail("UPDATE_ERR_FOLDER")
		return false
	return true


## A virus scanner may hold a new file for a moment.
static func _rename(from: String, to: String) -> bool:
	for i in 15:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		OS.delay_msec(200)
	return false


## Deletes the previous version. It may still be closing at the first try.
func clean_up() -> void:
	remove_tree(_get_work())
	_clear_download()


## Links are removed, never followed.
static func remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.include_hidden = true
	for file in directory.get_files():
		directory.remove(file)
	for sub in directory.get_directories():
		if directory.is_link(sub):
			directory.remove(sub)
		else:
			remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _clear_download() -> void:
	if FileAccess.file_exists(_get_archive()):
		DirAccess.remove_absolute(_get_archive())


# --- helpers ----------------------------------------------------------------------------

func _open_request() -> void:
	_close_request()
	_request = HTTPRequest.new()
	add_child(_request)


func _close_request() -> void:
	if _request != null:
		_request.cancel_request()
		_request.queue_free()
		_request = null


func _set_stage(next: Stage) -> void:
	stage = next
	if next != Stage.FAILED:
		error = ""
	changed.emit()


func _fail(reason: String) -> void:
	_close_request()
	error = reason
	if stage in [Stage.LOADING, Stage.UNPACKING, Stage.READY]:
		remove_tree(_get_work())
		_clear_download()
	stage = Stage.FAILED
	changed.emit()


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
