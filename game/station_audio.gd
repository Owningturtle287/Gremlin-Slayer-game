extends Node

const RATE := 22050
const STEPS := [
	preload("res://art/audio/concrete_01.ogg"), preload("res://art/audio/concrete_04.ogg"),
	preload("res://art/audio/concrete_02.ogg"), preload("res://art/audio/concrete_05.ogg"),
	preload("res://art/audio/concrete_03.ogg"),
]
const BURST_SHUTTERS := [
	preload("res://art/audio/shutter_burst_01.wav"),
	preload("res://art/audio/shutter_burst_02.wav"),
	preload("res://art/audio/shutter_burst_03.wav"),
]
const SINGLE_SHUTTER = preload("res://art/audio/shutter_single.wav")

var ambience: AudioStreamPlayer
var foley: AudioStreamPlayer
var voices: AudioStreamPlaybackPolyphonic
var camera_cues := {}
var step_index := 0
var shutter_index := 0
var loudness := 0.8


func _ready() -> void:
	ambience = AudioStreamPlayer.new()
	# Stream playback also routes browser audio through the master limiter.
	ambience.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	foley = AudioStreamPlayer.new()
	var mixer := AudioStreamPolyphonic.new()
	mixer.polyphony = 12
	foley.stream = mixer
	foley.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(ambience)
	add_child(foley)
	ambience.stream = make_sound("room", 2.0, 17)
	for cue in [["empty", 0.087], ["mode", 0.080], ["focus_lock", 0.094],
		["latch", 0.089], ["eject", 0.145], ["insert", 0.164], ["close", 0.130], ["card_hit", 0.14], ["hurt", 0.33]]:
		camera_cues[cue[0]] = make_sound(cue[0], cue[1], 40 + camera_cues.size() * 13)
	set_level(loudness)
	if DisplayServer.get_name() != "headless":
		ambience.play()
		foley.play()
		voices = foley.get_stream_playback() as AudioStreamPlaybackPolyphonic


func _exit_tree() -> void:
	ambience.stop()
	foley.stop()


func set_level(level: float) -> void:
	loudness = level
	AudioServer.set_bus_mute(0, level <= 0.0)
	ambience.volume_db = linear_to_db(maxf(level * 0.43, 0.0001))


func play_cue(cue: String) -> void:
	if not voices or loudness <= 0.001:
		return
	match cue:
		"shutter":
			voices.play_stream(SINGLE_SHUTTER, 0.0, linear_to_db(loudness * 0.54))
		"shutter_burst":
			voices.play_stream(BURST_SHUTTERS[shutter_index], 0.0, linear_to_db(loudness * 0.45))
			shutter_index = (shutter_index + 1) % BURST_SHUTTERS.size()
		_:
			voices.play_stream(camera_cues[cue], 0.0, linear_to_db(loudness * 0.55))


func footstep(weight: float) -> void:
	if not voices or loudness <= 0.001:
		return
	var pitch := lerpf(0.92, 1.08, weight) + (step_index % 3 - 1) * 0.024
	var gain := loudness * lerpf(0.072, 0.27, weight)
	voices.play_stream(STEPS[step_index], 0.0, linear_to_db(gain), pitch)
	step_index = (step_index + 1) % STEPS.size()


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
			"hurt":
				# A short cloth scuff and body impact leave the snarl audible.
				var scuff := sin(PI * minf(time / 0.118, 1.0))
				var thump := maxf(0.0, time - 0.015)
				wave = noise * 0.46 * scuff * scuff
				wave += 0.49 * sin(TAU * (76.0 * thump + 0.27 * (1.0 - exp(-thump * 80.0)))) * exp(-thump * 23.0)
				wave += impact(time, 0.018, 163.0, noise) * 0.43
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
