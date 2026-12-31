extends SceneTree
## Writes the licences of the engine and of everything in it to a file, for the packages.
##   godot --headless --path . --script res://tools/third_party.gd -- <file>


func _init() -> void:
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("FPV Academy is made with the Godot Engine, https://godotengine.org\n\n" + Engine.get_license_text() + "\n\nComponents of the engine\n\n")
	for component: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in component["parts"]:
			file.store_string("%s\n  Copyright %s\n  Licence: %s\n" % [component["name"], "\n  Copyright ".join(PackedStringArray(part["copyright"])), part["license"]])
	var licenses := Engine.get_license_info()
	for id: String in licenses:
		file.store_string("\n---- %s ----\n\n%s\n" % [id, licenses[id]])
	file.close()
	quit()
