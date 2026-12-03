extends Node

const RATE := 22050
var loop: AudioStreamPlayer
var effects: AudioStreamPlayer
var clicks: AudioStreamWAV
var steps: Array[AudioStreamWAV] = []
var step_index := 0
var loudness := 0.8


func _ready() -> void:
	loop = AudioStreamPlayer.new()
	effects = AudioStreamPlayer.new()
	effects.max_polyphony = 4
	add_child(loop)
	add_child(effects)
	loop.stream = make_sound("room", 2.0, 17)
	clicks = make_sound("click", 0.084, 62)
	for index in range(5):
		steps.append(make_sound("step", 0.18, 99 + index))
	set_level(loudness)
	if DisplayServer.get_name() != "headless":
		loop.play()


func _exit_tree() -> void:
	loop.stop()
	effects.stop()


func set_level(level: float) -> void:
	loudness = level
	loop.volume_db = linear_to_db(maxf(level * 0.43, 0.0001))
	effects.volume_db = linear_to_db(maxf(level * 0.56, 0.0001))


func click() -> void:
	if DisplayServer.get_name() == "headless":
		return
	effects.stream = clicks
	effects.pitch_scale = 1.0
	effects.play()


func footstep(sprinting: bool) -> void:
	if loudness <= 0.001 or DisplayServer.get_name() == "headless":
		return
	effects.stream = steps[step_index]
	effects.pitch_scale = (1.12 if sprinting else 1.0) + (step_index % 3 - 1) * 0.045
	effects.play()
	step_index = (step_index + 1) % steps.size()


func make_sound(kind: String, seconds: float, seed_value: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var frames := roundi(seconds * RATE)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var noise := 0.0
	for index in range(frames):
		var time := float(index) / RATE
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.22)
		var wave := 0.0
		match kind:
			"room":
				var cycles := TAU * time
				wave = sin(cycles * 41.5) * 0.081 + sin(cycles * 56.0 + sin(cycles * 0.5)) * 0.038
				wave += sin(cycles * 98.5) * 0.019 + sin(cycles * 111.5) * 0.012
			"click":
				wave = (noise * 0.74 + sin(TAU * time * 430.0) * 0.16) * exp(-time * 82.0)
			"step":
				var envelope := minf(time * 285.0, 1.0) * exp(-time * 24.0)
				wave = (noise * 0.73 + sin(TAU * time * (87.0 - time * 150.0)) * 0.27) * envelope
				wave += noise * 0.17 * exp(-pow((time - 0.081) * 42.0, 2.0))
		data.encode_s16(index * 2, roundi(clampf(wave, -1.0, 1.0) * 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	if kind == "room":
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = frames
	return stream
