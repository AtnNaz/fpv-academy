extends Node
## Autoload "AudioManager": motor, wind and effect sounds, volume per bus.

const BUSES: Array[String] = ["Motor", "Ambience", "Effects", "UI"]

var drone: Drone
var camera: CameraManager
var environment: EnvironmentManager
## Speed of a replay: slow motion sounds deeper, 0 is silent.
var pace := 1.0

var _motors: Array[AudioStreamPlayer] = []
var _propellers := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()
var _sounds := {}
var _voices: Array[AudioStreamPlayer] = []   # pool for one-shot sounds
var _next_voice := 0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for bus in BUSES:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	SettingsManager.changed.connect(func(key: String, _v: Variant) -> void:
		if key.begins_with("volume_"):
			_apply_volumes())
	_apply_volumes()

	var motor := SoundBank.motor()
	for i in 4:
		var player := AudioStreamPlayer.new()
		player.stream = motor
		player.bus = "Motor"
		add_child(player)
		_motors.append(player)
	_propellers.stream = SoundBank.noise_loop(0.25, 1.5, 21)
	_propellers.bus = "Motor"
	add_child(_propellers)
	_wind.stream = SoundBank.noise_loop(0.88, 3.0, 22)
	_wind.bus = "Ambience"
	add_child(_wind)

	_sounds = {
		"impact": [SoundBank.impact(), "Effects"],
		"gate": [SoundBank.tones([[0.0, 880.0, 0.12, 0.35], [0.07, 1318.5, 0.22, 0.35]]), "Effects"],
		"lap": [SoundBank.tones([[0.0, 659.3, 0.14, 0.35], [0.1, 880.0, 0.14, 0.35], [0.2, 1318.5, 0.4, 0.4]]), "Effects"],
		"beep": [SoundBank.tones([[0.0, 660.0, 0.22, 0.4]]), "Effects"],
		"go": [SoundBank.tones([[0.0, 1320.0, 0.55, 0.45]]), "Effects"],
		"step": [SoundBank.tones([[0.0, 784.0, 0.12, 0.3], [0.09, 1046.5, 0.24, 0.3]]), "Effects"],
		"success": [SoundBank.tones([[0.0, 523.3, 0.2, 0.3], [0.12, 659.3, 0.2, 0.3], [0.24, 784.0, 0.2, 0.3], [0.36, 1046.5, 0.6, 0.35]]), "Effects"],
		"glass": [SoundBank.glass(), "Effects"],
		"pop": [SoundBank.pop(), "Effects"],
		"shutter": [SoundBank.shutter(), "Effects"],
		"beacon": [SoundBank.tones([[0.0, 1480.0, 0.09, 0.3]], 0.1), "Effects"],
		"penalty": [SoundBank.tones([[0.0, 311.0, 0.16, 0.4], [0.12, 233.0, 0.3, 0.4]], 0.6), "Effects"],
		"focus": [SoundBank.tones([[0.0, 1250.0, 0.035, 0.12]]), "UI"],
		"press": [SoundBank.tones([[0.0, 880.0, 0.05, 0.22], [0.03, 1174.7, 0.08, 0.2]]), "UI"],
	}
	for i in 8:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	for player: AudioStreamPlayer in _motors + [_propellers, _wind] + _voices:
		player.stop()


## Follows a drone from now on.
func attach(new_drone: Drone, new_camera: CameraManager, new_environment: EnvironmentManager) -> void:
	drone = new_drone
	camera = new_camera
	environment = new_environment
	drone.impact.connect(func(speed: float) -> void:
		play("impact", clampf(speed / 9.0, 0.15, 1.0), randf_range(0.85, 1.15)))
	for player: AudioStreamPlayer in _motors + [_propellers, _wind]:
		player.volume_linear = 0.0
		player.play()


func play(sound: String, volume := 1.0, pitch := 1.0) -> void:
	var entry: Array = _sounds[sound]
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = entry[0]
	voice.bus = entry[1]
	voice.volume_linear = volume
	voice.pitch_scale = pitch
	voice.play()


func _process(delta: float) -> void:
	if drone == null or not is_instance_valid(drone):
		return
	var silent := get_tree().paused or pace == 0.0
	var deeper := lerpf(0.55, 1.0, clampf(pace, 0.0, 1.0))
	var outside := 0.55 if camera.view != CameraManager.View.FPV else 1.0
	var average := drone.model.get_average_motor_speed()
	for i in 4:
		var motor := drone.model.motors[i]
		# Pitch follows the blade-pass frequency of the simulated rotor.
		_motors[i].pitch_scale = clampf(motor.get_rps() * 3.0 / SoundBank.MOTOR_BASE_HZ * deeper, 0.08, 9.0)
		var volume := 0.0 if silent else smoothstep(0.02, 0.10, motor.speed) * (0.10 + motor.speed * 0.38) * outside
		_fade(_motors[i], volume, delta)
	_propellers.pitch_scale = clampf(0.6 + average * 1.5, 0.3, 2.5)
	_fade(_propellers, 0.0 if silent else average * average * 0.55 * outside, delta)

	var air := (drone.linear_velocity - drone.model.wind).length()
	var breeze := 0.0 if environment.current == null or environment.current.is_indoor() else 0.05
	_wind.pitch_scale = clampf(0.8 + air * 0.028, 0.8, 2.2)
	_fade(_wind, breeze * 0.5 if silent else breeze + minf(pow(air / 30.0, 1.6), 1.0) * 0.75, delta)


func _fade(player: AudioStreamPlayer, target: float, delta: float) -> void:
	player.volume_linear = lerpf(player.volume_linear, target, 1.0 - exp(-delta * 18.0))


func _apply_volumes() -> void:
	AudioServer.set_bus_volume_linear(0, SettingsManager.get_value("volume_master"))
	for bus in BUSES:
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus),
			SettingsManager.get_value("volume_" + bus.to_lower()))


## Every button in the interface clicks without each screen having to ask.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		node.pressed.connect(play.bind("press"))
		node.focus_entered.connect(play.bind("focus"))
