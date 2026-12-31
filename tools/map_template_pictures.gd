extends Node
## Draws the pictures of the map templates:
##   godot --path . res://tools/map_template_pictures.tscn


func _ready() -> void:
	get_window().always_on_top = true
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	var editor := MapEditor.new()
	add_child(editor)
	editor.set_active(true)
	for id: String in ["empty"] + MapDesign.TEMPLATES:
		var design := MapDesign.create_from(id)
		if id == "empty":
			design["seed"] = 6
		editor.open(design, manager)
		(editor.environment as CustomEnvironment).rebuild_vegetation(design, 2)
		for i in 20:
			await get_tree().process_frame
		await editor.save_picture("res://assets/textures/templates/%s.jpg" % id)
	print("done")
	get_tree().quit()
