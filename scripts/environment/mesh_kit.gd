class_name MeshKit
extends RefCounted
## Builds original meshes from simple shapes, grouped by material into one
## ArrayMesh so that a whole building costs only a few draw calls.
## UVs are in metres, so surface patterns keep their real size everywhere.
## Triangle winding is derived from the given normal and can not come out wrong.

class Surface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()

var _surfaces := {}     # Material -> Surface
var _boxes: Array = []  # [Transform3D, size] collision boxes
var _cylinders: Array = []  # [centre, radius, height], upright


func triangle(material: Material, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3,
		nc: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	var s: Surface = _surfaces.get(material)
	if s == null:
		s = Surface.new()
		_surfaces[material] = s
	# Godot treats clockwise triangles as front faces.
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t := b; b = c; c = t
		t = nb; nb = nc; nc = t
		var u := ub; ub = uc; uc = u
	s.vertices.append(a); s.vertices.append(b); s.vertices.append(c)
	s.normals.append(na); s.normals.append(nb); s.normals.append(nc)
	s.uvs.append(ua); s.uvs.append(ub); s.uvs.append(uc)


## Flat quad a-b-c-d around its edge. UV origin at a, U along a-b, V along a-d.
func quad(material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3,
		uv_offset := Vector2.ZERO) -> void:
	var u_axis := (b - a).normalized()
	var v_axis := normal.cross(u_axis).normalized()
	if v_axis.dot(d - a) < 0.0:
		v_axis = -v_axis
	var uv := func(p: Vector3) -> Vector2:
		return uv_offset + Vector2((p - a).dot(u_axis), (p - a).dot(v_axis))
	triangle(material, a, b, c, normal, normal, normal, uv.call(a), uv.call(b), uv.call(c))
	triangle(material, a, c, d, normal, normal, normal, uv.call(a), uv.call(c), uv.call(d))


## Box with chamfered edges; the chamfer catches light like a real edge does.
func box(material: Material, xform: Transform3D, size: Vector3, chamfer := 0.0, solid := false) -> void:
	if solid:
		_boxes.append([xform, size])
	var h := size * 0.5
	var c := minf(chamfer, minf(h.x, minf(h.y, h.z)) * 0.9)
	var i := h - Vector3.ONE * c
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			# Keep V vertical on side faces so planks and bricks run correctly.
			var ua := (axis + 1) % 3 if axis != 0 else 2
			var va := (axis + 2) % 3 if axis != 0 else 1
			if axis == 2:
				ua = 0
				va = 1
			u[ua] = i[ua]
			v[va] = i[va]
			var o := n * h[axis]
			var wn := (xform.basis * n).normalized()
			quad(material, xform * (o - u - v), xform * (o + u - v), xform * (o + u + v),
				xform * (o - u + v), wn, Vector2(xform.origin.x + xform.origin.z, xform.origin.y))
	if c <= 0.0:
		return
	for axis in 3:  # 12 edge strips
		var a1 := (axis + 1) % 3
		var a2 := (axis + 2) % 3
		for s1: float in [-1.0, 1.0]:
			for s2: float in [-1.0, 1.0]:
				var p := Vector3.ZERO
				var q := Vector3.ZERO
				var along := Vector3.ZERO
				along[axis] = i[axis]
				p[a1] = s1 * h[a1]; p[a2] = s2 * i[a2]
				q[a1] = s1 * i[a1]; q[a2] = s2 * h[a2]
				var n := Vector3.ZERO
				n[a1] = s1
				n[a2] = s2
				quad(material, xform * (p - along), xform * (p + along), xform * (q + along),
					xform * (q - along), (xform.basis * n).normalized())
	for sx: float in [-1.0, 1.0]:  # 8 corners
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var s := Vector3(sx, sy, sz)
				var n := (xform.basis * s).normalized()
				triangle(material, xform * (Vector3(h.x, i.y, i.z) * s),
					xform * (Vector3(i.x, h.y, i.z) * s), xform * (Vector3(i.x, i.y, h.z) * s), n, n, n)


## Round tube through a list of points, with one radius per point.
func tube(material: Material, points: PackedVector3Array, radii: PackedFloat32Array,
		sides := 10, caps := true) -> void:
	var rings: Array[PackedVector3Array] = []
	var ring_normals: Array[PackedVector3Array] = []
	var lengths := PackedFloat32Array()
	var travelled := 0.0
	var reference := Vector3.UP
	for i in points.size():
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 1, points.size() - 1)]
		var direction := (after - before).normalized()
		if i == 0:
			reference = Vector3.RIGHT if absf(direction.y) > 0.9 else Vector3.UP
		else:
			travelled += points[i].distance_to(points[i - 1])
		lengths.append(travelled)
		# Carrying the reference along avoids twisting between rings.
		reference = (reference - direction * reference.dot(direction)).normalized()
		var other := direction.cross(reference)
		var ring := PackedVector3Array()
		var normals := PackedVector3Array()
		for k in sides + 1:
			var angle := TAU * k / sides
			var n := reference * cos(angle) + other * sin(angle)
			normals.append(n)
			ring.append(points[i] + n * radii[i])
		rings.append(ring)
		ring_normals.append(normals)
	for i in points.size() - 1:
		var around := TAU * maxf(radii[i], 0.01)
		for k in sides:
			var u0 := around * k / sides
			var u1 := around * (k + 1) / sides
			triangle(material, rings[i][k], rings[i][k + 1], rings[i + 1][k + 1],
				ring_normals[i][k], ring_normals[i][k + 1], ring_normals[i + 1][k + 1],
				Vector2(u0, lengths[i]), Vector2(u1, lengths[i]), Vector2(u1, lengths[i + 1]))
			triangle(material, rings[i][k], rings[i + 1][k + 1], rings[i + 1][k],
				ring_normals[i][k], ring_normals[i + 1][k + 1], ring_normals[i + 1][k],
				Vector2(u0, lengths[i]), Vector2(u1, lengths[i + 1]), Vector2(u0, lengths[i + 1]))
	if caps:
		for end: int in [0, points.size() - 1]:
			var inner := 1 if end == 0 else points.size() - 2
			var n := (points[end] - points[inner]).normalized()
			for k in sides:
				triangle(material, points[end], rings[end][k], rings[end][k + 1], n, n, n)


## Straight cylinder, optionally with a collision box around it.
func rod(material: Material, from: Vector3, to: Vector3, radius: float, sides := 10, solid := false) -> void:
	tube(material, PackedVector3Array([from, to]), PackedFloat32Array([radius, radius]), sides)
	if solid:
		var y := (to - from).normalized()
		var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK).normalized()
		_boxes.append([Transform3D(Basis(x, y, x.cross(y)), (from + to) * 0.5),
			Vector3(radius * 1.8, from.distance_to(to), radius * 1.8)])


## Surface of revolution about local Y. profile: x = radius, y = height.
func lathe(material: Material, xform: Transform3D, profile: PackedVector2Array, sides := 20) -> void:
	for i in profile.size() - 1:
		var p := profile[i]
		var q := profile[i + 1]
		if p.is_equal_approx(q):
			continue
		var slope := Vector2(q.y - p.y, p.x - q.x).normalized()
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var n0 := (xform.basis * (d0 * slope.x + Vector3.UP * slope.y)).normalized()
			var n1 := (xform.basis * (d1 * slope.x + Vector3.UP * slope.y)).normalized()
			var p0 := xform * (d0 * p.x + Vector3.UP * p.y)
			var p1 := xform * (d1 * p.x + Vector3.UP * p.y)
			var q0 := xform * (d0 * q.x + Vector3.UP * q.y)
			var q1 := xform * (d1 * q.x + Vector3.UP * q.y)
			var u0 := a0 * maxf(p.x, q.x)
			var u1 := a1 * maxf(p.x, q.x)
			if p.x > 0.00001:
				triangle(material, p0, p1, q1, n0, n1, n1, Vector2(u0, p.y), Vector2(u1, p.y), Vector2(u1, q.y))
			if q.x > 0.00001:
				triangle(material, p0, q1, q0, n0, n1, n0, Vector2(u0, p.y), Vector2(u1, q.y), Vector2(u0, q.y))


## Extrudes a 2D outline (local XZ plane) along local Y by `thickness`.
func plate(material: Material, xform: Transform3D, outline: PackedVector2Array, thickness: float) -> void:
	var half := thickness * 0.5
	var indices := Geometry2D.triangulate_polygon(outline)
	for side: float in [-1.0, 1.0]:
		var n := (xform.basis * (Vector3.UP * side)).normalized()
		for t in range(0, indices.size(), 3):
			var p: Array[Vector3] = []
			for k in 3:
				var o := outline[indices[t + k]]
				p.append(xform * Vector3(o.x, half * side, o.y))
			triangle(material, p[0], p[1], p[2], n, n, n, outline[indices[t]],
				outline[indices[t + 1]], outline[indices[t + 2]])
	var orientation := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		var edge := (q - p).normalized()
		var n := (xform.basis * Vector3(edge.y, 0, -edge.x)).normalized() * orientation
		quad(material, xform * Vector3(p.x, -half, p.y), xform * Vector3(q.x, -half, q.y),
			xform * Vector3(q.x, half, q.y), xform * Vector3(p.x, half, p.y), n)


## Invisible collision box.
func solid(xform: Transform3D, size: Vector3) -> void:
	_boxes.append([xform, size])


## Invisible upright collision cylinder.
func solid_cylinder(center: Vector3, radius: float, height: float) -> void:
	_cylinders.append([center, radius, height])


func build_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for material: Material in _surfaces:
		var s: Surface = _surfaces[material]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.vertices
		arrays[Mesh.ARRAY_NORMAL] = s.normals
		arrays[Mesh.ARRAY_TEX_UV] = s.uvs
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


## Adds the mesh, and a static body when there are collision boxes, under parent.
func attach(parent: Node3D, xform := Transform3D.IDENTITY) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = build_mesh()
	instance.transform = xform
	parent.add_child(instance)
	attach_collision(parent, xform)
	return instance


func attach_collision(parent: Node3D, xform := Transform3D.IDENTITY) -> void:
	if _boxes.is_empty() and _cylinders.is_empty():
		return
	var body := StaticBody3D.new()
	body.transform = xform
	for b: Array in _boxes:
		var shape := BoxShape3D.new()
		shape.size = (b[1] as Vector3).max(Vector3.ONE * 0.02)
		var node := CollisionShape3D.new()
		node.shape = shape
		node.transform = b[0]
		body.add_child(node)
	for c: Array in _cylinders:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = c[1]
		cylinder.height = c[2]
		var holder := CollisionShape3D.new()
		holder.shape = cylinder
		holder.position = c[0]
		body.add_child(holder)
	parent.add_child(body)
