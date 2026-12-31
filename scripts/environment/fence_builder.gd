class_name FenceBuilder
extends RefCounted
## Boundary parts: welded panel fence on a concrete base wall, slatted gates and
## clipped hedges. Lines are given as map points (x, z) on level ground.

const BAY := 2.5           # metres between two posts


## Local X runs along the line, local Z across it.
static func frame(a: Vector2, b: Vector2) -> Basis:
	var along := (b - a).normalized()
	return Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(-along.y, 0, along.x))


## Fence from a to b. The base wall rises `base` above the ground and the panels
## `height` above that.
static func panel_fence(kit: MeshKit, a: Vector2, b: Vector2, base := 0.5, height := 1.8) -> void:
	var length := a.distance_to(b)
	var count := maxi(roundi(length / BAY), 1)
	var step := length / count
	var basis := frame(a, b)
	var start := Vector3(a.x, 0, a.y)
	var foot := base + 0.07
	var green := SurfaceLibrary.get_material("fence_green")
	var concrete := SurfaceLibrary.get_material("concrete")
	var coping := SurfaceLibrary.get_material("plaster_white")
	var steel := SurfaceLibrary.get_material("steel")
	var put := func(material: Material, along: float, y: float, across: float, size: Vector3, chamfer := 0.0) -> void:
		kit.box(material, Transform3D(basis, start + basis * Vector3(along, y, across)), size, chamfer)
	for i in count:
		var middle := (i + 0.5) * step
		# Cast in sections: the narrow joints show between them.
		put.call(concrete, middle, (base - 0.3) * 0.5, 0.0, Vector3(step - 0.014, base + 0.3, 0.22), 0.01)
		put.call(coping, middle, base + 0.035, 0.0, Vector3(step - 0.014, 0.07, 0.34), 0.015)
		# The folds that stiffen a welded panel.
		for share: float in [0.06, 0.36, 0.66, 0.95]:
			put.call(green, middle, foot + height * share, 0.018, Vector3(step - 0.07, 0.022, 0.03))
		var p := start + basis * Vector3(i * step + 0.03, foot + 0.04, 0)
		var q := start + basis * Vector3((i + 1) * step - 0.03, foot + 0.04, 0)
		var up := Vector3.UP * (height - 0.04)
		kit.quad(SurfaceLibrary.get_material("fence_panel"), p, q, q + up, p + up, basis.z)
	for i in count + 1:
		var x := i * step
		put.call(green, x, foot + (height + 0.06) * 0.5, 0.0, Vector3(0.06, height + 0.06, 0.06))
		put.call(green, x, foot + height + 0.07, 0.0, Vector3(0.076, 0.022, 0.076))
		put.call(steel, x, foot + 0.007, 0.0, Vector3(0.15, 0.014, 0.15))
		for share: float in [0.12, 0.5, 0.88]:
			put.call(steel, x, foot + height * share, 0.028, Vector3(0.1, 0.04, 0.03))
	# Struts hold the last post at both ends against the pull of the line.
	for side: Array in [[0.0, 1.0], [length, -1.0]]:
		if length > 6.0:
			kit.rod(green, start + basis * Vector3(side[0], foot + height * 0.8, -0.05),
				start + basis * Vector3(side[0] + side[1] * 1.2, foot, -0.05), 0.022, 6)
	kit.solid(Transform3D(basis, start + basis * Vector3(length * 0.5, (foot + height) * 0.5, 0)), Vector3(length, foot + height, 0.22))


## Concrete pier with a pale cap, for corners and the ends of a line.
static func pier(kit: MeshKit, at: Vector2, height := 0.72, width := 0.42) -> void:
	kit.box(SurfaceLibrary.get_material("concrete"), Transform3D(Basis.IDENTITY, Vector3(at.x, height * 0.5 - 0.1, at.y)),
		Vector3(width, height + 0.2, width), 0.015, true)
	kit.box(SurfaceLibrary.get_material("plaster_white"), Transform3D(Basis.IDENTITY, Vector3(at.x, height + 0.035, at.y)),
		Vector3(width + 0.1, 0.07, width + 0.1), 0.02)


## Upright green bars in a frame: gate leaves and the screen beside a gate.
static func bars(kit: MeshKit, a: Vector2, b: Vector2, bottom: float, top: float) -> void:
	var green := SurfaceLibrary.get_material("fence_green")
	var length := a.distance_to(b)
	var basis := frame(a, b)
	var start := Vector3(a.x, 0, a.y)
	for y: float in [bottom + 0.05, bottom + (top - bottom) * 0.5, top - 0.04]:
		kit.box(green, Transform3D(basis, start + basis * Vector3(length * 0.5, y, 0)), Vector3(length, 0.08, 0.06), 0.008)
	for x: float in [0.04, length - 0.04]:
		kit.box(green, Transform3D(basis, start + basis * Vector3(x, (bottom + top) * 0.5, 0)), Vector3(0.08, top - bottom, 0.062), 0.008)
	var count := maxi(roundi(length / 0.15), 2)
	for i in range(1, count):
		kit.box(green, Transform3D(basis, start + basis * Vector3(length * i / count, (bottom + top) * 0.5, 0)), Vector3(0.09, top - bottom - 0.1, 0.022))
	kit.solid(Transform3D(basis, start + basis * Vector3(length * 0.5, (bottom + top) * 0.5, 0)), Vector3(length, top - bottom, 0.08))


## Unbroken clipped hedge. The model is 4 m long, 1.9 m high and 1.1 m deep.
static func hedge(props: PropBatch, a: Vector2, b: Vector2, height := 2.2, depth := 1.0, y := 0.0) -> void:
	var length := a.distance_to(b)
	var count := maxi(roundi(length / 3.9), 1)
	var step := length / count
	var basis := frame(a, b)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([a, b])
	for i in count:
		var middle := a.lerp(b, (i + 0.5) / count)
		# Turned round at random, so that the same model does not repeat visibly.
		var turned := basis * Basis(Vector3.UP, PI if rng.randf() < 0.5 else 0.0)
		var size := Vector3(step / 4.0 * 1.03, height / 1.9 * rng.randf_range(0.975, 1.02), depth / 1.1 * rng.randf_range(0.94, 1.03))
		props.put("hedge", Transform3D(turned * Basis.from_scale(size), Vector3(middle.x, y, middle.y)))
