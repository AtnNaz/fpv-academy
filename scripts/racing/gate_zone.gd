class_name GateZone
extends RefCounted
## Decides whether a flight path went through a gate's opening. Works on the
## segment between two physics ticks, so speed cannot make a pass go unnoticed.

## type -> openings as [centre height, half width, half height]
const OPENINGS := {
	"square": [[2.2, 1.3, 1.3]],
	"start": [[1.65, 2.6, 1.3]],
	"arch": [[1.65, 1.6, 1.65]],
	"tower": [[1.65, 1.3, 1.3], [4.87, 1.3, 1.3]],
}


## 1 = passed in the marked direction (local -Z), -1 = backwards, 0 = no pass.
static func crossing(type: String, gate: Transform3D, from: Vector3, to: Vector3) -> int:
	var inverse := gate.affine_inverse()
	var a := inverse * from
	var b := inverse * to
	if (a.z > 0.0) == (b.z > 0.0) or a.is_equal_approx(b):
		return 0
	var p := a.lerp(b, a.z / (a.z - b.z))
	for o: Array in OPENINGS.get(type, []):
		if absf(p.x) <= o[1] and absf(p.y - float(o[0])) <= o[2]:
			return 1 if b.z < a.z else -1
	return 0


## World position of the centre of the (lowest) opening.
static func get_center(type: String, gate: Transform3D) -> Vector3:
	return gate * Vector3(0, OPENINGS[type][0][0], 0)


static func get_size(type: String) -> Vector2:
	return Vector2(OPENINGS[type][0][1], OPENINGS[type][0][2]) * 2.0
