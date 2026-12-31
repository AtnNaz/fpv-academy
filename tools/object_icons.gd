extends Node
## Draws the small pictures of the map designer's palette:
##   godot --path . res://tools/object_icons.tscn


func _ready() -> void:
	get_window().always_on_top = true
	var view := SubViewport.new()
	view.size = Vector2i(192, 192)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_8X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0, 0, 0, 0)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.8, 0.86, 1.0)
	world.environment.ambient_light_energy = 0.75
	world.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.environment.tonemap_exposure = 1.4
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 24, 0)
	sun.light_energy = 1.9
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 24
	camera.far = 2000
	view.add_child(camera)
	camera.make_current()
	for category in ObjectCatalog.CATEGORIES:
		for type: String in ObjectCatalog.get_types(category):
			var node := ObjectCatalog.create_node(ObjectCatalog.create(type), 0)
			view.add_child(node)
			var box := MapEditor._get_bounds(node)
			var reach := box.size.length() * 0.5
			var direction := Vector3(0.62, 0.42, 0.85).normalized()
			camera.look_at_from_position(box.get_center() + direction * reach / sin(deg_to_rad(12.0)) * 0.92, box.get_center())
			for i in 3:
				await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.resize(96, 96, Image.INTERPOLATE_LANCZOS)
			image.save_png("res://assets/textures/objects/%s.png" % type)
			node.free()
	print("done")
	get_tree().quit()
