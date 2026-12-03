extends Node

const RATE := 22050
var loop: AudioStreamPlayer
var effects: AudioStreamPlayer
var foley: AudioStreamPlayer
var camera_cues := {}
var steps: Array[AudioStreamWAV] = []
var step_index := 0
var loudness := 0.8


func _ready() -> void:
	loop = AudioStreamPlayer.new()
	effects = AudioStreamPlayer.new()
	effects.max_polyphony = 4
	add_child(loop)
	add_child(effects)
	foley = AudioStreamPlayer.new()
	foley.max_polyphony = 3
	add_child(foley)
	loop.stream = make_sound("room", 2.0, 17)
	for cue in [["shutter", 0.156], ["empty", 0.087], ["mode", 0.080], ["focus_lock", 0.094],
		["latch", 0.089], ["eject", 0.145], ["insert", 0.164], ["close", 0.130], ["card_hit", 0.14]]:
		camera_cues[cue[0]] = make_sound(cue[0], cue[1], 40 + camera_cues.size() * 13)
	for index in range(5):
		steps.append(make_sound("step", 0.18, 99 + index))
	set_level(loudness)
	if DisplayServer.get_name() != "headless":
		loop.play()


func _exit_tree() -> void:
	loop.stop()
	effects.stop()
	foley.stop()


func set_level(level: float) -> void:
	loudness = level
	loop.volume_db = linear_to_db(maxf(level * 0.43, 0.0001))
	effects.volume_db = linear_to_db(maxf(level * 0.56, 0.0001))
	foley.volume_db = linear_to_db(maxf(level * 0.68, 0.0001))


func play_cue(cue: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	foley.stream = camera_cues[cue]
	foley.play()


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
			"shutter":
				wave = impact(time, 0.0, 920.0, noise) * 0.68
				wave += impact(time, 0.029, 680.0, noise) * 0.48
				wave += sin(TAU * (1700.0 * time + 4100.0 * time * time)) * 0.063 * exp(-time * 31.0)
			"focus_lock":
				wave = sin(TAU * 1660.0 * time) * 0.13 * minf(time * 150.0, 1.0) * exp(-time * 40.0)
			"eject":
				wave = impact(time, 0.008, 750.0, noise) * 0.46 + impact(time, 0.048, 550.0, noise) * 0.49
			"insert":
				wave = impact(time, 0.010, 420.0, noise) * 0.27 + impact(time, 0.070, 780.0, noise) * 0.56
			"card_hit":
				wave = impact(time, 0.001, 1280.0, noise) * 0.37 + impact(time, 0.037, 1030.0, noise) * 0.20
			"latch", "mode":
				wave = impact(time, 0.008, 940.0, noise) * 0.46
			"empty":
				wave = impact(time, 0.007, 360.0, noise) * 0.36
			"close":
				wave = impact(time, 0.003, 420.0, noise) * 0.78 + impact(time, 0.031, 510.0, noise) * 0.46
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



func impact(time: float, onset: float, frequency: float, noise: float) -> float:
	var t := time - onset
	if t < 0.0:
		return 0.0
	return (noise * 0.84 + sin(TAU * t * frequency) * 0.43) * minf(t * 2100.0, 1.0) * exp(-t * 89.0)
