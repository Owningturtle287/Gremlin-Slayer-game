extends Node3D

signal sound(cue: String)
signal photograph(image: Image)

const PROP = preload("res://game/camera_prop.gd")
const CAPACITY := 30
const RECYCLE := 0.37
const RELOAD_LENGTH := 2.62
const FLASH_LENGTH := 0.093
const TARGET_GROUP := "photo_focus_targets"
const RELOAD_CUES := [[0.23, "latch"], [0.36, "eject"], [0.79, "insert"], [0.88, "close"]]

var prop: Node3D
var sensor_view: SubViewport
var sensor: Camera3D
var photo_flash: SpotLight3D
var assist: SpotLight3D
var photo_pending := false
var render_preview := true
var mobile := false
var reduced_flash := false
var active := false
var remaining := CAPACITY
var automatic := false
var aim_requested := false
var aiming := false
var shutter_held := false
var shutter_queued := false
var reloading := false
var reload_phase := 0.0
var next_cue := 0
var recovery := 0.0
var flash_time := 0.0
var preview_delay := 0.0
var focus_delay := 0.0
var focus_target: Node3D
var focus_progress := 0.0
var focus_locked := false
var focus_uv := Vector2(0.5, 0.5)
var notice := ""
var notice_time := 0.0


func _ready() -> void:
	render_preview = DisplayServer.get_name() != "headless"
	prop = PROP.new()
	add_child(prop)
	sensor_view = SubViewport.new()
	sensor_view.world_3d = get_world_3d()
	sensor_view.size = Vector2i(480, 300)
	sensor_view.gui_disable_input = true
	sensor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sensor_view)
	sensor = Camera3D.new()
	sensor.near = 0.046
	sensor.far = 44.0
	sensor.fov = 55.0
	sensor.cull_mask = 1
	sensor_view.add_child(sensor)
	sensor.make_current()
	if render_preview:
		prop.lcd.set_shader_parameter("feed", sensor_view.get_texture())
	photo_flash = lamp(prop.emitter, Color("#e8f1ff"), 29.0, 54.0)
	assist = lamp(prop.lens, Color("#d1e1dc"), 22.0, 29.0)


func lamp(parent: Node3D, tint: Color, reach: float, angle: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.light_cull_mask = 1
	light.light_color = tint
	light.spot_range = reach
	light.spot_angle = angle
	light.spot_angle_attenuation = 1.28
	light.spot_attenuation = 1.38
	light.visible = false
	parent.add_child(light)
	return light


func set_live(enabled: bool) -> void:
	active = enabled
	shutter_held = false
	shutter_queued = false
	aim_requested = false
	aiming = false
	focus_target = null
	preview_delay = 0.0
	if not enabled:
		photo_flash.hide()
		assist.hide()
		if not photo_pending:
			sensor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func set_shutter(pressed: bool) -> void:
	if pressed and not shutter_held and active and not reloading:
		shutter_queued = true
	shutter_held = pressed and active


func set_aim(requested: bool) -> void:
	aim_requested = requested and active


func toggle_drive() -> void:
	if active and not reloading:
		automatic = not automatic
		sound.emit("mode")


func start_reload() -> void:
	if not active or reloading:
		return
	if remaining == CAPACITY:
		show_notice("SD CARD READY")
		return
	reloading = true
	reload_phase = 0.0
	next_cue = 0
	shutter_queued = false
	shutter_held = false
	notice = ""


func update_pose(delta: float, pace: float, look: Vector2, eye: Camera3D) -> void:
	aiming = aim_requested and not reloading
	recovery = maxf(0.0, recovery - delta)
	flash_time = maxf(0.0, flash_time - delta)
	notice_time = maxf(0.0, notice_time - delta)
	preview_delay -= delta
	advance_reload(delta)
	if not reloading and (shutter_queued or (automatic and shutter_held and remaining > 0)):
		try_capture()
	var pulse := clampf(flash_time / FLASH_LENGTH, 0.0, 1.0)
	photo_flash.light_energy = pulse * (6.5 if reduced_flash else 31.0)
	photo_flash.visible = flash_time > 0.0
	assist.light_energy = 0.32 if aiming else 0.17
	assist.visible = not reloading
	prop.update_pose(delta, pace, look, aiming, reload_phase, automatic, remaining, pulse)
	sensor.global_transform = prop.lens.global_transform
	if not reloading:
		# Converge the optics with the center sight at station distances.
		var forward := -eye.global_basis.z
		sensor.look_at(eye.global_position + forward * 10.0, eye.global_basis.y)
	sensor.fov = lerpf(sensor.fov, 44.0 if aiming else 55.0, 1.0 - exp(-13.0 * delta))
	photo_flash.global_basis = sensor.global_basis
	assist.global_basis = sensor.global_basis
	update_focus_display(delta)
	update_sensor(pulse)


func advance_reload(delta: float) -> void:
	if not reloading:
		reload_phase = 0.0
		return
	reload_phase = minf(reload_phase + delta / RELOAD_LENGTH, 1.0)
	while next_cue < RELOAD_CUES.size() and reload_phase >= RELOAD_CUES[next_cue][0]:
		sound.emit(RELOAD_CUES[next_cue][1])
		next_cue += 1
	if reload_phase == 1.0:
		reloading = false
		remaining = CAPACITY


func try_capture() -> void:
	if recovery > 0.0 or photo_pending:
		return
	shutter_queued = false
	if remaining <= 0:
		show_notice("SD CARD FULL")
		sound.emit("empty")
		return
	remaining -= 1
	recovery = RECYCLE
	flash_time = FLASH_LENGTH
	photo_pending = render_preview
	prop.on_capture()
	sound.emit("shutter")
	if remaining == 0:
		show_notice("SD CARD FULL")


func update_sensor(pulse: float) -> void:
	prop.lcd.set_shader_parameter("blackout", pulse * 0.55 if not reduced_flash else pulse * 0.21)
	if not render_preview or (preview_delay > 0.0 and not photo_pending):
		return
	preview_delay = 0.050 if mobile else 0.029
	sensor_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if photo_pending and not RenderingServer.frame_post_draw.is_connected(read_photo):
		RenderingServer.frame_post_draw.connect(read_photo, CONNECT_ONE_SHOT)


func read_photo() -> void:
	photo_pending = false
	var exposure := sensor_view.get_texture().get_image()
	if exposure != null and not exposure.is_empty():
		photograph.emit(exposure)
	else:
		remaining = mini(remaining + 1, CAPACITY)
		show_notice("PHOTO COULD NOT BE SAVED")


func show_notice(words: String) -> void:
	notice = words
	notice_time = 2.0


func update_focus(delta: float, eye: Camera3D, player_rid: RID) -> void:
	if not aiming:
		focus_target = null
		return
	focus_delay -= delta
	if focus_delay > 0.0:
		return
	focus_delay = 0.075
	var forward := -eye.global_basis.z
	var origin := eye.global_position
	var closest: Node3D
	var score := 0.0
	for subject in get_tree().get_nodes_in_group(TARGET_GROUP):
		var target := subject as Node3D
		if target == null:
			continue
		var offset := target.global_position - origin
		var distance := offset.length()
		if distance < 0.55 or distance > 24.0:
			continue
		var alignment := forward.dot(offset / distance)
		var candidate := alignment - distance * 0.0009
		if target == focus_target:
			candidate += 0.026
		if alignment < 0.952 or candidate <= score:
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, target.global_position, 1, [player_rid])
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			closest = target
			score = candidate
	if closest != focus_target:
		focus_progress = 0.0
	focus_target = closest


func update_focus_display(delta: float) -> void:
	var coordinates := Vector2(0.5, 0.5)
	var visible_target := aiming and is_instance_valid(focus_target) and not sensor.is_position_behind(focus_target.global_position)
	if visible_target:
		var projected := sensor.unproject_position(focus_target.global_position) / Vector2(sensor_view.size)
		if Rect2(0.10, 0.15, 0.80, 0.70).has_point(projected):
			coordinates = projected
		else:
			visible_target = false
	focus_progress = move_toward(focus_progress, float(visible_target), delta * 3.2)
	var locked := visible_target and focus_progress >= 0.78
	if locked and not focus_locked:
		sound.emit("focus_lock")
	focus_locked = locked
	focus_uv = focus_uv.lerp(coordinates, 1.0 - exp(-18.0 * delta))
	prop.lcd.set_shader_parameter("focus_uv", focus_uv)
	prop.lcd.set_shader_parameter("focus_lock", focus_progress)
	prop.lcd.set_shader_parameter("aim", float(aiming))
