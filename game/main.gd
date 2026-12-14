extends Node

const GRAPHICS = preload("res://game/graphics.gd")
const STATION = preload("res://game/station.gd")
const PLAYER_PATH := "res://game/player.gd"
const SURVIVAL_PATH := "res://game/survival.gd"
const INTERFACE = preload("res://game/interface.gd")
const STATION_AUDIO = preload("res://game/station_audio.gd")
const DEPLOY_SECONDS := 10.0
const GALLERY_DIRECTORY := "user://captures"
const PREFERENCES := "user://gremlin-slayer.cfg"

var station: Node3D
var player: CharacterBody3D
var round_state: Node
var round_scripts := {}
var loading: Array[String] = []
var preview: Camera3D
var interface: CanvasLayer
var audio: Node
var screen := "main"
var rescue := false
var platform := ""
var settings_return := "main"
var gallery_return := "pause"
var countdown_end := 0
var preview_time := 0.0
var is_web := false
var native_mobile := false
var rotated := false
var exposures: PackedStringArray
var photo_index := 0
var photo_writer := Thread.new()
var prefs := {
	"resolution": 1,
	"window": 0,
	"quality": 1,
	"sensitivity": 1.0,
	"volume": 0.8,
	"motion": 1,
	"fps": 0,
	"vsync": 1,
	"feed": 0,
	"flash": 0,
}


func _ready() -> void:
	is_web = OS.has_feature("web")
	native_mobile = OS.has_feature("android") or OS.has_feature("ios")
	if is_web and JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches", true):
		native_mobile = true
	if native_mobile:
		prefs.quality = 0
	load_preferences()
	get_viewport().use_occlusion_culling = true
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
	interface.menu_press.connect(audio.button_press)
	apply_preferences()
	get_viewport().size_changed.connect(check_orientation)
	check_orientation()
	change_screen("main")


func _process(delta: float) -> void:
	audio.update_room(player.global_position.z if is_instance_valid(player) else preview.global_position.z, delta)
	if photo_writer.is_started() and not photo_writer.is_alive():
		finish_write()
	if screen == "countdown":
		var remaining := float(countdown_end - Time.get_ticks_msec()) / 1000.0
		interface.set_countdown(ceili(maxf(0.0, remaining)))
		interface.set_fade(1.0 - clampf(remaining / 0.42, 0.0, 1.0))
		if remaining <= 0.0:
			deploy()
	elif screen == "game" and is_instance_valid(player):
		player.move_stick = interface.move_stick.value
		player.look_stick = interface.look_stick.value
		interface.minimap.track(round_state, delta)
		interface.update_gameplay(player.heading, player.equipment, prefs.fps == 1)
		interface.update_survival(round_state.health, round_state.kills, rescue)
		if rescue:
			interface.update_mission(round_state)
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
			"gallery": change_screen(gallery_return)
			"countdown": change_screen("lobby")
			"lobby": change_screen("platform")
			"platform": change_screen("main")
		get_viewport().set_input_as_handled()
	elif screen == "game" and platform == "desktop":
		if event.is_action_pressed("capture"):
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				handle_command("shutter_down")
		elif event.is_action_released("capture"):
			handle_command("shutter_up")
		elif event.is_action_pressed("reload"):
			handle_command("reload")
		elif event.is_action_pressed("drive"):
			handle_command("drive")
		elif event.is_action_pressed("aim"):
			player.equipment.set_aim(true)
		elif event.is_action_released("aim"):
			player.equipment.set_aim(false)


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
		"launch", "savior":
			rescue = action == "savior"
			countdown_end = Time.get_ticks_msec() + roundi(DEPLOY_SECONDS * 1000.0)
			change_screen("countdown")
			prepare_round()
		"resume":
			resume()
		"retry":
			clear_session()
			deploy()
		"shutter_down", "shutter_up", "reload", "drive", "aim_toggle":
			if screen == "game" and is_instance_valid(player):
				match action:
					"shutter_down": player.equipment.set_shutter(true)
					"shutter_up": player.equipment.set_shutter(false)
					"reload": player.equipment.start_reload()
					"drive": player.equipment.toggle_drive()
					"aim_toggle": player.equipment.set_aim(not player.equipment.aim_requested)
		"close_gallery":
			change_screen(gallery_return)
		"gallery":
			gallery_return = screen
			finish_write()
			exposures = DirAccess.get_files_at(GALLERY_DIRECTORY) if DirAccess.dir_exists_absolute(GALLERY_DIRECTORY) else PackedStringArray()
			photo_index = maxi(0, exposures.size() - 1)
			change_screen("gallery")
			refresh_gallery()
		"previous_photo", "next_photo":
			if not exposures.is_empty():
				photo_index = clampi(photo_index + (-1 if action == "previous_photo" else 1), 0, exposures.size() - 1)
				refresh_gallery()
		"main", "platform", "lobby", "pause":
			change_screen(action)


func clear_session() -> void:
	if is_instance_valid(round_state):
		remove_child(round_state)
		round_state.queue_free()
		round_state = null
	if is_instance_valid(player):
		remove_child(player)
		player.queue_free()
		player = null


func change_screen(next: String) -> void:
	screen = next
	if is_instance_valid(round_state):
		round_state.set_active(false)
	if is_instance_valid(player):
		player.set_active(false)
		interface.measure_views(player.equipment.sensor_view, false)
	if screen == "main":
		clear_session()
	Input.emulate_mouse_from_touch = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not is_instance_valid(player):
		preview.make_current()
	if screen != "countdown":
		interface.set_fade(0.0)
	audio.set_title(not is_instance_valid(player) and screen in ["main", "settings", "platform", "lobby"])
	interface.show_menu(screen, platform, prefs, native_mobile, is_web, rescue, round_state)
	if screen in ["victory", "defeat"]:
		if rescue:
			var status := "EXTRACTED" if screen == "victory" else ("RETURN TRIP" if round_state.mission.carried else "OUTBOUND")
			interface.result.text = "%s    ·    %d GREMLINS    ·    %d HP" % [status, round_state.kills,round_state.health]
		else:
			interface.result.text = "%d / %d GREMLINS    ·    %d EXPOSURES" % [
				round_state.kills, round_state.GOAL, player.equipment.exposures_taken]


# The camera, hands, creature meshes and voices are dependencies of these
# two scripts. Defer them until Play, then reuse them for every round.
func prepare_round() -> void:
	for path: String in [PLAYER_PATH, SURVIVAL_PATH]:
		if round_scripts.has(path) or loading.has(path):
			continue
		if not is_web and ResourceLoader.load_threaded_request(path) == OK:
			loading.append(path)
		else:
			round_scripts[path] = load(path)


func deploy() -> void:
	prepare_round()
	for path in loading:
		round_scripts[path] = ResourceLoader.load_threaded_get(path)
	loading.clear()
	player = round_scripts[PLAYER_PATH].new()
	player.position = STATION.SPAWN
	add_child(player)
	player.mobile_mode = platform == "mobile"
	player.step.connect(audio.footstep)
	player.equipment.sound.connect(audio.play_cue)
	player.equipment.photograph.connect(save_photo, CONNECT_DEFERRED)
	round_state = round_scripts[SURVIVAL_PATH].new()
	add_child(round_state)
	round_state.begin(player, station, prefs.volume, rescue)
	round_state.finished.connect(finish_round)
	round_state.hurt.connect(on_hurt)
	player.equipment.sight_changed.connect(interface.reticle.refresh)
	round_state.eliminated.connect(interface.confirm_kill)
	if not interface.minimap.sheet:
		interface.minimap.build(station.paths)
	interface.reset_survival()
	apply_preferences()
	player.camera.make_current()
	if is_web and platform == "desktop":
		change_screen("pause")
	else:
		resume()
		interface.fade_in()


func finish_round(won: bool) -> void:
	change_screen("victory" if won else "defeat")


func on_hurt(side: float) -> void:
	interface.show_hit(side)
	player.flinch = side * 0.08
	audio.play_cue("hurt")


func resume() -> void:
	if not is_instance_valid(player) or rotated or round_state.over:
		return
	screen = "game"
	audio.set_title(false)
	player.camera.make_current()
	player.set_active(true)
	round_state.set_active(true)
	if platform == "desktop":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Input.emulate_mouse_from_touch = platform != "mobile"
	interface.measure_views(player.equipment.sensor_view, prefs.fps == 1)
	interface.show_gameplay(platform == "mobile", prefs.fps == 1, rescue)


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


func _exit_tree() -> void:
	finish_write()


func finish_write() -> void:
	if photo_writer.is_started():
		var result: int = photo_writer.wait_to_finish()
		if result != OK and is_instance_valid(player):
			player.equipment.show_notice("PHOTO COULD NOT BE SAVED")


static func write_jpeg(exposure: Image, path: String) -> int:
	return exposure.save_jpg(path, 0.92)


func save_photo(exposure: Image) -> void:
	# One outstanding image bounds memory and keeps gallery ordering stable.
	# The single-threaded web export uses the synchronous fallback.
	finish_write()
	var folder_result := DirAccess.make_dir_recursive_absolute(GALLERY_DIRECTORY)
	if folder_result != OK:
		if is_instance_valid(player):
			player.equipment.show_notice("PHOTO STORAGE UNAVAILABLE")
		return
	var stamp := int(Time.get_unix_time_from_system() * 1000)
	var path := GALLERY_DIRECTORY.path_join("exposure_%013d.jpg" % stamp)
	while FileAccess.file_exists(path):
		stamp += 1
		path = GALLERY_DIRECTORY.path_join("exposure_%013d.jpg" % stamp)
	if not is_web and photo_writer.start(write_jpeg.bind(exposure, path)) == OK:
		return
	if write_jpeg(exposure, path) != OK and is_instance_valid(player):
		player.equipment.show_notice("PHOTO COULD NOT BE SAVED")


func refresh_gallery() -> void:
	var picture: Image
	if not exposures.is_empty():
		picture = Image.load_from_file(GALLERY_DIRECTORY.path_join(exposures[photo_index]))
	interface.show_photo(picture, photo_index, exposures.size())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == "game":
		change_screen("pause")
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_instance_valid(interface):
		match screen:
			"game": change_screen("pause")
			"pause": resume()
			"lobby", "countdown": change_screen("platform")
			"settings": change_screen(settings_return)
			"gallery": change_screen(gallery_return)
			"platform": change_screen("main")


func set_preference(key: String, value: Variant) -> void:
	prefs[key] = value
	apply_preferences()
	var config := ConfigFile.new()
	for setting in prefs:
		config.set_value("game", setting, prefs[setting])
	config.save(PREFERENCES)
	if key == "window":
		interface.show_menu(screen, platform, prefs, native_mobile, is_web, rescue, round_state)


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
	prefs.vsync = clampi(int(config.get_value("game", "vsync", prefs.vsync)), 0, 1)
	prefs.feed = clampi(int(config.get_value("game", "feed", prefs.feed)), 0, 2)
	prefs.fps = clampi(int(config.get_value("game", "fps", prefs.fps)), 0, 1)
	prefs.flash = clampi(int(config.get_value("game", "flash", prefs.flash)), 0, 1)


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
		if GRAPHICS.supports_sync():
			var mode := GRAPHICS.sync_mode(prefs.vsync == 1)
			if mode != DisplayServer.window_get_vsync_mode():
				DisplayServer.window_set_vsync_mode(mode)
	if is_instance_valid(interface.sync_label):
		interface.sync_label.text = "VSync   /   " + GRAPHICS.sync_text()
	station.set_quality(prefs.quality)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][prefs.quality]
	get_viewport().positional_shadow_atlas_size = [512, 1024, 2048][prefs.quality]
	audio.set_level(prefs.volume)
	if is_instance_valid(round_state):
		round_state.volume = prefs.volume
		for gremlin in round_state.living + round_state.dying:
			gremlin.set_volume(prefs.volume)
	if is_instance_valid(player):
		player.sensitivity = prefs.sensitivity
		player.motion = float(prefs.motion)
		player.equipment.prop.motion = float(prefs.motion)
		player.equipment.reduced_flash = prefs.flash == 0
		player.equipment.quality = prefs.quality
		player.equipment.configure_feed(prefs.feed)
		player.equipment.dynamic_shadows = prefs.quality > 0 and RenderingServer.get_current_rendering_method() == "forward_plus"


func configure_inputs() -> void:
	for binding in [
		["move_forward", [KEY_W, KEY_UP]], ["move_back", [KEY_S, KEY_DOWN]],
		["move_left", [KEY_A, KEY_LEFT]], ["move_right", [KEY_D, KEY_RIGHT]],
		["sprint", [KEY_SHIFT]], ["crouch", [KEY_CTRL, KEY_C]], ["jump", [KEY_SPACE]],
		["reload", [KEY_R]], ["drive", [KEY_B]], ["capture", []], ["aim", []]
	]:
		if InputMap.has_action(binding[0]):
			continue
		InputMap.add_action(binding[0])
		for key in binding[1]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(binding[0], event)
	for binding in [["capture", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		var event := InputEventMouseButton.new()
		event.button_index = binding[1]
		if not InputMap.action_has_event(binding[0], event):
			InputMap.action_add_event(binding[0], event)
