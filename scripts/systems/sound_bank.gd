class_name SoundBank
extends RefCounted
## Synthesises every sound at start-up, so the project ships no audio files.

const RATE := 22050
## The motor loop contains this blade-pass frequency; playback pitch scales it.
const MOTOR_BASE_HZ := 240.0


static func motor() -> AudioStreamWAV:
	# 0.25 s holds a whole number of periods of every partial, so it loops cleanly.
	var count := RATE / 4
	var samples := PackedFloat32Array()
	samples.resize(count)
	var partials: Array = []
	for k in range(1, 9):
		partials.append([MOTOR_BASE_HZ * k, 0.55 / pow(k, 1.15), k * 1.7])
	# Shaft-speed tones from small imbalances give the rough edge.
	for k: Array in [[1, 0.26], [2, 0.16], [4, 0.10], [5, 0.08]]:
		partials.append([MOTOR_BASE_HZ / 3.0 * k[0], k[1], k[0] * 0.9])
	for i in count:
		var t := float(i) / count * 0.25
		var v := 0.0
		for p: Array in partials:
			v += sin(TAU * p[0] * t + p[2]) * p[1]
		samples[i] = tanh(v * 0.9) * 0.55
	return _stream(samples, true)


## Filtered noise. smooth: 0 = bright hiss .. 1 = deep rumble.
static func noise_loop(smooth: float, seconds: float, seed_value: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := int(RATE * seconds)
	var overlap := RATE / 4
	var raw := PackedFloat32Array()
	raw.resize(count + overlap)
	var a := lerpf(0.75, 0.02, smooth)
	var low := 0.0
	var lower := 0.0
	for i in raw.size():
		low += (rng.randf_range(-1, 1) - low) * a
		lower += (low - lower) * a * 0.15
		raw[i] = low - lower
	var samples := raw.slice(0, count)
	for i in overlap:   # blend the end into the start for a seamless loop
		var t := float(i) / overlap
		samples[i] = raw[i] * sqrt(t) + raw[count + i] * sqrt(1.0 - t)
	return _stream(_normalise(samples, 0.7), true)


static func impact() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var samples := PackedFloat32Array()
	samples.resize(int(RATE * 0.5))
	var low := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		low += (rng.randf_range(-1, 1) - low) * 0.45
		samples[i] = low * exp(-t * 26.0) + sin(TAU * (95.0 - t * 90.0) * t) * exp(-t * 15.0) * 0.8 \
			+ sin(TAU * 1730.0 * t) * exp(-t * 45.0) * 0.18
	return _stream(_normalise(samples, 0.9), false)


static func pop() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var samples := PackedFloat32Array()
	samples.resize(int(RATE * 0.16))
	for i in samples.size():
		var t := float(i) / RATE
		samples[i] = rng.randf_range(-1, 1) * exp(-t * 90.0) + sin(TAU * (420.0 - t * 1800.0) * t) * exp(-t * 45.0) * 0.6
	return _stream(_normalise(samples, 0.85), false)


## A pane bursting, then shards ringing on the ground.
static func glass() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var samples := PackedFloat32Array()
	samples.resize(int(RATE * 1.5))
	var high := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var hiss := rng.randf_range(-1, 1)
		high = hiss - high * 0.55
		samples[i] = high * (exp(-t * 34.0) * 1.1 + exp(-t * 7.0) * 0.16)
	for k in 46:
		var start := pow(rng.randf(), 1.6) * 1.1 + 0.01
		var pitch := rng.randf_range(2300.0, 8200.0)
		var loud := rng.randf_range(0.05, 0.30) * (1.0 - start * 0.6)
		for i in int(RATE * 0.16):
			var n := int(start * RATE) + i
			if n >= samples.size():
				break
			var t := float(i) / RATE
			samples[n] += (sin(TAU * pitch * t) + sin(TAU * pitch * 1.52 * t) * 0.5) * exp(-t * 42.0) * loud
	return _stream(_normalise(samples, 0.9), false)


## Two quick clicks of a camera.
static func shutter() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var samples := PackedFloat32Array()
	samples.resize(int(RATE * 0.2))
	for i in samples.size():
		var t := float(i) / RATE
		var late := maxf(t - 0.075, 0.0)
		samples[i] = rng.randf_range(-1, 1) * (exp(-t * 260.0) + (exp(-late * 200.0) * 0.8 if t > 0.075 else 0.0))
	return _stream(_normalise(samples, 0.6), false)


## notes: [[start s, frequency Hz, length s, volume], ...]
static func tones(notes: Array, softness := 0.25) -> AudioStreamWAV:
	var length := 0.0
	for n: Array in notes:
		length = maxf(length, n[0] + n[2])
	var samples := PackedFloat32Array()
	samples.resize(int(RATE * (length + 0.02)))
	for n: Array in notes:
		var first := int(n[0] * RATE)
		for i in int(n[2] * RATE):
			var t := float(i) / RATE
			var envelope := minf(t / 0.004, 1.0) * exp(-t * 5.0 / n[2])
			samples[first + i] += (sin(TAU * n[1] * t) + sin(TAU * n[1] * 2.0 * t) * softness) * envelope * n[3]
	return _stream(samples, false)


## Sound of the opening animation: propellers spin up, a chord with the name, and the drone
## rushes past. The times are seconds from the start.
static func take_off(lift: float, chord: float, leave: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var samples := PackedFloat32Array()
	samples.resize(int(RATE * (leave + 1.0)))
	var phase := 0.0
	var air := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var spin := minf(t / 0.9, 1.0)
		var gone := maxf(t - leave, 0.0)
		# The pitch climbs with the propellers and falls when the drone has passed.
		phase += TAU * (45.0 + 150.0 * spin * spin + 190.0 * smoothstep(0.0, 0.35, gone) - 200.0 * smoothstep(0.35, 0.9, gone)) / RATE
		var motor := (sin(phase) + 0.5 * sin(phase * 2.01) + 0.3 * sin(phase * 3.0)) * 0.16 * spin
		motor *= lerpf(1.0, 0.45, smoothstep(lift, chord + 0.5, t))
		air += (rng.randf_range(-1.0, 1.0) - air) * 0.22
		var wind := air * (0.5 * spin * exp(-absf(t - lift) * 4.0) + 1.5 * smoothstep(0.0, 0.4, gone))
		samples[i] = (motor * (1.0 + 1.2 * smoothstep(0.0, 0.35, gone)) + wind) * (1.0 - smoothstep(0.4, 0.95, gone))
	for n: Array in [[0.0, 220.0], [0.05, 329.6], [0.1, 440.0], [0.16, 659.3], [0.22, 880.0]]:
		var first := int((chord + n[0]) * RATE)
		for i in mini(int(1.9 * RATE), samples.size() - first):
			var t := float(i) / RATE
			samples[first + i] += (sin(TAU * n[1] * t) + 0.3 * sin(TAU * n[1] * 2.0 * t)) * minf(t / 0.012, 1.0) * exp(-t * 2.4) * 0.1
	return _stream(_normalise(samples, 0.6), false)


static func _normalise(samples: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var highest := 0.0001
	for v in samples:
		highest = maxf(highest, absf(v))
	for i in samples.size():
		samples[i] *= peak / highest
	return samples


static func _stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream
