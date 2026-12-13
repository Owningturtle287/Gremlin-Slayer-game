extends SceneTree

const Profile = preload("res://game/flash_profile.gd")
const Gremlin = preload("res://game/gremlin.gd")
const DT := 1.0 / 60.0
var failures := 0
var game: Node
var session: Node
var rig: Node
var eye: Transform3D


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func test_profile() -> void:
	for offset: Vector2 in [Vector2.ZERO, Vector2(0.076, 0.0), Vector2(0.0, -0.076)]:
		check(Profile.power(offset) == 100.0, "plus must be full power")
	check(is_equal_approx(Profile.power(Vector2(Profile.RING, 0)), 75.0), "ring boundary")
	check(Profile.power(Vector2(0.04, 0.04)) < 100, "inside the ring, off the cross")
	check(Profile.power(Vector2(1, 1)) == 1.0 and Profile.power(Vector2(0, -1)) == 1.0, "all edges are 1%")
	check(Profile.power(Vector2(-1.001, 0)) == 0.0, "no damage beyond square")
	for angle in 64:
		var ray := Vector2.from_angle(TAU * angle / 64.0)
		var last := 100.0
		for i in 142:
			var p := ray * i * 0.01
			var power := Profile.power(p)
			check(power <= last + 0.0001, "power decreases away from the plus")
			last = power
			if p.length() > Profile.RING and maxf(absf(p.x), absf(p.y)) < 1.0:
				check(power >= 1.0 and power <= 74.0, "outer falloff within range")
			elif p.length() > Profile.PLUS and p.length() < Profile.RING:
				check(power >= 75.0 and power <= 99.0, "inner falloff within range")
	for aimed in [false, true]:
		var fov := 44.0 if aimed else 66.0
		var shift := Vector2(0.009, -0.013)
		var projection := Profile.new(Transform3D.IDENTITY, fov, aimed, shift)
		var scale := 2.0 * tan(deg_to_rad(fov) * 0.5)
		var half_width := Profile.LCD_HALF if aimed else Profile.HIP_HALF
		var expected := Vector2(0.55, -0.13)
		var screen := (expected * half_width + (Vector2.ZERO if aimed else shift)) * scale
		var pt := Vector3(screen.x, -screen.y, -1.0) * 4.0
		projection.segment(null, pt, pt, Profile.HEAD)
		check(projection.targets.size() == 1 and is_equal_approx(projection.targets[0].damage,
			Profile.power(expected) * 1.5), "projection uses visible offset and multiplier")
		projection.segment(null, -pt, -pt, Profile.TORSO)
		check(projection.targets.size() == 1, "ignore behind-camera hits")
	# Near and far endpoints at different depths require perspective correction.
	var line := Profile.new(Transform3D.IDENTITY, 64.0, true, Vector2.ZERO)
	line.segment(null, Vector3(-1, 0, -2), Vector3(1, 0, -6), Profile.LIMB)
	check(line.targets.size() == 1 and line.targets[0].point.is_equal_approx(Vector3(0, 0, -4)),
		"hit point under the cross follows perspective")


func test_sway() -> void:
	var energy := [0.0, 0.0]
	for index in 2:
		rig.prop.motion = 1.0
		rig.set_aim(index == 1)
		rig.prop.breath_clock = 0.0
		for frame in 180:
			rig.update_pose(DT, 0.0, Vector2.ZERO, game.player.camera)
			if frame > 45:
				energy[index] += rig.prop.optical_sway.length_squared()
		var axis: Vector3 = eye.basis.inverse() * (-rig.sensor.global_basis.z)
		var offset := Vector2(axis.x, -axis.y) / (-axis.z * 2.0 * tan(deg_to_rad(game.player.camera.fov) * 0.5))
		check(offset.is_equal_approx(rig.sight_shift), "sensor, HUD and light axis agree")
		check(rig.photo_flash.global_transform.is_equal_approx(rig.sensor.global_transform), "flash follows sensor")
	check(energy[0] > energy[1] * 5.0 and energy[1] > 0.0, "aim steadies breathing sway")
	rig.prop.motion = 0.0
	rig.set_aim(false)
	for frame in 80:
		rig.update_pose(DT, 0.0, Vector2.ZERO, game.player.camera)
	var sight: Control = game.interface.reticle
	var screen := sight.get_viewport().get_visible_rect().size
	check(rig.sight_shift.is_equal_approx(Vector2(0, 0.06)), "reduced motion keeps the lowered hip mark steady")
	check(is_equal_approx(sight.extent * 2, screen.y * 0.17), "hip brackets at half size")
	check(sight.global_position.is_equal_approx(screen * Vector2(0.5, 0.56)), "lower hip sight")
	check(is_equal_approx(rig.prop.lcd.get_shader_parameter("half_extent"), 0.27), "LCD size stays unchanged")
	var world_point: Vector3 = rig.sensor.global_position - 5.0 * rig.sensor.global_basis.z
	var projected: Vector2 = game.player.camera.unproject_position(world_point)
	check(sight.global_position.distance_to(projected) < 0.01, "visible plus and exposure coincide")


func hit_series(region: String, expected: float, count: int, aimed: bool) -> void:
	if session.living.is_empty():
		session.spawn(session.OPENING)
	var enemy: Gremlin = session.living[0]
	enemy.set_physics_process(false)
	var point := enemy.focus.global_position
	if region == "chest":
		point = enemy.chest.to_global(Vector3(0, 0.19, 0.07))
	elif region == "leg":
		point = enemy.legs[0].shin.global_position
	rig.aiming = aimed
	var previous: int = session.kills
	var axis := eye.looking_at(point)
	var hip_angle := atan(Profile.HIP_DROP * 2.0 * tan(deg_to_rad(game.player.camera.fov) * 0.5))
	var hip_view := axis.rotated_local(Vector3.RIGHT, hip_angle)
	for n in count:
		# Deliberately offset the player view while using the LCD.
		session.frame_shot(eye if aimed else hip_view, axis, enemy.focus)
		session._physics_process(DT)
		check(is_equal_approx(enemy.health, 300.0 - (n + 1) * expected),
			"%s shot %d left %.3f" % [region, n + 1, enemy.health])
		if n < count - 1:
			check(session.kills == previous and enemy.state != Gremlin.State.FALL, "no premature kills")
			check(enemy.effects.visible and not enemy.effects.burn, "smoke before ignition")
	check(session.kills == previous + 1 and session.dying.has(enemy), "exact lethal count for " + region)
	check(enemy.effects.burn != null and not enemy.focus.is_in_group("photo_focus_targets"), "ignite and detach")
	check(not enemy.receive_flash(150, point), "cannot score a second kill on a falling subject")
	enemy._physics_process(DT)
	check(enemy.effects.multimesh.visible_instance_count > 12, "ignition emits multiple layers")
	for n in 111:
		enemy._physics_process(DT)
	check(not enemy.model.visible and enemy.effects.visible, "ash outlasts the body")
	for n in 48:
		enemy._physics_process(DT)
	session._physics_process(DT)
	check(not session.dying.has(enemy) and enemy.is_queued_for_deletion(), "despawn after ash")
	print(region, " / ", count, " x ", expected)


func run() -> void:
	test_profile()
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.platform = "desktop"
	game.deploy()
	await physics_frame
	session = game.round_state
	rig = game.player.equipment
	eye = game.player.camera.global_transform
	test_sway()
	hit_series("chest", 100.0, 3, false)
	hit_series("head", 150.0, 2, true)
	hit_series("leg", 50.0, 6, false)
	session.spawn(session.OPENING)
	var victim: Gremlin = session.living[0]
	var aim := eye.looking_at(victim.focus.global_position)
	rig.sight_shift = Vector2(0.0, -Profile.HIP_HALF * 0.6)
	session.frame_shot(aim, aim, victim.focus)
	# Simulate a moving target between exposure and physics resolution.
	victim.position.x += 0.6
	session._physics_process(DT)
	var expected := 300.0 - Profile.power(Vector2(0, 0.6)) * 1.5
	check(is_equal_approx(victim.health, expected), "partial exposure is frozen, autofocus grants no advantage")
	var clock: float = victim.effects.clock
	game.change_screen("pause")
	for i in 4:
		await physics_frame
	check(clock == victim.effects.clock, "pause freezes particle age")
	game.resume()
	var bank = Gremlin.VOICES
	var calls: Array = bank.CACKLES + bank.TAUNTS + bank.LEAPS + bank.SWIPES
	check(calls.size() == 13 and calls.size() == bank.KEYS.size(), "voice bank and jaw timing count")
	for clip: AudioStream in calls:
		check(absf(bank.KEYS[clip].length() * 0.04 - clip.get_length()) < 0.22, "voice timing")
	for family in [bank.CACKLES, bank.TAUNTS, bank.LEAPS, bank.SWIPES]:
		var previous: AudioStream
		for i in 12:
			victim.play_voice(family, family == bank.LEAPS or family == bank.SWIPES)
			var current := victim.voice.stream
			check(current in family and previous != current, "rotate calls within the correct family")
			check(victim.voice.pitch_scale > 0.9 and victim.voice.pitch_scale <= 1.0, "keep the low voice register")
			check(victim.mouth_track == bank.KEYS[current], "synchronize the selected clip")
			previous = current
	for path in ["cinders", "char", "hand_skin", "lcd", "viewmodel_sleeve"]:
		var shader: Shader = load("res://game/" + path + ".gdshader")
		check(shader.get_shader_uniform_list().size() > 0, "shader uniforms for " + path)
	if failures == 0:
		print("Flash profile, sway and finishing effects passed")
	quit(1 if failures else 0)
