class_name Stunts
extends RefCounted
## Stunt routes, map coordinates: [x, y, z, speed]. In the park, y is above ground.


static func _circle(center: Vector3, radius: float, from: float, to: float, steps: int, speed: float,
		u := Vector3.BACK, v := Vector3.UP, drift := Vector3.ZERO) -> Array:
	var points := []
	for i in steps + 1:
		var a := lerpf(from, to, float(i) / steps)
		var p := center + u * cos(a) * radius + v * sin(a) * radius + drift * float(i) / steps
		points.append([p.x, p.y, p.z, speed])
	return points


static func all() -> Dictionary:
	var s := {}
	# Over the unfinished building, down its open shaft, out between the columns.
	s["shaft"] = {"map": "industrial", "weather": "clear", "points": [
		[-47.25, 21, 92, 16], [-47.25, 21, 78, 15], [-47.25, 20.6, 66, 12], [-47.25, 20.2, 57.5, 8.5], [-47.25, 18.0, 53.4, 8.5],
		[-47.25, 13.5, 52.4, 11.5], [-47.25, 8.0, 52.3, 14.5], [-47.25, 4.0, 51.4, 14.5], [-47.25, 1.9, 47.5, 15], [-47.25, 1.7, 41, 18],
		[-47.0, 2.0, 30, 22], [-44, 3.2, 14, 24], [-38, 5, 4, 24]]}
	# Power loop around the crane beam, then a second one tighter.
	var loop := [[-6, 3, 40, 20], [-6, 4.5, 20, 20], [-6, 7.5, 2, 19], [-6, 8.8, -8, 18]]
	loop.append_array(_circle(Vector3(-6, 14.2, -14), 5.4, -PI * 0.5, -PI * 2.5, 12, 15.5, Vector3.BACK))
	loop.append_array([[-6, 9.0, -24, 18], [-6, 11, -40, 20], [-6, 14, -58, 20]])
	s["loop"] = {"map": "industrial", "weather": "sunset", "points": loop}
	# Corkscrew down the chimney.
	var spiral := [[-82, 46, -30, 18], [-86, 46, -44, 18]]
	spiral.append_array(_circle(Vector3(-82, 44, -66), 6.4, PI * 0.5, TAU * 3.0, 33, 19, Vector3.RIGHT, Vector3.BACK, Vector3(0, -39, 0)))
	spiral.append_array([[-75.2, 3.0, -56, 20], [-74, 2.6, -42, 22], [-73, 2.8, -26, 24], [-70, 4, -8, 24], [-66, 6, 10, 24]])
	s["chimney"] = {"map": "industrial", "weather": "clear", "points": spiral}
	# Weave between the silos: gaps of 1.8 m.
	s["silos"] = {"map": "industrial", "weather": "overcast", "points": [
		[-14, 9, -50, 12], [-2, 9, -56, 12], [7, 9, -61.0, 10.5], [12.9, 9, -60.3, 9.5], [17.6, 9, -66, 9.5], [21.8, 9, -71.4, 9.5], [26.0, 9, -66, 9.5],
		[30.2, 9, -60.6, 9.5], [34.4, 9, -66, 9.5], [39, 9, -71.4, 11], [46, 8, -70, 14], [54, 6, -60, 17], [58, 5, -44, 19], [58, 4, -28, 20]]}
	# Straight through a shipping container.
	s["container"] = {"map": "industrial", "weather": "clear", "points": [
		[31, 7, 92, 17], [33.3, 3.4, 80, 18], [34, 1.55, 69, 19], [34, 1.4, 62, 19], [34, 1.4, 58, 19], [34, 1.4, 54, 20], [33, 1.6, 44, 22],
		[26, 2.4, 28, 24], [14, 4, 12, 25], [2, 7, -2, 25]]}
	# Both doors of the warehouse with a barrel roll between them.
	s["warehouse"] = {"map": "industrial", "weather": "sunset", "rolls": [[2.0, 2.6, 1]], "points": [
		[22, 7, -8, 24], [6, 4.6, -8, 25], [-12, 2.8, -8, 26], [-26, 2.5, -8, 27], [-40, 2.7, -8, 27], [-54, 2.7, -8, 27], [-66, 2.7, -8, 27], [-80, 5, -7, 24], [-94, 11, -4, 20]]}
	# The lookout platform of the tower: rail below, roof above.
	var turn := Basis(Vector3.UP, deg_to_rad(15))
	var tower := []
	for q: Array in [[0, 7, 62, 20], [0, 10, 46, 20], [0, 14.2, 28, 19], [0, 16.0, 14, 18], [0, 16.12, 5, 18], [0, 16.12, 0, 18], [0, 16.12, -5, 18], [0, 15.4, -13, 18], [3, 9, -27, 20], [9, 5, -42, 21]]:
		var p := turn * Vector3(q[0], 0, q[2]) + Vector3(-62, q[1], -86)
		tower.append([p.x, p.y, p.z, q[3]])
	s["tower"] = {"map": "park", "weather": "clear", "ground_at": [-62, -86], "points": tower}
	# Flat out, a hand above the grass, through the gates.
	s["grass"] = {"map": "park", "weather": "clear", "terrain": true, "points": [
		[0, 3, 34, 24], [0, 1.5, 14, 27], [0, 1.3, -4, 29], [0, 1.5, -20, 30], [2, 0.9, -36, 30], [10, 2.1, -58, 28], [19, 1.8, -75, 26], [30, 1.7, -92, 24], [44, 2.2, -101, 23], [62, 4, -104, 22], [80, 7, -100, 21]]}
	# Hangar at speed, then straight up into a split.
	var bay := Basis(Vector3.UP, deg_to_rad(20))
	var hangar := []
	for q: Array in [[-4, 9, -62, 22], [0, 5.5, -40, 24], [0, 3.6, -20, 25], [0, 3.2, -8, 25], [0, 3.2, 6, 25], [0, 3.6, 16, 25], [0, 7, 27, 23], [0, 15.5, 33.5, 19], [0, 23, 33.5, 14], [0, 26.3, 29, 11], [0, 24, 24, 12], [0, 16.5, 21.5, 17], [0, 9, 24, 20], [0, 6.0, 34, 22], [0, 6, 50, 22]]:
		var p := bay * Vector3(q[0], 0, q[2]) + Vector3(62, q[1], -30)
		hangar.append([p.x, p.y, p.z, q[3]])
	s["hangar"] = {"map": "park", "weather": "sunset", "rolls": [[2.15, 2.8, 1]], "ground_at": [62, -30], "points": hangar}
	# Two hoops hanging from the hall roof, then a hard turn in front of the wall.
	s["hoops"] = {"map": "hall", "weather": "clear", "points": [
		[6, 2.6, 15, 14], [16, 2.6, 12, 14], [24.5, 2.9, 5.5, 14], [27.8, 3.2, -1.5, 14], [28, 3.2, -6, 14], [28.05, 3.9, -9.5, 14], [28, 4.6, -13, 13], [26, 5.0, -17.2, 12], [20, 4.6, -18.6, 14], [8, 3.4, -15, 17], [-6, 2.4, -8, 19], [-18, 2.4, 1, 19]]}
	return s
