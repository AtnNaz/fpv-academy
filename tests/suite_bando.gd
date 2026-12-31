extends TestSuite
## The abandoned works: its stored light, the ways through its buildings and the glass.

## Middle of the ways through, as x, height, z.
const WAYS := {
	"ground floor of the block": [Vector3(9.3, 1.8, -24), Vector3(9.3, 1.75, -26.5), Vector3(8.4, 1.8, -30), Vector3(3.0, 1.9, -31.4), Vector3(-2.2, 1.9, -33.2), Vector3(-3.0, 1.9, -37), Vector3(-3, 1.8, -42)],
	"conveyor gallery": [Vector3(31.2, 12.4, -36.8), Vector3(49.0, 1.95, 4.0)],
	"hangar": [Vector3(33, 2.2, 22), Vector3(33.2, 2.4, 10), Vector3(33.9, 2.2, -10)],
	"brick hall": [Vector3(-42.5, 2.4, 28), Vector3(-42.3, 2.3, 10), Vector3(-41.8, 2.3, -5), Vector3(-40.4, 1.9, -10), Vector3(-37.5, 1.9, -18)],
	"steel pipe": [Vector3(-7, 1.95, 36), Vector3(6, 1.95, 37.4), Vector3(16, 1.95, 39.6), Vector3(27, 1.95, 40.4), Vector3(39, 1.95, 39.3)]}


func run() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	manager.load_map("bando")
	await _ticks(4)
	var env := manager.current as BandoEnvironment
	_check("the stored light is there", env._lit.size() > 10 and env._lit.all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("light_tex") != null))
	var ball := SphereShape3D.new()
	ball.radius = 0.35
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	var space := env.get_world_3d().direct_space_state
	for way: String in WAYS:
		var points: Array = WAYS[way]
		var blocked := PackedStringArray()
		for i in points.size() - 1:
			var steps := int(points[i].distance_to(points[i + 1]) / 0.25)
			for k in steps + 1:
				query.transform.origin = points[i].lerp(points[i + 1], float(k) / steps)
				if not space.intersect_shape(query, 1).is_empty():
					blocked.append(str(query.transform.origin.snapped(Vector3.ONE * 0.1)))
		_check(way + " can be flown through", blocked.is_empty(), ", ".join(blocked.slice(0, 4)))
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-25, 0.7, -20), Vector3(-25, 0.7, -35), 1))
	_check("walls are solid", not hit.is_empty() and absf(hit["position"].z + 26.4) < 0.3, str(hit.get("position")))
	for id: String in ["clear", "overcast", "sunset", "mist", "night"]:
		env.apply_weather(id)
		_check("light follows the weather: " + id, env._lit[0].get_shader_parameter("sky_light") is Vector3)

	_check("there are panes to break", env.panes.size() >= 8)
	var pane := env.panes[0]
	var d := await _spawn(500.0)
	d.model.battery.infinite = true
	d.reset_to(Transform3D(pane.global_basis, pane.global_position + pane.global_basis.z * 3.0))
	await _ticks(3)
	d.linear_velocity = -pane.global_basis.z * 14.0
	var slowest := 99.0
	for i in 90:
		await _ticks(1)
		slowest = minf(slowest, absf((pane.global_basis.inverse() * d.linear_velocity).z))
	_check("flying through breaks the glass", pane.broken and not pane._whole.visible and pane._rest.visible)
	_check("and does not stop the drone", slowest > 10.0, "%.1f m/s" % slowest)
	_check("other panes stay whole", env.panes.slice(1).all(func(p: GlassPane) -> bool: return not p.broken))
	pane.shatter(d)
	await _ticks(int(240 * (GlassPane.FALL + 0.2)))
	_check("the shards are gone after a moment", not pane._shards.visible)
	d.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 90, 0)))
	pane._time = GlassPane.MENDS_AFTER
	await _ticks(6)
	_check("the glass is whole again later", not pane.broken and pane._whole.visible and not pane.is_processing())
	manager.queue_free()
