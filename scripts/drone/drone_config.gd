class_name DroneConfig
extends RefCounted
## Every number the simulation uses, in SI units. Built by DroneLibrary from a
## preset file and the workshop settings.

class AxisRate:
	var center := 0.0      # rad/s per unit stick around centre
	var maximum := 0.0     # rad/s at full stick
	var expo := 0.0

class AxisPid:
	var p := 0.0
	var i := 0.0
	var d := 0.0
	var ff := 0.0
	var i_limit := 0.0

var id := ""
var mass := 0.65
var inertia := Vector3(0.0034, 0.0058, 0.0030)  # x = pitch, y = yaw, z = roll
var arm_length := 0.11
var collision_size := Vector3(0.21, 0.055, 0.21)

var motor_max_thrust := 13.0
var motor_max_rps := 450.0
var motor_spin_up := 0.025
var motor_spin_down := 0.035
var motor_idle := 0.055
var rotor_inertia := 0.000006
var torque_per_thrust := 0.014

var prop_zero_thrust_pitch := 0.137  # metres advanced per turn at which thrust vanishes
var prop_in_plane_drag := 0.00015

var drag_area := Vector3(0.011, 0.022, 0.010)
var angular_drag := 0.00002

var battery_cells := 6
var battery_capacity_mah := 1300.0
var battery_resistance := 0.024
var motor_max_power := 550.0
var avionics_power := 6.0

var rate_pitch := AxisRate.new()
var rate_yaw := AxisRate.new()
var rate_roll := AxisRate.new()

var angle_max_tilt := deg_to_rad(40.0)
var angle_level_gain := 7.0
var angle_max_level_rate := deg_to_rad(360.0)
var angle_yaw_rate := deg_to_rad(160.0)

var pid_pitch := AxisPid.new()
var pid_yaw := AxisPid.new()
var pid_roll := AxisPid.new()
var d_filter_hz := 70.0

var impact_count_speed := 1.5
var impact_crash_speed := 7.0
var camera_position := Vector3(0, 0.035, -0.075)


static func from_dict(d: Dictionary) -> DroneConfig:
	var c := DroneConfig.new()
	c.id = d.get("id", "custom")
	# The simulation divides by these, so they are kept strictly positive.
	c.mass = maxf(d.get("mass_kg", c.mass), 0.02)
	var inertia_d: Dictionary = d.get("inertia_kg_m2", {})
	c.inertia = Vector3(
		maxf(inertia_d.get("pitch", c.inertia.x), 1e-6),
		maxf(inertia_d.get("yaw", c.inertia.y), 1e-6),
		maxf(inertia_d.get("roll", c.inertia.z), 1e-6))
	c.arm_length = d.get("arm_length_m", c.arm_length)
	c.collision_size = _vec3(d.get("collision_size_m", []), c.collision_size)

	var m: Dictionary = d.get("motor", {})
	c.motor_max_thrust = maxf(m.get("max_thrust_n", c.motor_max_thrust), 0.01)
	c.motor_max_rps = maxf(m.get("max_rpm", c.motor_max_rps * 60.0) / 60.0, 1.0)
	c.motor_spin_up = maxf(m.get("spin_up_time_s", c.motor_spin_up), 0.001)
	c.motor_spin_down = maxf(m.get("spin_down_time_s", c.motor_spin_down), 0.001)
	c.motor_idle = clampf(m.get("idle_command", c.motor_idle), 0.0, 0.3)
	c.rotor_inertia = m.get("rotor_inertia_kg_m2", c.rotor_inertia)
	c.torque_per_thrust = m.get("torque_per_thrust_m", c.torque_per_thrust)

	var p: Dictionary = d.get("propeller", {})
	c.prop_zero_thrust_pitch = maxf(
		p.get("pitch_m", 0.114) * p.get("zero_thrust_pitch_factor", 1.2), 0.005)
	c.prop_in_plane_drag = p.get("in_plane_drag", c.prop_in_plane_drag)

	var a: Dictionary = d.get("aero", {})
	var area: Dictionary = a.get("drag_area_m2", {})
	c.drag_area = Vector3(area.get("side", c.drag_area.x), area.get("top", c.drag_area.y),
		area.get("front", c.drag_area.z))
	c.angular_drag = a.get("angular_drag", c.angular_drag)

	var b: Dictionary = d.get("battery", {})
	c.battery_cells = maxi(int(b.get("cells", c.battery_cells)), 1)
	c.battery_capacity_mah = maxf(b.get("capacity_mah", c.battery_capacity_mah), 1.0)
	c.battery_resistance = b.get("internal_resistance_ohm", c.battery_resistance)
	c.motor_max_power = b.get("motor_max_power_w", c.motor_max_power)
	c.avionics_power = b.get("avionics_power_w", c.avionics_power)

	var r: Dictionary = d.get("rates_deg_s", {})
	_read_rate(c.rate_pitch, r.get("pitch", {}))
	_read_rate(c.rate_yaw, r.get("yaw", {}))
	_read_rate(c.rate_roll, r.get("roll", {}))

	var ang: Dictionary = d.get("angle_mode", {})
	c.angle_max_tilt = deg_to_rad(clampf(ang.get("max_tilt_deg", 40.0), 5.0, 80.0))
	c.angle_level_gain = ang.get("level_gain", c.angle_level_gain)
	c.angle_max_level_rate = deg_to_rad(ang.get("max_level_rate_deg_s", 360.0))
	c.angle_yaw_rate = deg_to_rad(ang.get("yaw_rate_deg_s", 160.0))

	var pid: Dictionary = d.get("pid", {})
	_read_pid(c.pid_pitch, pid.get("pitch", {}), 0.025, 0.065, 0.0005)
	_read_pid(c.pid_yaw, pid.get("yaw", {}), 0.14, 0.25, 0.0)
	_read_pid(c.pid_roll, pid.get("roll", {}), 0.022, 0.06, 0.00045)
	c.d_filter_hz = maxf(pid.get("d_filter_hz", 70.0), 1.0)

	var im: Dictionary = d.get("impact", {})
	c.impact_count_speed = im.get("count_speed_ms", c.impact_count_speed)
	c.impact_crash_speed = im.get("crash_speed_ms", c.impact_crash_speed)
	c.camera_position = _vec3(d.get("camera", {}).get("position_m", []), c.camera_position)
	return c


## Throttle (0..1) at which a full battery exactly carries the drone's weight.
## Thrust grows with the square of motor speed, hence the square root.
func hover_throttle(gravity := 9.81) -> float:
	return clampf(sqrt(mass * gravity / (4.0 * motor_max_thrust)), 0.05, 0.95)


static func _vec3(a: Array, fallback: Vector3) -> Vector3:
	return Vector3(a[0], a[1], a[2]) if a.size() == 3 else fallback


static func _read_rate(target: AxisRate, d: Dictionary) -> void:
	target.center = deg_to_rad(d.get("center", 200.0))
	target.maximum = deg_to_rad(d.get("max", 670.0))
	target.expo = clampf(d.get("expo", 0.35), 0.0, 1.0)


static func _read_pid(target: AxisPid, d: Dictionary, p: float, i: float, dd: float) -> void:
	target.p = d.get("p", p)
	target.i = d.get("i", i)
	target.d = d.get("d", dd)
	target.ff = d.get("ff", 0.0)
	target.i_limit = d.get("i_limit", 0.2)
