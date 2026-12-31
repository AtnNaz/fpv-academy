extends Node
## Frame times on a map along three low passes round the school (or any map with the same
## places). The first round only warms up and is not counted.
##   godot --path . res://tests/bench_map.tscn -- [map=cosb] [quality=3] [rounds=3] [weather=clear] [scale=1] [route=tak] [without=plants,grass]
## quality is a level of GraphicsQuality: -1 very low, 0 low, 1 medium, 2 high, 3 ultra.
## The window is 1920 x 1080; scale=2 draws 3840 x 2160. Frames are drawn in groups without
## showing them: a display would hold them back at its refresh rate and hide the difference.

const PASSES := [[Vector3(-22, 1.75, 100), Vector3(23, 1.75, 99.5)], [Vector3(41, 2.1, 80), Vector3(41, 2.1, 33)],
	[Vector3(-43.5, 2.1, 26), Vector3(-43.5, 2.1, 72)]]
const FRAMES := 240
const GROUP := 24            # frames drawn one after another
const SETTLE := 4            # of which the first are not counted


func _ready() -> void:
	var options := {"map": "cosb", "quality": "3", "rounds": "3", "weather": "clear", "scale": "1", "route": "", "without": ""}
	for a in OS.get_cmdline_user_args():
		options[a.get_slice("=", 0)] = a.get_slice("=", 1)
	SettingsManager.path = "user://bench_settings.json"
	get_window().size = Vector2i(1920, 1080)
	get_window().always_on_top = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var manager := EnvironmentManager.new()
	add_child(manager)
	manager.use_conditions = false
	var started := Time.get_ticks_msec()
	manager.load_map(options["map"])
	var loading := Time.get_ticks_msec() - started
	manager.current.apply_quality(int(options["quality"]))
	GraphicsQuality.apply(get_viewport(), int(options["quality"]))
	get_viewport().scaling_3d_scale = float(options["scale"])
	manager.current.apply_weather(options["weather"])
	for part: String in options["without"].split(",", false):
		_leave_out(manager.current, part)
	var routes: Array = PASSES
	# A map file may name routes of its own, each a list of [x, y, z]; route=<name> flies only one of them.
	var own := {}
	for name: String in manager.current.data.get("bench_routes", {}):
		own[name] = manager.current.data["bench_routes"][name].map(func(at: Array) -> Vector3: return Vector3(at[0], at[1], at[2]))
	if not own.is_empty():
		routes = [own[options["route"]]] if own.has(options["route"]) else own.values()
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 95.0
	cam.far = 2500.0
	var frames: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var draws := 0
	var triangles := 0
	for round_id in maxi(int(options["rounds"]), 1) + 1:
		for way: Array in routes:
			for i in FRAMES:
				if i % GROUP == 0:
					await get_tree().process_frame
				var at := _along(way, float(i) / FRAMES)
				cam.look_at_from_position(at, at + (_along(way, float(i) / FRAMES + 0.02) - at).normalized())
				cam.force_update_transform()
				var start := Time.get_ticks_usec()
				RenderingServer.force_draw(false, 1.0 / 120.0)
				if round_id > 0 and i % GROUP >= SETTLE:
					frames.append((Time.get_ticks_usec() - start) / 1000.0)
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
					cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu())
					draws = maxi(draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
					triangles = maxi(triangles, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var mean: float = frames.reduce(func(a: float, b: float) -> float: return a + b) / frames.size()
	for list: Array[float] in [frames, gpu, cpu]:
		list.sort()
	if options["route"] + options["without"] != "":
		print("route %s without %s" % [options["route"], options["without"]])
	print("BENCH %s quality %s %s %s | %.0f fps | frame median %.2f p95 %.2f p99 %.2f ms | gpu median %.2f p95 %.2f ms | cpu median %.2f ms | %d draws | %.2f M triangles | video %.0f MB | main %.0f MB | loaded in %d ms" % [
		options["map"], options["quality"], options["weather"], Vector2i(get_window().size * float(options["scale"])), 1000.0 / mean, frames[frames.size() / 2], frames[int(frames.size() * 0.95)], frames[int(frames.size() * 0.99)],
		gpu[gpu.size() / 2], gpu[int(gpu.size() * 0.95)], cpu[cpu.size() / 2], draws, triangles / 1e6,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, OS.get_static_memory_usage() / 1048576.0, loading])
	SettingsManager._save_queued = false
	get_tree().quit()


## Point at a share of the length of a line of points. Two points beyond the end go straight on.
static func _along(way: Array, share: float) -> Vector3:
	var total := 0.0
	for i in way.size() - 1:
		total += way[i].distance_to(way[i + 1])
	var left := share * total
	for i in way.size() - 1:
		var step: float = way[i].distance_to(way[i + 1])
		if left <= step or i == way.size() - 2:
			return way[i] + (way[i + 1] - way[i]) * (left / step)
		left -= step
	return way[0]


## What the parts of a detailed map cost: props, plants, grass, shadows, probes, or a member node by its name.
func _leave_out(env: SimEnvironment, part: String) -> void:
	match part:
		"shadows": (env as OutdoorEnvironment).sky._sun.shadow_enabled = false
		"grass": (env as OutdoorEnvironment).terrain.set_grass_density(0.0)
		"plants": (env as OutdoorEnvironment).vegetation.hide()
		"probes":
			for probe in env.find_children("*", "ReflectionProbe", true, false):
				probe.hide()
		"props":
			for node in env.get_children():
				if node is MultiMeshInstance3D:
					node.hide()
		_: (env.get("_" + part) as Node3D).hide()
