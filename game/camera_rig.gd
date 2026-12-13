extends Node3D

signal sound(cue: String)
signal photograph(image: Image)
signal sight_changed(aiming: bool, shift: Vector2)
signal exposed(eye: Transform3D, lens: Transform3D, tracking: Node3D)

const PROFILE = preload("res://game/flash_profile.gd")
const PROP = preload("res://game/camera_prop.gd")
const CAPACITY := 30
const SEMI_RECYCLE := 0.19
const AUTO_RECYCLE := 0.1
const RELOAD_LENGTH := 2.22
const FLASH_LENGTH := 0.038
const TARGET_GROUP := "photo_focus_targets"
const AIM_WIDTH := [640, 768, 960]
const REDUCED_WIDTH := [512, 576, 640]
const RELOAD_CUES := [[0.154, "latch"], [0.235, "eject"], [0.769, "insert"], [0.856, "close"]]

var prop: Node3D
var sensor_view: SubViewport
var sensor: Camera3D
# The raised feed subtends the same angle as the panel. A subject should
# keep its apparent size across the bezel, apart from near-field parallax.
var raised_fov := rad_to_deg(2.0 * atan(PROP.PANEL_SIZE.y / (2.0 * PROP.AIM_DEPTH)))
var photo_flash: SpotLight3D
var flash_spill: OmniLight3D
var dropped_cards: Array[RigidBody3D] = []
var dynamic_shadows := false
var quality := 1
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
var just_exposed := false
var exposure_age := 1.0
var write_hold := 0.0
var exposures_taken := 0
var preview_delay := 0.0
var raised_time := 0.0
var frame_average := 1.0 / 60.0
var preview_limited := false
var budget_time := 0.0
var focus_delay := 0.0
var focus_target: Node3D
var focus_progress := 0.0
var focus_locked := false
var sight_shift := Vector2.ZERO
var confirmation := 0.0
var notice := ""
var notice_time := 0.0


func _ready() -> void:
	render_preview = DisplayServer.get_name() != "headless"
	prop = PROP.new()
	add_child(prop)
	sensor_view = SubViewport.new()
	sensor_view.world_3d = get_world_3d()
	sensor_view.size = Vector2i(480, 300)
	# The feed has a much smaller screen footprint than the main view.
	sensor_view.mesh_lod_threshold = 2.0
	sensor_view.positional_shadow_atlas_size = 0
	sensor_view.gui_disable_input = true
	sensor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sensor_view)
	sensor = Camera3D.new()
	sensor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sensor.near = 0.046
	sensor.far = 44.0
	sensor.fov = 55.0
	sensor.cull_mask = 1
	sensor_view.add_child(sensor)
	sensor.make_current()
	if render_preview:
		prop.lcd.set_shader_parameter("feed", sensor_view.get_texture())
	var station_environment := get_world_3d().environment
	if station_environment != null and RenderingServer.get_current_rendering_method() == "forward_plus":
		# The small optical viewport reuses the scene lights without duplicating
		# the player viewport's expensive indirect lighting and reflections.
		sensor.environment = station_environment.duplicate() as Environment
		sensor.environment.sdfgi_enabled = false
		sensor.environment.glow_enabled = false
		sensor.environment.ssao_enabled = false
		sensor.environment.ssil_enabled = false
		sensor.environment.ssr_enabled = false
		sensor.environment.volumetric_fog_enabled = false
	photo_flash = lamp(prop.emitter, Color("#edf4ff"), 30.0, 49.0)
	photo_flash.light_size = 0.052
	photo_flash.shadow_bias = 0.065
	photo_flash.shadow_normal_bias = 1.10
	flash_spill = OmniLight3D.new()
	flash_spill.light_cull_mask = 1
	flash_spill.light_color = Color("#c2d5ef")
	flash_spill.omni_range = 7.5
	flash_spill.omni_attenuation = 1.73
	flash_spill.visible = false
	prop.emitter.add_child(flash_spill)
	# Fast pulsed sources must not leave a temporal trail in the GI or fog.
	for source: Light3D in [photo_flash, flash_spill]:
		source.light_bake_mode = Light3D.BAKE_DISABLED
		source.light_volumetric_fog_energy = 0.0
		source.light_indirect_energy = 0.0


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
		flash_spill.hide()
		flash_time = 0.0
		photo_flash.light_energy = 0.0
		flash_spill.light_energy = 0.0
		prop.diffuser.emission_energy_multiplier = 0.0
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


# Keep the same focal direction while the camera rises to eye level. The
# world view takes over the hip offset as the centered LCD comes into view.
func framing_pitch(fov: float) -> float:
	return atan(PROFILE.HIP_DROP * 2.0 * tan(deg_to_rad(fov) * 0.5)) * prop.aim_blend


func update_pose(delta: float, pace: float, look: Vector2, eye: Camera3D) -> void:
	var was_aiming := aiming
	aiming = aim_requested and not reloading
	if was_aiming != aiming:
		preview_delay = 0.0
	update_preview_budget(delta)
	just_exposed = false
	var was_lit := flash_time > 0.0
	recovery = maxf(-minf(delta, AUTO_RECYCLE * 0.45), recovery - delta)
	flash_time = maxf(0.0, flash_time - delta)
	exposure_age += delta
	write_hold = maxf(0.0, write_hold - delta)
	notice_time = maxf(0.0, notice_time - delta)
	preview_delay -= delta
	var old_phase := reload_phase
	advance_reload(delta)
	# Require an actual dark frame even if a slow renderer skips the entire decay.
	if not was_lit and not reloading and (shutter_queued or (automatic and shutter_held and remaining > 0)):
		try_capture()
	var pulse := clampf(flash_time / FLASH_LENGTH, 0.0, 1.0)
	update_flash()
	if reduced_flash:
		pulse *= 0.16
	var span := 2.0 * tan(deg_to_rad(eye.fov) * 0.5)
	var drop := atan(PROFILE.HIP_DROP * span) - framing_pitch(eye.fov)
	prop.update_pose(delta, pace, look, aiming, reload_phase, automatic, remaining, pulse)
	prop.update_display(delta, exposure_age, write_hold, exposures_taken, remaining == 0 and not reloading, reloading, automatic, focus_progress)
	if old_phase < PROP.DROP_PHASE and reload_phase >= PROP.DROP_PHASE:
		drop_used_card(eye)
	# At the hip, project the sensor axis onto the player view. At eye level
	# use the actual LCD camera, including its small near-field parallax.
	var sway: Vector2 = prop.optical_sway
	sway.y += tan(drop)
	sight_shift = sway / span
	sensor.global_transform = eye.global_transform
	if aiming:
		sensor.global_position = eye.global_position.lerp(prop.lens.global_position, 0.16)
	sensor.look_at(sensor.global_position + eye.global_basis * Vector3(sway.x, -sway.y, -1.0), eye.global_basis.y)
	sight_changed.emit(aiming or reloading or prop.aim_blend > 0.16, sight_shift)
	confirmation = maxf(0.0, confirmation - delta)
	prop.lcd.set_shader_parameter("confirmation", confirmation / 0.18)
	sensor.fov = lerpf(55.0, raised_fov, prop.aim_blend)
	photo_flash.global_transform = sensor.global_transform
	flash_spill.global_position = sensor.global_position
	update_focus_display(delta)
	if was_lit and flash_time == 0.0:
		# Refresh the LCD on the first unlit frame, even at the mobile preview rate.
		preview_delay = 0.0
	update_sensor()
	if just_exposed:
		exposed.emit(eye.global_transform, sensor.global_transform, focus_target if focus_locked and is_instance_valid(focus_target) else null)


func update_flash() -> void:
	var age := FLASH_LENGTH - flash_time
	var core := 1.0 - smoothstep(0.003, 0.026, age)
	var spill := 1.0 - smoothstep(0.004, FLASH_LENGTH, age)
	photo_flash.light_energy = (4.7 if reduced_flash else 28.0) * core
	flash_spill.light_energy = (1.6 if reduced_flash else 6.9) * spill
	photo_flash.visible = photo_flash.light_energy > 0.035
	flash_spill.visible = flash_spill.light_energy > 0.035
	photo_flash.shadow_enabled = dynamic_shadows and (quality == 2 or not automatic)


func drop_used_card(eye: Camera3D) -> void:
	var card := RigidBody3D.new()
	card.name = "SpentSDCard"
	card.top_level = true
	card.mass = 0.012
	card.collision_layer = 0
	card.collision_mask = 1
	card.continuous_cd = true
	card.linear_damp = 0.35
	card.angular_damp = 0.85
	card.contact_monitor = true
	card.max_contacts_reported = 2
	var hitbox := CollisionShape3D.new()
	var shell := BoxShape3D.new()
	shell.size = Vector3(0.080, 0.060, 0.009)
	hitbox.shape = shell
	card.add_child(hitbox)
	var model := prop.card.duplicate() as Node3D
	model.transform = Transform3D.IDENTITY
	model.show()
	card.add_child(model)
	for mesh in model.find_children("*", "GeometryInstance3D", true, false):
		mesh.layers = 1
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(card)
	var launch := Transform3D(Basis.from_euler(PROP.RELEASE_ROTATION), PROP.CARD_RELEASE)
	card.global_transform = prop.frame.global_transform * launch
	card.reset_physics_interpolation()
	card.linear_velocity = -eye.global_basis.z * 1.65 - eye.global_basis.x * 0.40 + Vector3.UP * 0.16
	card.angular_velocity = eye.global_basis.x * 10.0 + eye.global_basis.y * 6.0
	card.body_entered.connect(func(_body: Node) -> void: sound.emit("card_hit"), CONNECT_ONE_SHOT)
	dropped_cards.append(card)
	if dropped_cards.size() > 6:
		dropped_cards.pop_front().queue_free()


func view_pitch() -> float:
	var dip := smoothstep(0.23, 0.47, reload_phase) * (1.0 - smoothstep(0.56, 0.76, reload_phase))
	return prop.recoil * 0.28 - dip * 0.195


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
	if recovery > 0.00001 or photo_pending:
		return
	var first_in_burst := shutter_queued
	shutter_queued = false
	if remaining <= 0:
		show_notice("SD CARD FULL")
		sound.emit("empty")
		return
	remaining -= 1
	recovery = SEMI_RECYCLE if not automatic else (AUTO_RECYCLE if first_in_burst else maxf(0.0, recovery + AUTO_RECYCLE))
	just_exposed = true
	flash_time = FLASH_LENGTH
	exposure_age = 0.0
	write_hold = 0.28 if automatic else 0.39
	exposures_taken += 1
	photo_pending = render_preview
	prop.on_capture()
	sound.emit("shutter_burst" if automatic else "shutter")
	if remaining == 0:
		show_notice("SD CARD FULL")


func update_preview_budget(delta: float) -> void:
	# Drop resolution only under sustained pressure. Require a longer
	# recovery so crossing a doorway can't churn render buffers.
	frame_average = lerpf(frame_average, minf(delta, 0.08), minf(1.0, delta * 2.6))
	var change := frame_average < 1.0 / 55.0 if preview_limited else frame_average > 1.0 / 43.0
	budget_time = budget_time + minf(delta, 0.08) if change else 0.0
	if budget_time >= (2.5 if preview_limited else 0.45):
		preview_limited = not preview_limited
		budget_time = 0.0
	# Keep the larger buffer across quick re-aims. Never resize it while
	# a captured frame is waiting for the renderer.
	raised_time = 0.65 if aiming else maxf(0.0, raised_time - delta)
	if photo_pending:
		return
	var width := 384 if mobile or quality == 0 else 480
	if raised_time > 0.0:
		if mobile:
			width = 480 if preview_limited else 576
		else:
			width = REDUCED_WIDTH[quality] if preview_limited else AIM_WIDTH[quality]
	if sensor_view.size.x != width:
		sensor_view.size = Vector2i(width, width * 5 / 8)
		preview_delay = 0.0


func update_sensor() -> void:
	if not render_preview or (reloading and not photo_pending):
		return
	# While raised, always draw the same pose used for this frame's flash
	# projection. Only the small hip preview uses an independent clock.
	if aiming:
		preview_delay = 0.0
	else:
		if preview_delay > 0.0 and not photo_pending:
			return
		var rate := 12.0 if mobile or quality == 0 else 15.0
		var period := 1.0 / (9.0 if preview_limited else rate)
		preview_delay = period if photo_pending else maxf(0.0, preview_delay + period)
	sensor_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if photo_pending and not RenderingServer.frame_post_draw.is_connected(read_photo):
		RenderingServer.frame_post_draw.connect(read_photo, CONNECT_ONE_SHOT)


func read_photo() -> void:
	photo_pending = false
	var exposure := sensor_view.get_texture().get_image()
	if exposure != null and not exposure.is_empty():
		photograph.emit(exposure)
	else:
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
	var visible_target := aiming and is_instance_valid(focus_target) and not sensor.is_position_behind(focus_target.global_position)
	if visible_target:
		var projected := sensor.unproject_position(focus_target.global_position) / Vector2(sensor_view.size)
		if not Rect2(0.10, 0.15, 0.80, 0.70).has_point(projected):
			visible_target = false
	focus_progress = move_toward(focus_progress, float(visible_target), delta * 3.2)
	var locked := visible_target and focus_progress >= 0.78
	if locked and not focus_locked:
		sound.emit("focus_lock")
	focus_locked = locked
	prop.lcd.set_shader_parameter("focus_lock", focus_progress)
	prop.lcd.set_shader_parameter("aim", float(aiming))
