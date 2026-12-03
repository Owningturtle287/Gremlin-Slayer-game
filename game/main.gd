extends Node

const STATION = preload("res://game/station.gd")
const PLAYER = preload("res://game/player.gd")
const INTERFACE = preload("res://game/interface.gd")
const STATION_AUDIO = preload("res://game/station_audio.gd")
const DEPLOY_SECONDS := 10.0
const PREFERENCES := "user://gremlin-slayer.cfg"

var station: Node3D
var player: CharacterBody3D
var preview: Camera3D
var interface: CanvasLayer
var audio: Node
var android_keys: Object
var screen := "main"
var platform := ""
var settings_return := "main"
var countdown_end := 0
var preview_time := 0.0
var is_android := false
var is_web := false
var native_mobile := false
var rotated := false
var prefs := {
	"resolution": 1,
	"window": 0,
	"quality": 1,
	"sensitivity": 1.0,
	"volume": 0.8,
	"motion": 1,
	"fps": 0,
}


func _ready() -> void:
	is_android = OS.has_feature("android")
	is_web = OS.has_feature("web")
	native_mobile = is_android or OS.has_feature("ios")
	if is_web and JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches", true):
		native_mobile = true
	if native_mobile:
		prefs.quality = 0
	load_preferences()
	configure_inputs()
	station = STATION.new()
	add_child(station)
	preview = Camera3D.new()
	preview.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	preview.fov = 59.0
	preview.far = 44.0
	add_child(preview)
	preview.make_current()
	interface = INTERFACE.new()
	add_child(interface)
	interface.command.connect(handle_command)
	interface.preference.connect(set_preference)
	audio = STATION_AUDIO.new()
	add_child(audio)
	apply_preferences()
	get_viewport().size_changed.connect(check_orientation)
	if Engine.has_singleton("GremlinVolumeKeys"):
		android_keys = Engine.get_singleton("GremlinVolumeKeys")
		android_keys.connect("volume_button_pressed", on_volume)
	check_orientation()
	change_screen("main")


func _process(delta: float) -> void:
	if screen == "countdown":
		var remaining := float(countdown_end - Time.get_ticks_msec()) / 1000.0
		interface.set_countdown(ceili(maxf(0.0, remaining)))
		interface.set_fade(1.0 - clampf(remaining / 0.42, 0.0, 1.0))
		if remaining <= 0.0:
			deploy()
	elif screen == "game" and is_instance_valid(player):
		player.move_stick = interface.move_stick.value
		player.look_stick = interface.look_stick.value
		interface.update_gameplay(player.heading, player.flashlight.enabled, player.flashlight.focus, prefs.fps == 1)
	if preview.current:
		preview_time += delta
		var offset := sin(preview_time * 0.19) * 0.09
		preview.position = Vector3(-2.85 + offset, 1.62 + offset * 0.24, 4.75)
		preview.look_at(Vector3(-2.6, 1.44, -11.5))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		match screen:
			"game": change_screen("pause")
			"pause": resume()
			"settings": change_screen(settings_return)
			"countdown": change_screen("lobby")
			"lobby": change_screen("platform")
			"platform": change_screen("main")
		get_viewport().set_input_as_handled()
	elif screen == "game" and platform == "desktop":
		if event.is_action_pressed("light"):
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event is InputEventMouseButton:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				return
			handle_command("light")
		elif event.is_action_pressed("inspect"):
			handle_command("inspect")
		elif event.is_action_pressed("focus"):
			handle_command("focus")


func handle_command(action: String) -> void:
	match action:
		"quit":
			if is_web:
				change_screen("exited")
			else:
				get_tree().quit()
		"settings":
			settings_return = screen
			change_screen("settings")
		"back":
			change_screen(settings_return)
		"mobile", "desktop":
			platform = action
			check_orientation()
			change_screen("lobby")
		"launch":
			countdown_end = Time.get_ticks_msec() + roundi(DEPLOY_SECONDS * 1000.0)
			change_screen("countdown")
		"resume":
			resume()
		"light", "inspect", "focus":
			if screen == "game" and is_instance_valid(player):
				match action:
					"light": player.flashlight.toggle()
					"inspect": player.flashlight.inspect()
					"focus": player.flashlight.toggle_focus()
		"main", "platform", "lobby", "pause":
			change_screen(action)


func change_screen(next: String) -> void:
	screen = next
	if is_instance_valid(player):
		player.set_active(false)
		if screen == "main":
			remove_child(player)
			player.queue_free()
			player = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	update_android_capture(false)
	if not is_instance_valid(player):
		preview.make_current()
	if screen != "countdown":
		interface.set_fade(0.0)
	interface.show_menu(screen, platform, prefs, native_mobile, is_web)


func deploy() -> void:
	player = PLAYER.new()
	player.position = STATION.SPAWN
	add_child(player)
	player.mobile_mode = platform == "mobile"
	player.step.connect(audio.footstep)
	player.flashlight.changed.connect(audio.click)
	apply_preferences()
	player.camera.make_current()
	if is_web and platform == "desktop":
		change_screen("pause")
	else:
		resume()
		interface.fade_in()


func resume() -> void:
	if not is_instance_valid(player) or rotated:
		return
	screen = "game"
	player.camera.make_current()
	player.set_active(true)
	if platform == "desktop":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interface.show_gameplay(platform == "mobile", is_android, prefs.fps == 1)
	update_android_capture(platform == "mobile")


func check_orientation() -> void:
	var dimensions := get_window().size
	if native_mobile and not is_web and dimensions.x > 0 and dimensions.y > 0:
		var safe := DisplayServer.get_display_safe_area()
		if safe.has_area():
			var pixels_to_ui := get_viewport().get_visible_rect().size / Vector2(dimensions)
			var start := Vector2(safe.position.max(Vector2i.ZERO)) * pixels_to_ui
			var end := Vector2((dimensions - safe.end).max(Vector2i.ZERO)) * pixels_to_ui
			interface.set_safe_area(start, end)
	rotated = native_mobile and dimensions.y > dimensions.x
	if rotated and screen == "game":
		change_screen("pause")
	elif rotated and screen == "countdown":
		change_screen("lobby")
	interface.set_portrait(rotated)


func on_volume(direction: int) -> void:
	if screen == "game" and platform == "mobile":
		handle_command("light" if direction > 0 else "inspect")


func update_android_capture(active: bool) -> void:
	if is_instance_valid(android_keys):
		android_keys.call("set_capture_enabled", active)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == "game":
		change_screen("pause")
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_instance_valid(interface):
		match screen:
			"game": change_screen("pause")
			"pause": resume()
			"lobby", "countdown": change_screen("platform")
			"settings": change_screen(settings_return)
			"platform": change_screen("main")


func set_preference(key: String, value: Variant) -> void:
	prefs[key] = value
	apply_preferences()
	var config := ConfigFile.new()
	for setting in prefs:
		config.set_value("game", setting, prefs[setting])
	config.save(PREFERENCES)
	if key == "window":
		interface.show_menu(screen, platform, prefs, native_mobile, is_web)


func load_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(PREFERENCES) != OK:
		return
	prefs.resolution = clampi(int(config.get_value("game", "resolution", prefs.resolution)), 0, INTERFACE.RESOLUTIONS.size() - 1)
	prefs.window = clampi(int(config.get_value("game", "window", prefs.window)), 0, 1)
	prefs.quality = clampi(int(config.get_value("game", "quality", prefs.quality)), 0, 2)
	prefs.sensitivity = clampf(float(config.get_value("game", "sensitivity", prefs.sensitivity)), 0.3, 2.5)
	prefs.volume = clampf(float(config.get_value("game", "volume", prefs.volume)), 0.0, 1.0)
	prefs.motion = clampi(int(config.get_value("game", "motion", prefs.motion)), 0, 1)
	prefs.fps = clampi(int(config.get_value("game", "fps", prefs.fps)), 0, 1)


func apply_preferences() -> void:
	if not native_mobile and not is_web and DisplayServer.get_name() != "headless":
		var window := get_window()
		var desired_mode := Window.MODE_FULLSCREEN if prefs.window else Window.MODE_WINDOWED
		if desired_mode != window.mode:
			window.mode = desired_mode
		if window.mode == Window.MODE_WINDOWED:
			var resolution: Vector2i = INTERFACE.RESOLUTIONS[prefs.resolution]
			if window.size != resolution:
				var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
				window.size = resolution
				window.position = usable.position + ((usable.size - resolution) / 2).max(Vector2i.ZERO)
	# The compatibility renderer applies MSAA directly to the 3D framebuffer.
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][prefs.quality]
	get_viewport().positional_shadow_atlas_size = [512, 1024, 2048][prefs.quality]
	audio.set_level(prefs.volume)
	if is_instance_valid(player):
		player.sensitivity = prefs.sensitivity
		player.motion = float(prefs.motion)
		player.flashlight.motion = float(prefs.motion)
		player.flashlight.beam.shadow_enabled = prefs.quality > 0


func configure_inputs() -> void:
	for binding in [
		["move_forward", [KEY_W, KEY_UP]], ["move_back", [KEY_S, KEY_DOWN]],
		["move_left", [KEY_A, KEY_LEFT]], ["move_right", [KEY_D, KEY_RIGHT]],
		["sprint", [KEY_SHIFT]], ["crouch", [KEY_CTRL, KEY_C]], ["jump", [KEY_SPACE]],
		["inspect", [KEY_R]], ["light", [KEY_F]], ["focus", []]
	]:
		InputMap.add_action(binding[0])
		for key in binding[1]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(binding[0], event)
	for binding in [["light", MOUSE_BUTTON_LEFT], ["focus", MOUSE_BUTTON_RIGHT]]:
		var event := InputEventMouseButton.new()
		event.button_index = binding[1]
		InputMap.action_add_event(binding[0], event)
