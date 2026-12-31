class_name ReplayDrone
extends Drone
## A drone that is moved by a recording instead of the physics. Cameras, model and
## sound read it like any other drone.


func _ready() -> void:
	super()
	collision_layer = 0
	collision_mask = 0
	contact_monitor = false
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func show_state(state: FlightRecording.State) -> void:
	global_transform = Transform3D(Basis(state.attitude), state.position)
	linear_velocity = state.velocity
	armed = state.armed
	for i in 4:
		model.motors[i].speed = state.motors[i]


func _integrate_forces(_state: PhysicsDirectBodyState3D) -> void:
	pass
