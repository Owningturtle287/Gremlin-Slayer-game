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
	press("SETTINGS")
	expect(game.screen == "settings", "settings menu opens")
	press("BACK")
	press("PLAY")
	press("MOBILE MODE")
	expect(game.screen == "lobby", "mobile platform opens the mode lobby")
	press("BASIC SURVIVAL 100")
	expect(game.screen == "countdown" and game.interface.count.text == "10", "deploy starts at ten seconds")
	await create_timer(0.25).timeout
	expect(game.screen == "countdown", "deployment requires the countdown")
	press("CANCEL")
	expect(game.screen == "lobby" and game.player == null, "cancel returns to the lobby")
	press("BASIC SURVIVAL 100")
	game.countdown_end = Time.get_ticks_msec()
	await process_frame
	await process_frame
	expect(game.screen == "game" and game.player.mobile_mode, "mobile loads the shared first-person scene")
	var player: Node = game.player
	var spawn: Vector3 = player.global_position
	var movement: Control = game.interface.move_stick
	var look: Control = game.interface.look_stick
	tap(1, movement.get_global_rect().get_center() + Vector2(0, -60), true)
	tap(2, look.get_global_rect().get_center() + Vector2(60, 0), true)
	await create_timer(0.55).timeout
	expect(movement.value.y < -0.5 and look.value.x > 0.5, "both touch sticks track separate fingers")
	expect(player.global_position.distance_to(spawn) > 0.75 and absf(player.heading) > 0.3, "the sticks move and turn the player")
	tap(1, movement.get_global_rect().get_center(), false)
	tap(2, look.get_global_rect().get_center(), false)
	await process_frame
	expect(movement.value == Vector2.ZERO and look.value == Vector2.ZERO, "released sticks reset")
	game.on_volume(1)
	expect(not player.flashlight.enabled, "volume-up invokes flashlight action during mobile play")
	game.on_volume(-1)
	expect(player.flashlight.inspection < 1.0, "volume-down invokes equipment inspection")
	game.handle_command("pause")
	press("MAIN MENU")
	press("PLAY")
	press("DESKTOP MODE")
	press("BASIC SURVIVAL 100")
	game.countdown_end = Time.get_ticks_msec()
	await process_frame
	await process_frame
	player = game.player
	expect(game.screen == "game" and not player.mobile_mode, "desktop loads the shared first-person scene")
	var before: Vector3 = player.global_position
	Input.action_press("move_forward")
	await create_timer(0.6).timeout
	Input.action_release("move_forward")
	expect(player.global_position.z < before.z - 0.9 and player.is_on_floor(), "desktop movement follows the 3D floor")
	game.handle_command("focus")
	expect(player.flashlight.focus, "desktop flashlight focus changes")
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
			child.pressed.emit()
			return
	expect(false, "button exists: " + words)


func tap(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)


func expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
