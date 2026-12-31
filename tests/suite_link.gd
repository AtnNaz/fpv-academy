extends TestSuite
## The picture behind walls, trees and hills, and its setting in the app.


func run() -> void:
	if not "part=app" in arguments:
		await _made_up_places()
		await _real_maps()
	if not "part=maps" in arguments:
		await _in_the_app()


func _made_up_places() -> void:
	var place := Node3D.new()
	add_child(place)
	var link := VideoLink.new()
	add_child(link)
	var house := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(30, 20, 20)
	house.add_child(box)
	house.position = Vector3(0, 10, -60)
	place.add_child(house)
	var grove := StaticBody3D.new()
	grove.add_to_group("trees")
	for i in 6:
		var trunk := CollisionShape3D.new()
		trunk.shape = CylinderShape3D.new()
		trunk.shape.height = 8.0
		trunk.shape.radius = 0.2
		trunk.position = Vector3(200 + i * 5.0, 4, -40)
		grove.add_child(trunk)
	place.add_child(grove)
	link.begin(place)
	await _ticks(2)
	var eye := Vector3(0, 1.6, 0)
	_near("open air, 100 m away: perfect", link.get_weakness(eye, Vector3(100, 10, 0)), 0.0, 1e-6)
	_near("  ...and just as good five kilometres away", link.get_weakness(eye, Vector3(0, 40, 5000)), 0.0, 1e-6)
	var behind := link.get_weakness(eye, Vector3(0, 5, -100))
	_check("behind a house the picture gets noisy", behind > 0.3 and behind < 0.9, "%.2f" % behind)
	_near("  ...by the same amount further behind it", link.get_weakness(eye, Vector3(0, 5, -900)), behind, 0.12)
	_near("  ...above the roof it is back", link.get_weakness(eye, Vector3(0, 60, -100)), 0.0, 0.01)
	var post := StaticBody3D.new()
	var thin := CollisionShape3D.new()
	thin.shape = CylinderShape3D.new()
	thin.shape.radius = 0.08
	thin.shape.height = 6.0
	post.add_child(thin)
	post.position = Vector3(3, 2, 40)
	place.add_child(post)
	await _ticks(2)
	_check("a lamp post hardly counts", link.get_weakness(Vector3(3, 1.6, 0), Vector3(3, 2, 80)) < 0.05)
	var lost := 0
	var last := 0.0
	for i in 80:
		var now := link.get_weakness(eye, Vector3(-60 + i * 0.5, 5, -100))
		lost = maxi(lost, roundi((now - last) * 100.0))
		last = now
	_check("  ...and at the corner it fades in steps", lost < 45, "largest step %d %%" % lost)
	var through := link._leaf_loss(Vector3(190, 5, -40), Vector3(240, 5, -40))
	_check("six trees in a row weaken the signal", through > 10.0 and through <= VideoLink.LEAVES_MOST, "%.1f dB" % through)
	_near("  ...beside them nothing is lost", link._leaf_loss(Vector3(190, 5, -20), Vector3(240, 5, -20)), 0.0, 1e-6)
	_near("  ...nor above them", link._leaf_loss(Vector3(190, 14, -40), Vector3(240, 14, -40)), 0.0, 1e-6)
	_near("a way through the middle of a crown is as long as the crown is wide",
		VideoLink._chord(Vector3(-20, 0, 0), Vector3(20, 0, 0), Vector3.ZERO, Vector2(3, 5)), 6.0, 0.01)
	_near("a way that ends in the middle counts half", VideoLink._chord(Vector3(-20, 0, 0), Vector3.ZERO, Vector3.ZERO, Vector2(3, 5)), 3.0, 0.01)
	place.queue_free()
	link.queue_free()


## Every track must stay flyable; the worst gate is only reported.
func _real_maps() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	var link := VideoLink.new()
	add_child(link)
	for track in TrackData.list_all():
		if not track.builtin:
			continue
		manager.load_map(track.map)
		link.begin(manager.current)
		await _ticks(3)
		var eye := track.get_start(manager.current).origin + Vector3.UP * VideoLink.EYES
		var values: Array[float] = []
		var started := Time.get_ticks_usec()
		for i in track.gates.size():
			values.append(1.0 - link.get_weakness(eye, GateZone.get_center(track.gates[i].type, track.gates[i].get_transform(manager.current))))
		var cost := (Time.get_ticks_usec() - started) / 1000.0 / track.gates.size()
		var mean := 0.0
		for v in values:
			mean += v / values.size()
		_check("%s: the first gate is seen clearly" % track.id, values[0] > 0.8,
			"first %.2f, mean %.2f, worst %.2f, %.2f ms a look, crowns %d" % [values[0], mean, values.min(), cost, link._crowns.size()])
		_check("  ...and working it out costs little", cost < 5.0)
	manager.queue_free()
	link.queue_free()
	await _ticks(2)


func _in_the_app() -> void:
	SettingsManager.set_value("map", "park")
	var app: Node = load("res://scenes/main/main.tscn").instantiate()
	add_child(app)
	while app.state == app.State.LOADING:
		await get_tree().process_frame
	_check("the picture loss is off at first", not SettingsManager.get_value("video_loss"))
	await app.start_free_flight()
	await _ticks(60)
	_check("  ...so a flight has none", not app.link.active and app.hud._values["timer_detail"].text == "")
	var started: Vector3 = app.drone.global_position
	app.drone.reset_to(Transform3D(Basis.IDENTITY, started + Vector3(6, 30, 5)))
	await _ticks(3)
	SettingsManager.set_value("video_loss", true)
	await _ticks(60)
	await get_tree().process_frame
	_check("switched on during the flight it works at once", app.link.active and "100" in app.hud._values["timer_detail"].text, app.hud._values["timer_detail"].text)
	_check("  ...beside the pilot the picture is clear", app.link.noise < 0.02)
	_check("  ...and the pilot stands where the flight began", app.link._home.distance_to(started) < 2.0, str(app.link._home.distance_to(started)))
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(90, 60, 40)
	wall.add_child(box)
	wall.position = app.drone.global_position + Vector3(0, 0, 60)
	app.world.add_child(wall)
	app.link._home = app.drone.global_position + Vector3(0, 2, 160)
	await _ticks(240)
	await get_tree().process_frame
	_check("  ...and with a big building between it gets noisy, but stays to be seen", app.link.noise > 0.1 and app.link.noise < 0.36 and app.hud._noise.visible, "%.2f" % app.link.noise)
	app.camera.set_view(CameraManager.View.CHASE)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the view from outside has no snow", not app.hud._noise.visible)
	SettingsManager.set_value("video_loss", false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("switched off it is gone", app.link.noise == 0.0 and not app.hud._noise.visible)
	SettingsManager.set_value("video_loss", true)
	await app.start_lesson(TrainingManager.get_lessons()[0])
	await _ticks(5)
	_check("lessons never have it", not app.link.active)
	app.queue_free()
	await _ticks(2)
