extends Node3D

const CAMERA_MODEL = preload("res://art/equipment/relay_camera.glb")
const HAND_MODEL = preload("res://art/equipment/hand.glb")
const SLEEVE_MODEL = preload("res://art/equipment/sleeve.glb")
const LCD = preload("res://game/lcd.gdshader")
const BOLD = preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const HIP := Vector3(0.35, -0.218, -0.994)
const AIM := Vector3(0.046, -0.052, -0.710)
const RIGHT_GRIP := Vector3(0.189, -0.200, 0.158)
const SUPPORT := Vector3(-0.158, -0.190, 0.076)
const CARD_SLOT := Vector3(0.164, -0.036, 0.039)
const EMPTY_PINCH := [0.07, 0.78, 0.86, 0.94, 0.73]

# The left hand leaves its support grip, carries the first card below frame, and
# returns with a fresh card. Each ease begins at an authored contact pose.
const SUPPORT_KEYS := [
	[0.00, SUPPORT, Vector3(-0.56, -0.28, 2.18)],
	[0.12, Vector3(-0.101, -0.248, 0.172), Vector3(-0.42, 0.05, 1.92)],
	[0.26, Vector3(0.290, -0.115, 0.155), Vector3(-0.12, 0.95, 1.48)],
	[0.35, Vector3(0.355, -0.079, 0.133), Vector3(-0.04, 1.22, 1.27)],
	[0.44, Vector3(0.426, -0.072, 0.124), Vector3(0.12, 1.44, 1.07)],
	[0.56, Vector3(0.309, -0.347, 0.270), Vector3(0.37, 1.59, 0.74)],
	[0.66, Vector3(0.422, -0.188, 0.140), Vector3(0.17, 1.36, 1.02)],
	[0.74, Vector3(0.421, -0.080, 0.126), Vector3(-0.015, 1.32, 1.16)],
	[0.81, Vector3(0.316, -0.081, 0.125), Vector3(-0.08, 1.23, 1.22)],
	[0.88, Vector3(0.210, -0.135, 0.165), Vector3(-0.24, 0.79, 1.52)],
	[0.95, Vector3(-0.080, -0.259, 0.145), Vector3(-0.45, 0.04, 1.91)],
	[1.00, SUPPORT, Vector3(-0.56, -0.28, 2.18)]
]
const CAMERA_KEYS := [
	[0.00, Vector3.ZERO, Vector3.ZERO],
	[0.18, Vector3(-0.135, 0.116, 0.050), Vector3(0.24, -0.52, -0.38)],
	[0.42, Vector3(-0.166, 0.124, 0.067), Vector3(0.35, -0.62, -0.48)],
	[0.54, Vector3(-0.160, 0.092, 0.058), Vector3(0.32, -0.55, -0.43)],
	[0.70, Vector3(-0.170, 0.118, 0.065), Vector3(0.38, -0.64, -0.46)],
	[0.83, Vector3(-0.163, 0.105, 0.058), Vector3(0.28, -0.59, -0.42)],
	[0.92, Vector3(-0.047, -0.009, 0.015), Vector3(-0.07, -0.16, -0.14)],
	[1.00, Vector3.ZERO, Vector3.ZERO]
]

var frame: Node3D
var lens: Marker3D
var emitter: Marker3D
var card: Node3D
var card_door: Node3D
var drive_dial: Node3D
var meter: Label3D
var lcd: ShaderMaterial
var indicator: StandardMaterial3D
var diffuser: StandardMaterial3D
var right_hand: Node3D
var left_hand: Node3D
var right_sleeve: Node3D
var left_sleeve: Node3D
var skeletons: Array[Skeleton3D] = []
var rests: Array[Dictionary] = []
var bones: Array[Dictionary] = []
var gait := 0.0
var carried_motion := 0.0
var inertia := Vector2.ZERO
var aim_blend := 0.0
var kick := 0.0
var shutter_press := 0.0
var dial_angle := 0.0
var motion := 1.0


func _ready() -> void:
	frame = Node3D.new()
	frame.position = HIP
	add_child(frame)
	var model := CAMERA_MODEL.instantiate() as Node3D
	frame.add_child(model)
	set_view_layers(model)
	card = model.get_node("BlueCard")
	card.hide()
	card_door = model.get_node("CardDoor")
	drive_dial = model.get_node("DriveDial")
	lens = marker(Vector3(-0.018, 0.002, -0.372))
	emitter = marker(Vector3(-0.014, 0.245, -0.073))
	build_camera_display()
	build_indicator(model.get_node("FlashEmitter"))
	right_hand = build_hand(false)
	left_hand = build_hand(true)
	right_sleeve = SLEEVE_MODEL.instantiate()
	left_sleeve = SLEEVE_MODEL.instantiate()
	for sleeve in [right_sleeve, left_sleeve]:
		add_child(sleeve)
		set_view_layers(sleeve)
	right_hand.position = RIGHT_GRIP
	left_hand.position = SUPPORT
	add_fill(Vector3(-0.32, 0.05, -0.71), Color("#b0c9df"), 0.72)
	add_fill(Vector3(0.43, -0.01, -0.32), Color("#e3ccd1"), 0.43)
	add_fill(Vector3(0.05, -0.33, -0.25), Color("#dfc4b6"), 0.36)


func marker(pos: Vector3) -> Marker3D:
	var point := Marker3D.new()
	point.position = pos
	frame.add_child(point)
	return point


func build_hand(mirrored: bool) -> Node3D:
	var hand := HAND_MODEL.instantiate() as Node3D
	frame.add_child(hand)
	if mirrored:
		hand.scale.x = -1.0
	set_view_layers(hand)
	var skeleton := hand.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var rest := {}
	var names := {}
	for digit in ["index", "middle", "ring", "little", "thumb"]:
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
	panel.size = Vector2(0.216, 0.135)
	display.mesh = panel
	display.position = Vector3(-0.036, -0.002, 0.108)
	lcd = ShaderMaterial.new()
	lcd.shader = LCD
	display.material_override = lcd
	display.layers = 2
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(display)
	text_stamp(frame, "RELAY OPTICS", Vector3(-0.044, 0.080, 0.107), 57, 0.00048, Color("#a7b1ac"))
	text_stamp(frame, "A-30  FIELD CAMERA", Vector3(-0.042, -0.087, 0.089), 48, 0.00031, Color("#9baba9"))
	text_stamp(frame, "AF / C", Vector3(0.099, 0.079, 0.090), 38, 0.00023, Color("#a5b4b1"))
	text_stamp(frame, "LV", Vector3(0.110, -0.074, 0.090), 42, 0.00025, Color("#adbfb8"))
	text_stamp(frame, "OPTICAL", Vector3(-0.015, 0.247, 0.0115), 32, 0.00032, Color("#b1b3ad"))
	text_stamp(card, "SD  30", Vector3(-0.007, 0.002, 0.006), 63, 0.00037, Color("#e1f2f8"))
	meter = text_stamp(frame, "SEMI  /  30", Vector3(0.018, 0.115, 0.061), 56, 0.00042, Color("#aedccb"))
	meter.rotation.x = -PI * 0.5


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
	light.omni_range = 1.85
	light.omni_attenuation = 1.1
	add_child(light)


func set_view_layers(node: Node3D) -> void:
	for visual in node.find_children("*", "MeshInstance3D", true, false):
		visual.layers = 2
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node is MeshInstance3D:
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func on_capture() -> void:
	kick = 1.0
	shutter_press = 1.0


func update_pose(delta: float, pace: float, look: Vector2, aiming: bool, reload_phase: float, automatic: bool, remaining: int, flash: float) -> void:
	carried_motion = lerpf(carried_motion, pace, 1.0 - exp(-8.0 * delta))
	gait += delta * (5.15 + pace * 1.45)
	inertia = inertia.lerp(look.limit_length(0.12), 1.0 - exp(-13.0 * delta))
	aim_blend = lerpf(aim_blend, float(aiming), 1.0 - exp(-14.0 * delta))
	kick = move_toward(kick, 0.0, delta * 9.5)
	shutter_press = move_toward(shutter_press, 0.0, delta * 7.7)
	dial_angle = lerpf(dial_angle, -0.81 if automatic else 0.0, 1.0 - exp(-14.0 * delta))
	drive_dial.rotation.y = dial_angle
	var sway := motion * lerpf(1.0, 0.29, aim_blend)
	var step := Vector3(sin(gait) * 0.013, cos(gait * 2.0) * 0.010, sin(gait) * 0.010)
	var drift := Vector3(-inertia.x, inertia.y, 0.0) * 0.22
	var shake := Vector3(0, -kick * 0.007, kick * 0.012) * motion
	var base := HIP.lerp(AIM, aim_blend)
	var pose := sample_pose(CAMERA_KEYS, reload_phase)
	frame.position = base + pose[0] + (step * carried_motion + drift) * sway + shake
	frame.rotation = Vector3(-0.061, -0.095, -0.035).lerp(Vector3.ZERO, aim_blend)
	frame.rotation += pose[1] + Vector3(-kick * 0.036, 0.0, inertia.x * 0.35 * sway) * motion
	update_reload(reload_phase)
	curl_hand(0, [0.31 + (1.0 - reload_phase) * shutter_press * 0.42, 0.83, 0.90, 0.99, 0.50])
	var pinch_factor := smoothstep(0.10, 0.27, reload_phase) * (1.0 - smoothstep(0.83, 0.99, reload_phase))
	var left_curls: Array[float] = []
	var relaxed := [0.36, 0.49, 0.53, 0.49, 0.45]
	for i in range(5):
		left_curls.append(lerpf(relaxed[i], EMPTY_PINCH[i], pinch_factor))
	curl_hand(1, left_curls)
	update_arms()
	var text := "%s / %02d" % ["AUTO" if automatic else "SEMI", remaining]
	if meter.text != text:
		meter.text = text
	indicator.emission_energy_multiplier = lerpf(0.12, 2.5, flash)
	diffuser.emission_energy_multiplier = flash * 3.8


func update_reload(t: float) -> void:
	var support := sample_pose(SUPPORT_KEYS, t)
	left_hand.position = support[0]
	left_hand.rotation = support[1]
	right_hand.rotation = Vector3(0.35 - shutter_press * 0.08, 0.53, -1.01)
	var door_open := smoothstep(0.18, 0.32, t) * (1.0 - smoothstep(0.82, 0.88, t))
	card_door.rotation.y = -door_open * 1.86
	card.visible = t >= 0.29 and t < 0.81
	var exit_pos := CARD_SLOT + Vector3(0.151, -0.012, 0.004)
	if t < 0.49:
		card.position = CARD_SLOT.lerp(exit_pos, smoothstep(0.33, 0.44, t))
		card.position += Vector3(-0.041, -0.250, 0.158) * smoothstep(0.43, 0.55, t)
		card.rotation = Vector3(0.03, 0.24, -0.11) * smoothstep(0.35, 0.46, t)
	elif t >= 0.59:
		card.position = CARD_SLOT.lerp(exit_pos, 1.0 - smoothstep(0.72, 0.81, t))
		card.position += Vector3(0.041, -0.24, 0.123) * (1.0 - smoothstep(0.60, 0.72, t))
		card.rotation = Vector3(0.27, 0.25, 0.35) * (1.0 - smoothstep(0.61, 0.79, t))
	else:
		card.hide()


func update_arms() -> void:
	var right_attachment := Vector3(0.59, -0.59, -0.02).lerp(Vector3(0.34, -0.56, -0.05), aim_blend)
	var left_attachment := Vector3(-0.25, -0.57, -0.05).lerp(Vector3(-0.29, -0.53, -0.04), aim_blend)
	pose_sleeve(right_sleeve, right_hand, right_attachment)
	pose_sleeve(left_sleeve, left_hand, left_attachment)


func pose_sleeve(sleeve: Node3D, hand: Node3D, forearm: Vector3) -> void:
	sleeve.global_position = hand.to_global(Vector3(0, 0, 0.022))
	sleeve.look_at(to_global(forearm), global_basis.y)
	sleeve.scale.z = maxf(0.55, sleeve.position.distance_to(forearm) / 0.35)


func curl_hand(slot: int, curls: Array) -> void:
	var index := 0
	for name in ["index", "middle", "ring", "little", "thumb"]:
		var amount: float = curls[index]
		var bend := [0.72, 1.30, 0.83] if name != "thumb" else [0.33, 0.66, 0.47]
		var digit: Array = bones[slot][name]
		for i in range(3):
			var bone: int = digit[i]
			var rest: Quaternion = rests[slot][bone]
			var flex := Quaternion(Vector3.RIGHT, -amount * bend[i])
			skeletons[slot].set_bone_pose_rotation(bone, rest * flex)
		index += 1


func sample_pose(keys: Array, progress: float) -> Array:
	for index in range(1, keys.size()):
		var next: Array = keys[index]
		if progress <= next[0]:
			var last: Array = keys[index - 1]
			var progress_in_segment := smoothstep(last[0], next[0], progress)
			return [last[1].lerp(next[1], progress_in_segment), last[2].lerp(next[2], progress_in_segment)]
	return [keys[-1][1], keys[-1][2]]
