extends Node3D

const PROFILE = preload("res://game/flash_profile.gd")
const SD_FRONT = preload("res://art/equipment/sd_front.jpg")
const FINISH = preload("res://game/camera_finish.gdshader")
const CAMERA_MODEL = preload("res://art/equipment/relay_camera.glb")
const RIGHT_HAND_MODEL = preload("res://art/equipment/hand.glb")
const LEFT_HAND_MODEL = preload("res://art/equipment/hand_left.glb")
const ARM = preload("res://game/viewmodel_arm.gd")
const LCD = preload("res://game/lcd.gdshader")
const BOLD = preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const HIP := Vector3(0.367, -0.198, -0.896)
const PANEL_CENTER := Vector3(-0.036, -0.002, 0.108)
const PANEL_SIZE := Vector2(0.216, 0.135)
const AIM_DEPTH := 0.302
const AIM := Vector3(0, 0, -AIM_DEPTH) - PANEL_CENTER
const RIGHT_GRIP := Vector3(0.213, -0.226, 0.125)
const RIGHT_GRIP_ROTATION := Vector3(0.070, 0.11, -1.39)
const SUPPORT := Vector3(-0.121, -0.221, -0.013)
const SUPPORT_ROTATION := Vector3(-0.13, -0.25, 2.86)
const CARD_SLOT := Vector3(-0.156, -0.036, 0.029)
const CARD_RELEASE := Vector3(-0.318, -0.048, 0.076)
const RELEASE_ROTATION := Vector3(-0.15, -0.60, 1.17)
const DROP_PHASE := 0.365
const GRIP := [0.23, 0.29, 0.32, 0.35, 0.50]
const PINCH := [0.52, 0.65, 0.75, 0.83, 0.54]
const LATCH_HAND := [0.15, 0.64, 0.72, 0.78, 0.32]
const RELEASE_HAND := [0.10, 0.28, 0.33, 0.40, 0.22]
const FINGERS := ["index", "middle", "ring", "little", "thumb"]

# The left wrist follows tangible contact points on the latch, the two cards,
# and the cage. The right hand stays anchored on the forward grip.
const SUPPORT_KEYS := [
	[0.00, SUPPORT, SUPPORT_ROTATION],
	[0.083, Vector3(-0.192, -0.214, 0.114), Vector3(-0.31, -0.49, 1.87)],
	[0.158, Vector3(-0.321, -0.094, 0.134), Vector3(-0.12, -1.21, 1.69)],
	[0.226, Vector3(-0.325, -0.077, 0.116), Vector3(0.03, -1.33, 1.74)],
	[0.305, Vector3(-0.402, -0.088, 0.134), Vector3(0.07, -1.40, 1.49)],
	[0.365, Vector3(-0.442, -0.104, 0.168), Vector3(0.19, -1.60, 1.19)],
	[0.449, Vector3(-0.352, -0.260, 0.228), Vector3(0.34, -1.37, 0.91)],
	[0.530, Vector3(-0.530, -0.395, 0.264), Vector3(0.37, -1.26, 1.04)],
	[0.636, Vector3(-0.488, -0.149, 0.163), Vector3(0.25, -1.36, 1.23)],
	[0.713, Vector3(-0.448, -0.104, 0.082), Vector3(0.01, -1.45, 1.50)],
	[0.776, Vector3(-0.308, -0.087, 0.121), Vector3(-0.05, -1.23, 1.60)],
	[0.850, Vector3(-0.320, -0.117, 0.151), Vector3(-0.16, -0.93, 1.91)],
	[0.929, Vector3(-0.181, -0.234, 0.123), Vector3(-0.37, -0.55, 2.04)],
	[1.00, SUPPORT, SUPPORT_ROTATION]
]
const REST_POSE := [Vector3.ZERO, Vector3.ZERO]
const CAMERA_KEYS := [
	[0.00, Vector3.ZERO, Vector3.ZERO],
	[0.065, Vector3(-0.03, -0.03, -0.024), Vector3(-0.11, -0.10, -0.11)],
	[0.172, Vector3(-0.272, 0.165, 0.09), Vector3(0.31, 0.77, 0.46)],
	[0.243, Vector3(-0.262, 0.147, 0.072), Vector3(0.27, 0.68, 0.37)],
	[0.373, Vector3(-0.242, 0.102, 0.075), Vector3(0.15, 0.66, 0.31)],
	[0.530, Vector3(-0.204, 0.032, 0.033), Vector3(0.04, 0.47, 0.19)],
	[0.711, Vector3(-0.266, 0.126, 0.066), Vector3(0.23, 0.71, 0.39)],
	[0.766, Vector3(-0.219, 0.112, 0.088), Vector3(0.15, 0.62, 0.26)],
	[0.803, Vector3(-0.247, 0.135, 0.058), Vector3(0.25, 0.68, 0.36)],
	[0.884, Vector3(-0.125, 0.017, 0.022), Vector3(-0.16, 0.25, -0.13)],
	[0.957, Vector3(0.016, -0.018, -0.014), Vector3(-0.06, -0.06, -0.062)],
	[1.00, Vector3.ZERO, Vector3.ZERO]
]

var frame: Node3D
var lens: Marker3D
var emitter: Marker3D
var card: Node3D
var card_door: Node3D
var drive_dial: Node3D
var focus_ring: Node3D
var focus_rotation := 0.0
var release_button: Node3D
var shutter_age := 1.0
var aim_lag := 0.0
var meter: Label3D
var displayed_count := -1
var displayed_drive := false
var lcd: ShaderMaterial
var lcd_capacity: Label3D
var lcd_write: Label3D
var lcd_warning: Label3D
var lcd_hint: Label3D
var indicator: StandardMaterial3D
var diffuser: StandardMaterial3D
var right_hand: Node3D
var left_hand: Node3D
var right_arm: ARM
var left_arm: ARM
var skeletons: Array[Skeleton3D] = []
var rests: Array[Dictionary] = []
var bones: Array[Dictionary] = []
var gait := 0.0
var carried_motion := 0.0
var inertia := Vector2.ZERO
var breath_clock := 0.0
var optical_sway := Vector2.ZERO
var aim_blend := 0.0
var recoil := 0.0
var recoil_speed := 0.0
var impulse_side := 1.0
var shutter_press := 0.0
var dial_angle := 0.0
var motion := 1.0
var gripping := false
var last_curl := -1.0


func _ready() -> void:
	frame = Node3D.new()
	frame.position = HIP
	add_child(frame)
	var model := CAMERA_MODEL.instantiate() as Node3D
	frame.add_child(model)
	set_view_layers(model)
	finish_camera(model)
	card = model.get_node("BlueCard")
	card.hide()
	card_door = model.get_node("CardDoor")
	release_button = model.get_node("ShutterButton")
	drive_dial = model.get_node("DriveDial")
	focus_ring = model.get_node("FocusRing")
	lens = marker(Vector3(-0.018, 0.002, -0.372))
	emitter = marker(Vector3(-0.014, 0.245, -0.073))
	build_camera_display()
	build_indicator(model.get_node("FlashEmitter"))
	right_hand = build_hand(false)
	left_hand = build_hand(true)
	right_arm = ARM.new()
	left_arm = ARM.new()
	add_child(right_arm)
	add_child(left_arm)
	right_hand.transform = Transform3D(Basis.from_euler(RIGHT_GRIP_ROTATION), RIGHT_GRIP)
	update_reload(0.0)
	grip_release(0.0)
	pose_left_fingers(0.0)
	update_arms()
	add_fill(Vector3(-0.32, 0.05, -0.71), Color("#b0c9df"), 0.72)
	add_fill(Vector3(0.43, -0.01, -0.32), Color("#e3ccd1"), 0.43)
	add_fill(Vector3(0.05, -0.33, -0.25), Color("#d3d0c8"), 0.28)


func finish_camera(model: Node3D) -> void:
	var finishes := {}
	for visual: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var source := visual.mesh.surface_get_material(0) as StandardMaterial3D
		var key := source.resource_name
		if key == "SD fascia":
			var label := StandardMaterial3D.new()
			label.albedo_texture = SD_FRONT
			label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			label.roughness = 0.47
			visual.material_override = label
		elif key in ["Magnesium · graphite", "Molded black rubber", "Knurled rubber", "Fiber composite", "Anodized cage"]:
			if not finishes.has(key):
				var coating := ShaderMaterial.new()
				coating.shader = FINISH
				coating.set_shader_parameter("base", source.albedo_color)
				coating.set_shader_parameter("metal", source.metallic)
				coating.set_shader_parameter("finish", source.roughness)
				coating.set_shader_parameter("grain", 1.0 if "rubber" in key else 0.0)
				finishes[key] = coating
			visual.material_override = finishes[key]


func marker(pos: Vector3) -> Marker3D:
	var point := Marker3D.new()
	point.position = pos
	frame.add_child(point)
	return point


func build_hand(left: bool) -> Node3D:
	var model := LEFT_HAND_MODEL if left else RIGHT_HAND_MODEL
	var hand := model.instantiate() as Node3D
	frame.add_child(hand)
	set_view_layers(hand)
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://game/hand_skin.gdshader")
	skin.set_shader_parameter("surface_detail", preload("res://art/creatures/plume.png"))
	for visual: MeshInstance3D in hand.find_children("*", "MeshInstance3D", true, false):
		for i in visual.mesh.get_surface_count():
			if visual.mesh.surface_get_material(i).resource_name == "Tonal skin":
				visual.set_surface_override_material(i, skin)
	var skeleton := hand.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var rest := {}
	var names := {}
	for digit in FINGERS:
		var indices: Array[int] = []
		for index in range(1, 4):
			var joint := skeleton.find_bone("%s_%d" % [digit, index])
			indices.append(joint)
			rest[joint] = skeleton.get_bone_pose_rotation(joint)
		names[digit] = indices
	bones.append(names)
	rests.append(rest)
	skeletons.append(skeleton)
	return hand


func build_camera_display() -> void:
	var display := MeshInstance3D.new()
	var panel := QuadMesh.new()
	panel.size = PANEL_SIZE
	display.name = "LiveView"
	display.mesh = panel
	display.position = PANEL_CENTER
	lcd = ShaderMaterial.new()
	lcd.shader = LCD
	PROFILE.configure_lcd(lcd)
	display.material_override = lcd
	display.layers = 2
	display.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(display)
	lcd_capacity = text_stamp(frame, "SD 30/30", Vector3(0.066, -0.0565, 0.1093), 58, 0.000267, Color("#d5f3e8"))
	lcd_capacity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lcd_capacity.outline_size = 5
	lcd_capacity.outline_modulate = Color("#091416")
	lcd_write = text_stamp(frame, "WRITING", Vector3(-0.136, 0.054, 0.1093), 58, 0.000267, Color("#a7e7cd"))
	lcd_write.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lcd_write.outline_size = 5
	lcd_write.hide()
	lcd_warning = text_stamp(frame, "SD CARD FULL", Vector3(-0.036, 0.006, 0.1097), 72, 0.00046, Color("#ffe1a8"))
	lcd_warning.outline_size = 3
	lcd_warning.outline_modulate = Color("#191611")
	lcd_warning.hide()
	lcd_hint = text_stamp(frame, "REPLACE CARD", Vector3(-0.036, -0.027, 0.1097), 38, 0.00046, Color("#dcc9a3"))
	lcd_hint.hide()
	text_stamp(frame, "A-30  FIELD CAMERA", Vector3(-0.042, -0.087, 0.089), 48, 0.00031, Color("#9baba9"))
	text_stamp(frame, "AF / C", Vector3(0.099, 0.079, 0.090), 38, 0.00023, Color("#a5b4b1"))
	text_stamp(frame, "LV", Vector3(0.110, -0.074, 0.090), 42, 0.00025, Color("#adbfb8"))
	text_stamp(frame, "OPTICAL", Vector3(-0.015, 0.247, 0.0115), 32, 0.00032, Color("#b1b3ad"))
	text_stamp(frame, "OK", Vector3(0.111, -0.019, 0.108), 32, 0.00026, Color("#d2deda"))
	text_stamp(frame, "ISO", Vector3(0.094, 0.042, 0.096), 28, 0.00022, Color("#d2deda"))
	text_stamp(frame, "MENU", Vector3(-0.166, 0.065, 0.088), 28, 0.00022, Color("#d2deda"))
	text_stamp(frame, "AE-L", Vector3(-0.166, 0.037, 0.088), 28, 0.00022, Color("#d2deda"))
	meter = text_stamp(frame, "SEMI  /  30", Vector3(0.018, 0.115, 0.061), 56, 0.00042, Color("#aedccb"))
	meter.rotation.x = -PI * 0.5


func update_display(delta: float, age: float, write_time: float, count: int, full: bool, swapping: bool, automatic: bool, focus: float) -> void:
	var motor := focus * 0.24 + sin(age * 37.0) * (1.0 - smoothstep(0.0, 0.18, age)) * 0.014
	focus_rotation = lerpf(focus_rotation, motor, 1.0 - exp(-14.0 * delta))
	focus_ring.rotation.z = focus_rotation
	var activity := smoothstep(0.0, 0.055, write_time)
	var curtain := clampf(age / 0.14, 0.0, 1.0)
	lcd_write.visible = activity > 0.01 and not full and not swapping
	lcd_warning.visible = full or swapping
	lcd_warning.text = "SD CARD FULL" if full else "CARD CHANGE"
	lcd_hint.visible = full
	lcd.set_shader_parameter("capture_phase", curtain)
	lcd.set_shader_parameter("snap", PROFILE.snap(age, automatic))
	lcd.set_shader_parameter("write_activity", activity)
	lcd.set_shader_parameter("exposure_index", float(count))
	lcd.set_shader_parameter("continuous", float(automatic))
	lcd.set_shader_parameter("media_panel", float(full or swapping))


func text_stamp(parent: Node3D, letters: String, pos: Vector3, font_size: int, pixel: float, tint: Color) -> Label3D:
	var text := Label3D.new()
	text.text = letters
	text.position = pos
	text.font = BOLD
	text.font_size = font_size
	text.pixel_size = pixel
	text.outline_size = 0
	text.modulate = tint
	text.layers = 2
	text.double_sided = false
	parent.add_child(text)
	return text


func build_indicator(flash_head: Node3D) -> void:
	diffuser = StandardMaterial3D.new()
	diffuser.albedo_color = Color("#c0ced2")
	diffuser.roughness = 0.32
	diffuser.emission_enabled = true
	diffuser.emission = Color("#ddf2ff")
	diffuser.emission_energy_multiplier = 0.0
	var lamp := flash_head.get_child(0) as MeshInstance3D
	lamp.material_override = diffuser
	var dot := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.0036
	sphere.height = 0.0072
	sphere.radial_segments = 12
	sphere.rings = 6
	dot.mesh = sphere
	dot.position = Vector3(0.151, -0.077, 0.089)
	dot.layers = 2
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	indicator = StandardMaterial3D.new()
	indicator.albedo_color = Color("#8a4534")
	indicator.emission_enabled = true
	indicator.emission = Color("#ff603a")
	indicator.emission_energy_multiplier = 0.1
	dot.material_override = indicator
	frame.add_child(dot)


func add_fill(pos: Vector3, tint: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = tint
	light.light_energy = energy
	light.light_cull_mask = 2
	light.light_bake_mode = Light3D.BAKE_DISABLED
	light.light_volumetric_fog_energy = 0.0
	light.omni_range = 1.85
	light.omni_attenuation = 1.1
	add_child(light)


func set_view_layers(node: Node3D) -> void:
	for visual in node.find_children("*", "MeshInstance3D", true, false):
		visual.layers = 2
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if node is MeshInstance3D:
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func on_capture() -> void:
	recoil_speed += lerpf(4.18, 2.83, aim_blend)
	shutter_age = 0.0
	impulse_side = -impulse_side
	shutter_press = 1.0


func update_pose(delta: float, pace: float, look: Vector2, aiming: bool, reload_phase: float, automatic: bool, remaining: int, flash: float) -> void:
	carried_motion = lerpf(carried_motion, pace, 1.0 - exp(-8.0 * delta))
	gait += delta * (2.2 + pace * 4.25)
	inertia = inertia.lerp(look.limit_length(0.12), 1.0 - exp(-13.0 * delta))
	aim_blend = lerpf(aim_blend, float(aiming), 1.0 - exp(-14.0 * delta))
	# A damped return gives each shutter stroke its own kick, including in a burst.
	const RETURN_RATE := 25.0
	var spring := recoil_speed + RETURN_RATE * recoil
	var damping := exp(-RETURN_RATE * delta)
	recoil = (recoil + spring * delta) * damping
	recoil_speed = (recoil_speed - RETURN_RATE * spring * delta) * damping
	var stroke := exp(-25.0 * shutter_age) * sin(69.0 * shutter_age)
	shutter_press = 1.0 - smoothstep(0.023, 0.091, shutter_age)
	release_button.position.y = 0.120 - 0.0036 * shutter_press
	shutter_age += delta
	aim_lag = lerpf(aim_lag, aim_blend, 1.0 - exp(-17.0 * delta))
	dial_angle = lerpf(dial_angle, -0.81 if automatic else 0.0, 1.0 - exp(-14.0 * delta))
	drive_dial.rotation.y = dial_angle
	var sway := motion * lerpf(1.16, 0.29, aim_blend)
	# Breathing and wrist tremor are angular displacements of the real sensor.
	# Support the camera against the face when the LCD is raised.
	breath_clock += delta
	var t := breath_clock
	var breath := Vector2(0.016 * sin(1.73 * t) + 0.004 * sin(4.43 * t),
		0.013 * sin(2.34 * t + 0.42) + 0.003 * sin(5.36 * t))
	var stride := Vector2(sin(gait - 0.4), cos(2.0 * gait)) * 0.015 * carried_motion
	# The unbraced wrist trails quick turns. Keep the projected plus
	# honest by moving the lens itself, including while running.
	var loose := 1.0 - aim_blend
	var lag := inertia * (0.24 + 0.16 * loose)
	optical_sway = (breath + stride * (1.0 + 0.38 * loose) - lag) * sway
	var step := Vector3(sin(gait) * 0.013, cos(gait * 2.0) * 0.010, sin(gait) * 0.010)
	var drift := Vector3(-inertia.x, inertia.y, 0.0) * 0.22
	var shake := Vector3(impulse_side * recoil * 0.085, -recoil * 0.15, recoil * 0.68 + stroke * 0.018) * motion
	# Bracing the camera near the eye limits physical travel. The optical
	# sway and shot direction still come from the same angular displacement.
	shake *= lerpf(1.0, 0.48, aim_blend)
	var shoulder := (aim_blend - aim_lag) * motion
	var seating := smoothstep(0.74, 0.77, reload_phase) * (1.0 - smoothstep(0.77, 0.825, reload_phase))
	shake += Vector3(seating * 0.017, -absf(shoulder) * 0.049, -seating * 0.015) * motion
	var base := HIP.lerp(AIM, aim_blend)
	var pose: Array = REST_POSE if reload_phase == 0.0 else sample_pose(CAMERA_KEYS, reload_phase)
	var carry := (step * carried_motion + drift) * sway + Vector3(breath.x, -breath.y, breath.y * 0.54) * 0.31 * sway
	frame.position = base + pose[0] + carry * lerpf(1.0, 0.50, aim_blend) + shake
	frame.rotation = Vector3(-0.061, -0.095, -0.035).lerp(Vector3.ZERO, aim_blend)
	frame.rotation += pose[1] + Vector3(recoil * 1.18, -recoil * impulse_side * 0.18, inertia.x * 0.35 * sway) * motion
	frame.rotation += Vector3(-optical_sway.y, -optical_sway.x, optical_sway.x * 0.36)
	frame.rotation.z += (0.13 * shoulder + 0.016 * stroke * impulse_side - 0.032 * seating) * motion
	# Pivot at the LCD while sighting so a shutter stroke cannot kick it off center.
	frame.position += (PANEL_CENTER - frame.basis * PANEL_CENTER) * aim_blend
	update_reload(reload_phase)
	if not is_equal_approx(last_curl, shutter_press):
		grip_release(shutter_press)
		last_curl = shutter_press
	pose_left_fingers(reload_phase)
	update_arms()
	if remaining != displayed_count or automatic != displayed_drive:
		displayed_count = remaining
		displayed_drive = automatic
		meter.text = "%s / %02d" % ["AUTO" if automatic else "SEMI", remaining]
		lcd_capacity.text = "SD %02d/30" % remaining
		lcd_capacity.modulate = Color("#ffc78b") if remaining <= 5 else Color("#d5f3e8")
	indicator.emission_energy_multiplier = lerpf(0.12, 2.5, flash)
	diffuser.emission_energy_multiplier = flash * 5.6


func update_reload(t: float) -> void:
	if t == 0.0:
		left_hand.transform = Transform3D(Basis.from_euler(SUPPORT_ROTATION), SUPPORT)
		card_door.rotation.y = 0.0
		card.hide()
		return
	var support := sample_pose(SUPPORT_KEYS, t)
	left_hand.transform = Transform3D(Basis.from_euler(support[1]), support[0])
	var door_open := smoothstep(0.139, 0.185, t) * (1.0 - smoothstep(0.821, 0.865, t))
	var latch_bounce := sin(smoothstep(0.181, 0.234, t) * TAU) * 0.09 * (1.0 - smoothstep(0.215, 0.24, t))
	card_door.rotation.y = door_open * 1.94 + latch_bounce
	card.visible = (t >= 0.217 and t < DROP_PHASE) or (t >= 0.562 and t < 0.786)
	if t < DROP_PHASE:
		var spring := smoothstep(0.217, 0.250, t)
		var pull := smoothstep(0.255, DROP_PHASE, t)
		card.position = CARD_SLOT.lerp(CARD_RELEASE, spring * 0.31 + pull * 0.69)
		card.rotation = RELEASE_ROTATION * smoothstep(0.275, 0.364, t)
	elif t >= 0.562:
		var approach := smoothstep(0.562, 0.677, t)
		var insertion := smoothstep(0.728, 0.781, t)
		card.position = CARD_RELEASE.lerp(CARD_SLOT, insertion)
		card.position += Vector3(-0.137, -0.224, 0.146) * (1.0 - approach)
		# Present the label upright, then roll the contact edge into the slot.
		var roll := 1.0 - smoothstep(0.669, 0.731, t)
		card.rotation = Vector3(-0.19, -0.73, 1.24) * roll
		card.position.y += sin(approach * PI) * 0.095
		card.position.z += sin(approach * PI) * 0.075


func grip_release(pressure: float) -> void:
	# The index leads the stroke. The other fingers tighten against the lower grip.
	curl_hand(0, [0.53 + pressure * 0.088, 0.65 + pressure * 0.026,
		0.69 + pressure * 0.018, 0.72 + pressure * 0.012, 0.32 + pressure * 0.04])


func pose_left_fingers(t: float) -> void:
	if t == 0.0 and gripping:
		return
	gripping = t == 0.0
	var unlatch := smoothstep(0.10, 0.15, t) * (1.0 - smoothstep(0.192, 0.236, t))
	var close := smoothstep(0.783, 0.831, t) * (1.0 - smoothstep(0.852, 0.895, t))
	var latch_weight := maxf(unlatch, close)
	var remove_card := smoothstep(0.204, 0.252, t) * (1.0 - smoothstep(0.359, DROP_PHASE, t))
	var insert_card := smoothstep(0.486, 0.562, t) * (1.0 - smoothstep(0.768, 0.787, t))
	var pinch := maxf(remove_card, insert_card)
	var release := smoothstep(0.349, 0.393, t) * (1.0 - smoothstep(0.456, 0.55, t))
	var curls: Array[float] = []
	for i in range(FINGERS.size()):
		# Uncurl from index to little finger, then close in reverse order.
		var lag: float = [0.0, 0.008, 0.016, 0.022, 0.003][i]
		var reach := smoothstep(0.012 + lag, 0.083 + lag, t) * (1.0 - smoothstep(0.096, 0.13, t))
		var return_open := smoothstep(0.854, 0.914, t) * (1.0 - smoothstep(0.94 - lag, 1.0 - lag, t))
		var bend := lerpf(GRIP[i], RELEASE_HAND[i], maxf(reach, return_open))
		bend = lerpf(bend, LATCH_HAND[i], latch_weight)
		bend = lerpf(bend, RELEASE_HAND[i], release)
		curls.append(lerpf(bend, PINCH[i], pinch))
	curl_hand(1, curls)
	if latch_weight > 0.0:
		var button := card_door.to_global(Vector3(-0.008, 0.010, -0.039))
		move_left_wrist(button - fingertip("index", 0.024), latch_weight)
	if pinch > 0.0 and card.visible:
		var contacts := fingertip("index", 0.024).lerp(fingertip("thumb", 0.021), 0.92)
		var card_edge := card.to_global(Vector3(-0.032, -0.007, 0.0))
		move_left_wrist(card_edge + card.global_basis.z * 0.009 - contacts, pinch)
		# The pads straddle the label and contact side as the card rolls.
		place_pad("index", 0.024, card_edge - card.global_basis.z * 0.011, pinch)
		place_pad("thumb", 0.021, card_edge + card.global_basis.z * 0.012, pinch)


func place_pad(digit: String, length: float, target: Vector3, weight: float) -> void:
	# A short, bounded CCD pass over the authored curl only during contact.
	var rig := skeletons[1]
	var goal := rig.to_local(fingertip(digit, length).lerp(target, weight))
	var joints: Array = bones[1][digit]
	for iteration in 5:
		for i in [2, 1, 0]:
			var joint: int = joints[i]
			var tip: Vector3 = rig.get_bone_global_pose(joints[2]) * Vector3(0, length, 0)
			if tip.distance_squared_to(goal) < 0.00000225:
				return
			var pose := rig.get_bone_global_pose(joint)
			var local := pose.affine_inverse()
			var correction := Quaternion((local * tip).normalized(), (local * goal).normalized())
			var step := Quaternion.IDENTITY.slerp(correction, minf(0.62, 0.18 / maxf(0.001, correction.get_angle())))
			rig.set_bone_pose_rotation(joint, (rig.get_bone_pose_rotation(joint) * step).normalized())


func fingertip(digit: String, end_length: float) -> Vector3:
	var skeleton := skeletons[1]
	var joint: int = bones[1][digit][2]
	return skeleton.to_global(skeleton.get_bone_global_pose(joint) * Vector3(0.0, end_length, 0.0))


func move_left_wrist(correction: Vector3, weight: float) -> void:
	left_hand.position += frame.global_basis.inverse() * correction.limit_length(0.135) * weight


func update_arms() -> void:
	var right_shoulder := Vector3(0.33, -0.355, -0.21).lerp(Vector3(0.28, -0.39, -0.24), aim_blend)
	var left_shoulder := Vector3(-0.265, -0.35, -0.195).lerp(Vector3(-0.25, -0.39, -0.23), aim_blend)
	var cuff := Vector3(0.0, 0.0, 0.019)
	right_arm.pose(frame.transform * right_hand.transform * cuff, right_shoulder, Vector3(0.48, -1.0, 0.0))
	left_arm.pose(frame.transform * left_hand.transform * cuff, left_shoulder, Vector3(-0.74, -1.0, 0.0))


func curl_hand(slot: int, curls: Array) -> void:
	for digit_index in range(FINGERS.size()):
		var name: String = FINGERS[digit_index]
		var amount: float = curls[digit_index]
		var bend := [0.66, 1.33, 0.76] if name != "thumb" else [0.50, 0.58, 0.48]
		var splay: float = [-0.085, -0.028, 0.041, 0.096, -0.11][digit_index]
		var side := 1.0 if slot == 0 else -1.0
		var digit: Array = bones[slot][name]
		for i in range(3):
			var bone: int = digit[i]
			var rest: Quaternion = rests[slot][bone]
			var flex := Quaternion(Vector3.RIGHT, -amount * bend[i])
			if i == 0:
				flex = Quaternion(Vector3.BACK, side * splay * (1.03 - amount)) * flex
				if name == "thumb":
					# Oppose the thumb across the palm for the latch and SD card.
					var roll := 0.44 if slot == 0 else 0.39 + amount * 0.60
					flex = Quaternion(Vector3.UP, -side * roll) * flex
			skeletons[slot].set_bone_pose_rotation(bone, rest * flex)


func sample_pose(keys: Array, progress: float) -> Array:
	for i in range(1, keys.size()):
		var next: Array = keys[i]
		if progress > next[0]:
			continue
		var last: Array = keys[i - 1]
		var before: Array = keys[maxi(0, i - 2)]
		var after: Array = keys[mini(keys.size() - 1, i + 1)]
		var span: float = next[0] - last[0]
		var t := clampf((progress - last[0]) / span, 0.0, 1.0)
		var left: Vector3 = Vector3.ZERO
		var right: Vector3 = Vector3.ZERO
		if i > 1:
			left = (next[1] - before[1]) * (span * 0.56 / (next[0] - before[0]))
		if i < keys.size() - 1:
			right = (after[1] - last[1]) * (span * 0.56 / (after[0] - last[0]))
		var t2 := t * t
		var t3 := t2 * t
		var position: Vector3 = last[1] * (2.0 * t3 - 3.0 * t2 + 1.0) + left * (t3 - 2.0 * t2 + t)
		position += next[1] * (-2.0 * t3 + 3.0 * t2) + right * (t3 - t2)
		var qa := Quaternion.from_euler(last[2])
		var qb := Quaternion.from_euler(next[2])
		var rotation := qa.slerp(qb, smoother_rotation(t)).get_euler()
		return [position, rotation]
	return [keys[-1][1], keys[-1][2]]


func smoother_rotation(progress: float) -> float:
	return progress * progress * (3.0 - 2.0 * progress)
