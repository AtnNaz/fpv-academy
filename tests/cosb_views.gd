extends Node
## Takes the same pictures of the school on any map, to compare the two versions.
##   godot --path . res://tests/cosb_views.tscn -- <folder> [map=cosb] [weather=clear] [quality=3] [view ...]
## A view of your own is written name:x,y,z:x,y,z:angle - eye, place looked at, field of view.

const VIEWS := {
	# The first two follow the school's photographs MTAL 8 and MTAL 9.
	"sol": [Vector3(-16, 1.75, 110), Vector3(1.4, 6.25, 85), 43.5],
	"sag": [Vector3(36, 1.9, 106), Vector3(15.2, 6.8, 82), 48.5],
	"cam": [Vector3(-12.2, 4.6, 95), Vector3(-7.9, 5.1, 85), 52.0],
	"kapi": [Vector3(-8, 2.1, 102), Vector3(0, 5, 85), 67.0],
	"dogu": [Vector3(41, 2.1, 75), Vector3(36, 3, 48), 67.0],
	"kule": [Vector3(29, 1.7, 98), Vector3(21, 7, 84), 60.0],
	"giris": [Vector3(-6, 1.7, 94), Vector3(1.5, 3.4, 84), 60.0],
	"parke": [Vector3(-14, 0.7, 103), Vector3(-4, 0.2, 96), 60.0],
	"ucus": [Vector3(-26, 2.2, 101), Vector3(20, 3.0, 97), 90.0],
	"bati": [Vector3(-43, 3.0, 92), Vector3(-27, 6, 74), 65.0],
	"cati": [Vector3(-14, 19.5, 98), Vector3(6, 9, 78), 65.0],
	"rampa": [Vector3(16.5, 1.6, 93), Vector3(8, 1.4, 84), 60.0],
	"kose": [Vector3(36.5, 1.7, 82), Vector3(30, 4.0, 70), 65.0],
	"kus": [Vector3(48, 26, 122), Vector3(8, 4, 78), 55.0],
}


func _ready() -> void:
	var options := {"map": "cosb", "weather": "clear", "quality": "3"}
	var wanted: Array[String] = []
	var args := OS.get_cmdline_user_args()
	for a in args.slice(1):
		if "=" in a:
			options[a.get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			wanted.append(a)
	SettingsManager.path = "user://views_settings.json"
	get_window().size = Vector2i(1600, 900)
	get_window().always_on_top = true
	var manager := EnvironmentManager.new()
	add_child(manager)
	manager.use_conditions = false
	manager.load_map(options["map"])
	var quality := int(options["quality"])
	manager.current.apply_quality(quality)
	GraphicsQuality.apply(get_viewport(), quality)
	manager.current.set_default_gates_enabled(false)
	manager.current.apply_weather(options["weather"])
	var cam := Camera3D.new()
	add_child(cam)
	cam.far = 2500
	cam.current = true
	for id: String in VIEWS if wanted.is_empty() else wanted:
		var view: Array = VIEWS.get(id, [])
		if ":" in id:
			var parts := id.split(":")
			view = [_read(parts[1], manager.current), _read(parts[2], manager.current), float(parts[3])]
			id = parts[0]
		cam.fov = view[2]
		cam.look_at_from_position(view[0], view[1])
		for i in 14:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0].path_join(id + ".png"))
		print("saved ", id)
	SettingsManager._save_queued = false
	get_tree().quit()


## "x,y,z"; a height such as "@1.7" is meant above the ground.
static func _read(text: String, environment: SimEnvironment) -> Vector3:
	var n := text.replace("@", "").split_floats(",")
	return Vector3(n[0], n[1] + (environment.get_ground_height(n[0], n[2]) if "@" in text else 0.0), n[2])
