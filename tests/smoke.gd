extends SceneTree

var game: Node
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	expect(game.screen == "main", "launches at the main menu")
	var room := AudioServer.get_bus_index(&"Station")
	expect(room > 0 and AudioServer.get_bus_send(room) == &"Master", "room feeds the limiter")
	expect(AudioServer.get_bus_effect(room, 0) is AudioEffectDelay and AudioServer.get_bus_effect(room, 1) is AudioEffectReverb,
		"early reflections and a diffuse tail")
	var audio: Node = game.audio
	expect(audio.music.bus == &"Station" and audio.foley.bus == &"Station" and audio.ambience.bus == &"Station", "shared room")
	expect(audio.score_target == 1.0 and audio.music.stream.loop and absf(audio.music.stream.get_length()-48.0) < 0.05,
		"title screen uses the looped score")
	var corridor: float = audio.reflections.wet
	audio.update_room(-16.0, 1.0)
	expect(audio.reflections.wet > corridor, "the junction has more reverberation")
	audio.update_room(3.0, 1.0)
	expect(is_equal_approx(audio.reflections.wet, corridor), "return to corridor acoustics")
	var clicks := []
	game.interface.menu_press.connect(func(action: String) -> void: clicks.append(action))
	expect(game.round_scripts.is_empty() and game.loading.is_empty(), "round assets deferred until deployment")
	var limiter := AudioServer.get_bus_effect(0, 0) as AudioEffectHardLimiter
	expect(limiter != null and limiter.pre_gain_db == 5.0 and limiter.ceiling_db == -1.0, "master gain and ceiling")
	game.audio.set_level(0.0)
	expect(AudioServer.is_bus_mute(0), "the louder mix still mutes fully")
	game.audio.set_level(0.8)
	expect(not AudioServer.is_bus_mute(0), "unmute master bus")
	game.audio.set_level(game.prefs.volume)
	press("SETTINGS")
	expect(game.screen == "settings", "settings menu opens")
	press("BACK")
	press("PLAY")
	press("MOBILE MODE")
	expect(game.screen == "lobby", "mobile platform opens the mode lobby")
	press("BASIC SURVIVAL 100")
	expect(clicks == ["settings", "back", "platform", "mobile", "launch"], "menu switch feedback once per press")
	expect(audio.score_target == 0.0, "countdown fades the score")
	expect(game.screen == "countdown" and game.interface.count.text == "10", "deploy starts at ten seconds")
	await create_timer(0.25).timeout
	expect(game.screen == "countdown", "deployment requires the countdown")
	press("CANCEL")
	expect(audio.score_target == 1.0, "cancelling restores title music")
	expect(game.screen == "lobby" and game.player == null, "cancel returns to the lobby")
	press("BASIC SURVIVAL 100")
	game.countdown_end = Time.get_ticks_msec()
	await process_frame
	await process_frame
	expect(game.screen == "game" and game.player.mobile_mode, "mobile loads the shared first-person scene")
	expect(audio.score_target == 0.0, "music stays off during play")
	expect(game.round_scripts.size() == 2 and game.loading.is_empty(), "the round resources finished loading")
	expect(game.round_state.living.size() == 1, "one gremlin spawns in mobile mode")
	var first_gremlin: Node3D = game.round_state.living[0]
	expect(first_gremlin.global_position.distance_to(game.player.global_position) > 12.0, "the opening spawn is distant")
	expect(first_gremlin.duct == game.station.ducts.front() and not first_gremlin.exposed(), "the gremlin starts hidden in the overhead duct")
	expect(first_gremlin.observer == game.player and first_gremlin.legs.size() == 2, "the deployed gremlin uses the articulated model and watches the player")
	var player: Node = game.player
	var spawn: Vector3 = player.global_position
	var movement: Control = game.interface.move_stick
	var look: Control = game.interface.look_stick
	tap(1, movement.get_global_rect().get_center() + Vector2(0, -60), true)
	var look_center := look.get_global_rect().get_center()
	tap(2, look_center, true)
	drag(2, look_center + Vector2(60, 0))
	var shoot: Button = game.interface.touch_buttons[2]
	tap(3, shoot.get_global_rect().get_center(), true)
	tap(3, shoot.get_global_rect().get_center(), false)
	await create_timer(0.55).timeout
	expect(movement.value.y < -0.5 and look.value.x > 0.5, "both touch sticks track separate fingers")
	expect(player.global_position.distance_to(spawn) > 0.75 and absf(player.heading) > 0.3, "the sticks move and turn the player")
	expect(player.equipment.remaining == 29, "a third finger can shoot while both sticks are held")
	tap(1, movement.get_global_rect().get_center(), false)
	tap(2, look.get_global_rect().get_center(), false)
	await process_frame
	expect(movement.value == Vector2.ZERO and look.value == Vector2.ZERO, "released sticks reset")
	tap(2, look_center, true)
	tap(2, look_center, false)
	tap(2, look_center, true)
	tap(2, look_center, false)
	await process_frame
	await process_frame
	expect(player.equipment.aiming, "a right-stick double tap toggles aim")
	var reload_button: Button = game.interface.touch_buttons[1]
	tap(4, reload_button.get_global_rect().get_center(), true)
	tap(4, reload_button.get_global_rect().get_center(), false)
	await process_frame
	expect(player.equipment.reloading, "the touch reload button starts a card swap")
	game.handle_command("pause")
	expect(not first_gremlin.is_physics_processing(), "pause freezes the gremlin hunt")
	press("MAIN MENU")
	expect(game.round_state == null, "leaving a session removes its gremlins")
	press("PLAY")
	press("DESKTOP MODE")
	press("BASIC SURVIVAL 100")
	game.countdown_end = Time.get_ticks_msec()
	await process_frame
	await process_frame
	player = game.player
	expect(game.screen == "game" and not player.mobile_mode, "desktop loads the shared first-person scene")
	expect(game.round_state.living.size() == 1, "the gremlins also spawn on desktop")
	var before: Vector3 = player.global_position
	Input.action_press("move_forward")
	await create_timer(0.6).timeout
	Input.action_release("move_forward")
	expect(player.global_position.z < before.z - 0.9 and player.is_on_floor(), "desktop movement follows the 3D floor")
	var equipment: Node3D = player.equipment
	equipment.set_aim(true)
	await create_timer(0.78).timeout
	expect(equipment.aiming and is_instance_valid(equipment.focus_target), "aim tracks a moving subject")
	var gremlin: Node3D = game.round_state.living[0]
	expect(gremlin.focus.global_position.y < 1.10 and gremlin.exposed(), "the gremlin lands well below eye height")
	var gremlin_spawn: Vector3 = gremlin.global_position
	gremlin.set_physics_process(false)
	gremlin.call_delay = 0.0
	var planted: Vector3 = gremlin.legs[0].plant
	var planted_frames := 0
	for index in range(43):
		gremlin._physics_process(1.0 / 60.0)
		if gremlin.legs[0].plant.is_equal_approx(planted) and gremlin.legs[0].progress == 1.0:
			planted_frames += 1
		planted = gremlin.legs[0].plant
	expect(gremlin.global_position.distance_to(gremlin_spawn) > 0.30, "a gremlin pursues the player")
	expect(planted_frames > 4 and planted_frames < 43, "the gremlin plants a foot before swinging it to the next step")
	expect(is_instance_valid(gremlin.voice.stream), "a nearby gremlin schedules a creature vocalization")
	expect(gremlin.head.get_child_count() > 0 and get_nodes_in_group("photo_focus_targets").size() == 2,
		"gremlins are autofocus subjects")
	equipment.set_shutter(true)
	equipment.update_pose(0.40, 0, Vector2.ZERO, player.camera)
	equipment.update_pose(0.40, 0, Vector2.ZERO, player.camera)
	expect(equipment.remaining == 29, "semi-auto captures only once while held")
	equipment.set_shutter(false)
	equipment.set_shutter(true)
	equipment.update_pose(0.20, 0, Vector2.ZERO, player.camera)
	expect(game.interface.reticle.snap > 0.0 and is_equal_approx(game.interface.reticle.snap, equipment.prop.lcd.get_shader_parameter("snap")), "hip and LCD brackets animate together")
	expect(equipment.prop.lcd_write.visible, "the rear display shows a capture being written")
	var full_output: float = equipment.photo_flash.light_energy
	equipment.set_shutter(false)
	equipment.update_pose(0.20, 0, Vector2.ZERO, player.camera)
	expect(game.interface.reticle.snap == 0.0 and equipment.prop.lcd.get_shader_parameter("snap") == 0.0, "brackets settle before the next exposure")
	equipment.toggle_drive()
	equipment.set_shutter(true)
	var cues := []
	equipment.sound.connect(func(cue: String) -> void: cues.append(cue))
	var exposures := []
	equipment.exposed.connect(func(_eye, _lens, _subject) -> void: exposures.append(true))
	var peaks := 0
	var dark_frames := 0
	var rising_edge := true
	for index in range(60):
		equipment.update_pose(1.0 / 60.0, 0, Vector2.ZERO, player.camera)
		if equipment.photo_flash.light_energy >= full_output - 1.0 and rising_edge:
			peaks += 1
			rising_edge = false
		if not equipment.photo_flash.visible and not equipment.flash_spill.visible:
			dark_frames += 1
			rising_edge = true
	expect(28 - equipment.remaining in [10, 11], "automatic capture targets ten exposures per second")
	expect(peaks == 28 - equipment.remaining, "one automatic light pulse for every exposure")
	expect(cues.count("shutter_burst") == peaks and exposures.size() == peaks, "shutter sounds, exposures and flashes stay together")
	expect(dark_frames >= 27, "automatic flash lights turn off between bright pulses")
	expect(equipment.prop.recoil > 0.0, "the burst moves the camera on its recoil spring")
	for index in range(184):
		equipment.update_pose(1.0 / 60.0, 0, Vector2.ZERO, player.camera)
	expect(equipment.remaining == 0, "full-auto stops after the thirtieth exposure")
	expect(equipment.prop.lcd_capacity.text == "SD 00/30", "the rear LCD shows an empty card")
	expect(equipment.prop.lcd_warning.visible and equipment.prop.lcd_warning.text == "SD CARD FULL", "the rear LCD shows the full-card dialog")
	equipment.set_shutter(false)
	var left_grip: Transform3D = equipment.prop.left_hand.transform
	var right_grip: Transform3D = equipment.prop.right_hand.transform
	var resting_tip: Vector3 = equipment.prop.left_hand.to_local(equipment.prop.fingertip("index", 0.024))
	expect(left_grip.basis.determinant() > 0.99, "the left hand starts with a proper rotation and positive scale")
	equipment.start_reload()
	equipment.update_pose(equipment.RELOAD_LENGTH * 0.305, 0, Vector2.ZERO, player.camera)
	expect(equipment.remaining == 0 and equipment.prop.card.visible, "reload shows the ejected blue card before refilling")
	var labels := equipment.prop.card.find_children("*SD fascia*", "MeshInstance3D", true, false) as Array
	expect(labels.size() == 1 and labels[0].material_override.albedo_texture == equipment.prop.SD_FRONT, "the SD card uses the supplied label")
	var pinch: Vector3 = equipment.prop.fingertip("index", 0.024).lerp(equipment.prop.fingertip("thumb", 0.021), 0.5)
	var edge: Vector3 = equipment.prop.card.to_global(Vector3(-0.032, -0.007, 0.0))
	expect(pinch.distance_to(edge) < 0.012, "the hand follows the card edge during removal")
	expect(equipment.prop.card.position.x < -0.20 and equipment.prop.card_door.rotation.y > 1.0, "the door and card open on the left")
	equipment.update_pose(equipment.RELOAD_LENGTH * 0.12, 0, Vector2.ZERO, player.camera)
	expect(equipment.dropped_cards.size() == 1, "the old card is released into the world once")
	await create_timer(0.74).timeout
	if not equipment.dropped_cards.is_empty():
		expect(equipment.dropped_cards[0].global_position.y < 0.30, "the spent card falls onto the floor")
	equipment.update_pose(equipment.RELOAD_LENGTH * (0.65 - equipment.reload_phase), 0, Vector2.ZERO, player.camera)
	var fresh: Vector3 = equipment.prop.card.to_global(Vector3(-0.032, -0.007, 0.0))
	var normal: Vector3 = equipment.prop.card.global_basis.z
	expect(equipment.prop.fingertip("index", 0.024).distance_to(fresh - normal * 0.011) < 0.009, "index supports the fresh card")
	expect(equipment.prop.fingertip("thumb", 0.021).distance_to(fresh + normal * 0.012) < 0.009, "thumb rests on the label side")
	equipment.update_pose(2.0, 0, Vector2.ZERO, player.camera)
	expect(not equipment.reloading and equipment.remaining == 30, "the completed swap refills the card")
	expect(equipment.prop.lcd_capacity.text == "SD 30/30", "the LCD updates after the swap")
	expect(not equipment.prop.lcd_warning.visible, "the full-card message clears after the swap")
	expect(equipment.prop.left_hand.transform.is_equal_approx(left_grip), "the first reload restores the left grip")
	expect(equipment.prop.right_hand.transform.is_equal_approx(right_grip), "the right wrist holds the camera through the swap")
	for attempt in range(2):
		equipment.set_shutter(true)
		equipment.update_pose(0.40, 0, Vector2.ZERO, player.camera)
		equipment.set_shutter(false)
		equipment.start_reload()
		for frame_index in range(170):
			equipment.update_pose(1.0 / 60.0, 0, Vector2.ZERO, player.camera)
			if equipment.prop.left_hand.basis.determinant() < 0.99 or not equipment.prop.left_arm.elbow.is_finite():
				expect(false, "the left wrist and elbow stay stable throughout a subsequent reload")
				break
		expect(not equipment.reloading and equipment.remaining == 30, "a subsequent reload refills the card")
		expect(equipment.prop.left_hand.transform.is_equal_approx(left_grip), "subsequent reloads restore the same left grip")
		var tip: Vector3 = equipment.prop.left_hand.to_local(equipment.prop.fingertip("index", 0.024))
		expect(tip.distance_to(resting_tip) < 0.0001, "finger articulation returns to the same support grip")
	equipment.set_shutter(true)
	var previous := false
	for _i in range(12):
		equipment.update_pose(0.17, 0, Vector2.ZERO, player.camera)
		var lit: bool = equipment.photo_flash.visible or equipment.flash_spill.visible
		expect(lit != previous, "a stalled renderer still gets a dark frame between pulses")
		previous = lit
	equipment.set_shutter(false)
	game.handle_command("pause")
	expect(game.screen == "pause" and not player.controls_active, "pause releases gameplay input")
	press("RESUME")
	expect(player.controls_active, "resume restores gameplay input")
	if failures == 0:
		print("Gremlin Slayer smoke test passed")
	quit(1 if failures else 0)


func press(words: String) -> void:
	for child in game.interface.column.get_children():
		if child is Button and child.text == words:
			child.button_down.emit()
			child.pressed.emit()
			return
	expect(false, "button exists: " + words)


func tap(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)


func drag(index: int, position: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	Input.parse_input_event(event)


func expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
