class_name BatteryModel
extends RefCounted
## LiPo pack: charge used, open-circuit voltage curve and sag under load.

const FULL_CELL_VOLTAGE := 4.2
## Share of motor power that grows linearly with speed (friction, iron and
## profile losses); the rest grows with the cube of speed.
const LINEAR_POWER_SHARE := 0.12

var infinite := false
var charge := 1.0            # 1 = full, 0 = empty
var voltage := 0.0           # pack voltage under load
var current := 0.0           # A

var _cells := 6
var _capacity_ah := 1.3
var _resistance := 0.024
var _motor_max_power := 550.0
var _avionics_power := 6.0


func setup(config: DroneConfig) -> void:
	_cells = config.battery_cells
	_capacity_ah = config.battery_capacity_mah / 1000.0
	_resistance = config.battery_resistance
	_motor_max_power = config.motor_max_power
	_avionics_power = config.avionics_power
	reset()


func reset() -> void:
	charge = 1.0
	current = 0.0
	voltage = FULL_CELL_VOLTAGE * _cells


func step(dt: float, motors: Array[MotorModel]) -> void:
	var power := _avionics_power
	for m in motors:
		power += _motor_max_power * (LINEAR_POWER_SHARE * m.speed
			+ (1.0 - LINEAR_POWER_SHARE) * m.speed * m.speed * m.speed)
	# Current is based on last step's voltage; at 240 Hz the difference is negligible.
	current = power / maxf(voltage, 1.0)
	if not infinite:
		charge = maxf(charge - current * dt / 3600.0 / _capacity_ah, 0.0)
	voltage = maxf(_open_cell_voltage(charge) * _cells - current * _resistance, 0.0)


## Voltage available to the motors relative to a full, unloaded pack.
func get_voltage_ratio() -> float:
	return 0.0 if charge <= 0.0 else voltage / (FULL_CELL_VOLTAGE * _cells)


func get_cell_voltage() -> float:
	return voltage / _cells


## Piecewise-linear approximation of a LiPo discharge curve.
static func _open_cell_voltage(soc: float) -> float:
	if soc > 0.6:
		return lerpf(3.87, 4.2, (soc - 0.6) / 0.4)
	if soc > 0.15:
		return lerpf(3.68, 3.87, (soc - 0.15) / 0.45)
	return lerpf(3.0, 3.68, soc / 0.15)
