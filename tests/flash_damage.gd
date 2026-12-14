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
	check(is_equal_approx(sight.extent * 2, screen.y * 0.096), "compact hip brackets")
	check(sight.global_position.is_equal_approx(screen * Vector2(0.5, 0.56)), "lower hip sight")
	check(is_equal_approx(rig.prop.lcd.get_shader_parameter("half_extent"), 0.23), "compact LCD sight")
	var world_point: Vector3 = rig.sensor.global_position - 5.0 * rig.sensor.global_basis.z
	var projected: Vector2 = game.player.camera.unproject_position(world_point)
	check(sight.global_position.distance_to(projected) < 0.01, "visible plus and exposure coincide")


func test_lcd_scaling() -> void:
	var original: int = rig.feed_mode
	rig.configure_feed(rig.Feed.HD)
	for i in 120:
		rig.update_budget(1.0 / 30)
	check(rig.sensor_view.scaling_3d_scale == 1.0, "HD stays at native resolution")
	rig.configure_feed(rig.Feed.ECONOMY)
	check(rig.sensor_view.scaling_3d_scale == 0.5, "economy uses quarter pixel count")
	rig.configure_feed(rig.Feed.AUTO)
	rig.photo_pending = true
	for i in 90:
		rig.update_budget(1.0 / 30)
	check(rig.feed_step == 0, "do not change scale during readback")
	rig.photo_pending = false
	for i in 90:
		rig.update_budget(1.0 / 30)
	check(rig.sensor_view.scaling_3d_scale == 0.5, "persistent slow frames lower LCD cost")
	for i in 760:
		rig.update_budget(1.0 / 60)
	check(rig.sensor_view.scaling_3d_scale == 1.0, "recover full detail after sustained fast frames")
	rig.configure_feed(original)


func test_display() -> void:
	var camera: Camera3D = game.player.camera
	var original_fov := camera.fov
	var original_quality: int = rig.quality
	var original_preview: bool = rig.render_preview
	rig.quality = 1
	rig.render_preview = true
	rig.set_aim(true)
	camera.fov = 52.0
	for rate in [120.0, 30.0, 60.0]:
		for frame in int(rate * 4.0):
			# Simulate the renderer consuming each UPDATE_ONCE request.
			rig.sensor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			rig.update_pose(1.0 / rate, 0.0, Vector2.ZERO, camera)
			check(rig.sensor_view.render_target_update_mode == SubViewport.UPDATE_ONCE, "raise requests every frame")
			check(rig.photo_flash.global_transform.is_equal_approx(rig.sensor.global_transform), "current lens drives flash")
		var expected := Vector2i(1280, 800)
		check(rig.sensor_view.size == expected, "raised HD display at %s Hz" % rate)
	var center: Vector3 = rig.prop.PANEL_CENTER
	var edge: Vector3 = Vector3.UP * rig.prop.PANEL_SIZE.y * 0.5
	var upper := camera.unproject_position(rig.prop.frame.to_global(center + edge))
	var lower := camera.unproject_position(rig.prop.frame.to_global(center - edge))
	var viewport := camera.get_viewport().get_visible_rect().size
	check(((upper + lower) * 0.5).distance_to(viewport * 0.5) < 0.1, "raised LCD centered")
	check(absf((lower.y - upper.y) / viewport.y - 0.46) < 0.01, "raised LCD fills 46% of the view height")
	# Project a 50 cm vertical segment into both views. Convert sensor
	# coordinates back into display pixels using the actual panel height.
	for distance in [4.0, 8.0, 14.0]:
		var point := camera.to_global(Vector3(0.0, 0.0, -distance))
		var other := point + camera.global_basis.y * 0.5
		var outer := camera.unproject_position(point).y - camera.unproject_position(other).y
		var inside: float = rig.sensor.unproject_position(point).y - rig.sensor.unproject_position(other).y
		var displayed: float = inside * (lower.y - upper.y) / rig.sensor_view.size.y
		check(absf(displayed / outer - 1.0) < 0.04, "raised subject scale at %s m" % distance)
	rig.set_aim(false)
	camera.fov = original_fov
	for rate in [30.0, 60.0, 120.0]:
		for preset in 3:
			rig.quality = preset
			for frame in int(rate * 1.5):
				rig.sensor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
				rig.update_pose(1.0/rate, 0.4, Vector2(0.04, 0.0), camera)
				check(rig.sensor_view.size == Vector2i(1280, 800), "HD at hip, including after sustained load")
				check(rig.sensor_view.render_target_update_mode == SubViewport.UPDATE_ONCE, "hip refreshes every frame")
				check(not rig.photo_pending, "live preview never queues a photo")
	rig.sensor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	rig.reloading = true
	rig.update_sensor()
	check(rig.sensor_view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "card change hides the live feed")
	rig.reloading = false
	rig.quality = original_quality
	rig.render_preview = original_preview
	rig.update_pose(DT, 0.0, Vector2.ZERO, camera)


func test_voices(victim: Gremlin) -> void:
	check(victim.voice.get_parent() == victim.head and victim.voice.bus == &"Station" and victim.claws.bus == &"Station",
		"mouth and contact sounds share the station reflections")
	var original := victim.position
	# From behind the corridor wall, then out in the open.
	victim.position = Vector3(7.0, 0.0, 1.0)
	victim.update_acoustics(0.15)
	var muffled := victim.voice.volume_db
	check(victim.occlusion == 1.0 and victim.voice.attenuation_filter_cutoff_hz < 2000, "wall muffles speech")
	victim.position = game.player.global_position + Vector3.FORWARD * 2.5
	victim.update_acoustics(0.15)
	check(victim.occlusion == 0.0 and victim.voice.volume_db > muffled and victim.voice.attenuation_filter_cutoff_hz >= 11000,
		"clear line restores presence")
	victim.position = original
	var bank = Gremlin.VOICES
	var calls: Array = bank.CACKLES + bank.TAUNTS + bank.LEAPS + bank.SWIPES + bank.SCREECHES + bank.DEATH_CRIES + bank.CHATTER
	check(calls.size() == 25 and calls.size() == bank.KEYS.size(), "voice bank and jaw timing count")
	for clip: AudioStream in calls:
		check(absf(bank.KEYS[clip].length() * 0.04 - clip.get_length()) < 0.085, "voice timing without baked echoes")
	for family in [bank.CACKLES, bank.TAUNTS, bank.LEAPS, bank.SWIPES, bank.CHATTER]:
		var previous: AudioStream
		for i in 12:
			victim.play_voice(family, family == bank.LEAPS or family == bank.SWIPES)
			var current := victim.voice.stream
			check(current in family and previous != current, "rotate calls within the correct family")
			check(victim.voice.pitch_scale > 0.9 and victim.voice.pitch_scale <= 1.0, "keep individual pitch near the authored register")
			check(victim.mouth_track == bank.KEYS[current], "synchronize the selected clip")
			previous = current


func landed_target() -> Gremlin:
	session.until_spawn = 100.0
	if session.living.is_empty():
		for frame in 205:
			session._physics_process(DT)
		session.spawn(game.station.ducts.front())
	var enemy: Gremlin = session.living[0]
	enemy.set_physics_process(false)
	for frame in 82:
		if enemy.state == Gremlin.State.HUNT:
			break
		session._physics_process(DT)
		enemy._physics_process(DT)
	check(enemy.state == Gremlin.State.HUNT, "land before testing region damage")
	return enemy


func hit_series(region: String, expected: float, count: int, aimed: bool) -> void:
	var enemy := landed_target()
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
			check(enemy.voice.stream in Gremlin.VOICES.SCREECHES, "nonlethal hit triggers a screech")
			check(enemy.mouth_track == Gremlin.VOICES.KEYS[enemy.voice.stream], "screech jaw track")
			check(enemy.effects.visible and not enemy.effects.burn, "smoke before ignition")
	check(session.kills == previous + 1 and session.dying.has(enemy), "exact lethal count for " + region)
	check(enemy.effects.burn != null and not enemy.focus.is_in_group("photo_focus_targets"), "ignite and detach")
	check(enemy.voice.stream in Gremlin.VOICES.DEATH_CRIES and enemy.claws.stream == Gremlin.IGNITION,
		"lethal exposure interrupts the screech with a death cry and ignition")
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
	test_lcd_scaling()
	test_display()
	hit_series("chest", 100.0, 3, false)
	hit_series("head", 150.0, 2, true)
	hit_series("leg", 50.0, 6, false)
	var victim := landed_target()
	test_voices(victim)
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
	var first_cry := victim.voice.stream
	victim.receive_flash(1.0, victim.focus.global_position)
	victim.play_voice(Gremlin.VOICES.LEAPS, true)
	check(first_cry in Gremlin.VOICES.SCREECHES and victim.voice.stream == first_cry, "a burst lets a cry play")
	for tick in 90:
		victim._physics_process(DT)
	victim.receive_flash(1.0, victim.focus.global_position)
	check(victim.voice.stream != first_cry and victim.voice.stream in Gremlin.VOICES.SCREECHES, "rotate screeches")
	for path in ["cinders", "char", "hand_skin", "lcd", "viewmodel_sleeve"]:
		var shader: Shader = load("res://game/" + path + ".gdshader")
		check(shader.get_shader_uniform_list().size() > 0, "shader uniforms for " + path)
	if failures == 0:
		print("Flash profile, sway and finishing effects passed")
	quit(1 if failures else 0)
