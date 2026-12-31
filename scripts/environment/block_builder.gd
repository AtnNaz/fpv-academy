class_name BlockBuilder
extends RefCounted
## Town buildings: walls carry the window pattern of the surface shader, so a
## whole tower costs a handful of triangles and one collision box.

const FLOOR := 3.3
const SHOP := 4.0


static func mat(material_name: String) -> Material:
	return SurfaceLibrary.get_material(material_name)


static func at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


## Four walls of a box, windows counted from the lower left corner of each.
static func walls(kit: MeshKit, front: String, x: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var c := [Vector3(-h.x, 0, h.z), Vector3(h.x, 0, h.z), Vector3(h.x, 0, -h.z), Vector3(-h.x, 0, -h.z)]
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var up := Vector3.UP * size.y
		var n := (b - a).cross(Vector3.UP).normalized()
		if n.dot(a + b) < 0.0:
			n = -n
		kit.quad(mat(front), x * a, x * b, x * (b + up), x * (a + up), x.basis * n)


## x: ground centre. width and depth in window bays of 3 m.
static func tower(kit: MeshKit, props: PropBatch, x: Transform3D, bays: Vector2i, floors: int, front: String, shop := true, rng_seed := 0) -> float:
	var size := Vector3(bays.x * 3.0, floors * FLOOR, bays.y * 3.0)
	var base := SHOP if shop else 0.0
	if shop:
		kit.box(mat("glass"), x * at(0, SHOP * 0.5, 0), Vector3(size.x - 0.7, SHOP, size.z - 0.7), 0.0)
		for sx: float in [-1.0, 1.0]:
			for i in bays.x / 2 + 1:
				kit.box(mat("concrete"), x * at(-size.x * 0.5 + 0.25 + i * (size.x - 0.5) / (bays.x / 2), SHOP * 0.5, sx * (size.z * 0.5 - 0.2)), Vector3(0.5, SHOP, 0.4), 0.0)
			for i in range(1, bays.y / 2):
				kit.box(mat("concrete"), x * at(sx * (size.x * 0.5 - 0.2), SHOP * 0.5, -size.z * 0.5 + i * size.z / (bays.y / 2)), Vector3(0.4, SHOP, 0.5), 0.0)
		kit.box(mat(["paint_red", "paint_dark", "paint_blue", "paint_green"][rng_seed % 4]), x * at(0, SHOP - 0.25, 0), Vector3(size.x + 0.5, 0.6, size.z + 0.5), 0.02)
	walls(kit, front, x * at(0, base, 0), size)
	var top := base + size.y
	kit.box(mat("concrete"), x * at(0, top - 0.1, 0), Vector3(size.x, 0.2, size.z), 0.0)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("concrete"), x * at(0, top + 0.35, s * (size.z * 0.5 - 0.1)), Vector3(size.x + 0.3, 0.9, 0.4), 0.02, true)
		kit.box(mat("concrete"), x * at(s * (size.x * 0.5 - 0.1), top + 0.35, 0), Vector3(0.4, 0.9, size.z + 0.3), 0.02, true)
	kit.solid(x * at(0, top * 0.5, 0), Vector3(size.x, top, size.z))
	if props != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = rng_seed + 1
		kit.box(mat("concrete"), x * at(size.x * 0.2, top + 1.4, -size.z * 0.18), Vector3(3.6, 2.8, 3.2), 0.03, true)
		for i in 2:
			props.put("roof_unit", x * Transform3D(Basis(Vector3.UP, rng.randi_range(0, 3) * PI * 0.5), Vector3(-size.x * 0.24, top, (i - 0.5) * size.z * 0.42)))
		if floors > 9:
			kit.rod(mat("steel"), x * Vector3(size.x * 0.2, top + 2.8, -size.z * 0.18), x * Vector3(size.x * 0.2, top + 11.0, -size.z * 0.18), 0.08, 6, true)
			kit.box(mat("neon_red"), x * at(size.x * 0.2, top + 11.1, -size.z * 0.18), Vector3(0.25, 0.25, 0.25), 0.05)
	return top
