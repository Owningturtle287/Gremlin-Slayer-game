extends Node3D

const CREATURE_MODEL = preload("res://art/creatures/station_gremlin.glb")
const SURFACE = preload("res://game/gremlin_surface.gdshader")
const RELIEF = preload("res://art/creatures/hide_relief.webp")
const CALLS := [
	preload("res://art/creatures/rasping_laugh.ogg"),
	preload("res://art/creatures/crooked_cackle.ogg"),
	preload("res://art/creatures/throat_rattle.ogg"),
	preload("res://art/creatures/nose_click.ogg")
]
const CLAW_STEPS := [
	preload("res://art/audio/concrete_02.ogg"),
	preload("res://art/audio/concrete_04.ogg"),
	preload("res://art/audio/concrete_05.ogg")
]

class Leg:
	var thigh: Node3D
	var shin: Node3D
	var foot: Node3D
	var side: float
	var home: Vector3
	var plant: Vector3
	var previous: Vector3
	var destination: Vector3
	var plant_yaw: float
	var previous_yaw: float
	var target_yaw: float
	var progress := 1.0

	func _init(thigh_node: Node3D, shin_node: Node3D, foot_node: Node3D, handedness: float, yaw: float) -> void:
		thigh = thigh_node
		shin = shin_node
		foot = foot_node
		side = handedness
		home = Vector3(side * 0.155, 0.087, -0.004 + side * 0.02)
		plant = foot.global_position
		previous = plant
		destination = plant
		plant_yaw = yaw


var route: PackedVector3Array
var observer: Node3D
var route_index := 1
var random := RandomNumberGenerator.new()
var velocity := Vector3.ZERO
var hold := 3.2
var call_delay := 1.3
var blink_delay := 2.0
var blink := 0.0
var gait := 0.0
var elapsed := 0.0
var walking := 0.0
var curiosity := 0.0
var watch_yaw := 0.0
var strand := 0.0
var step_turn := 0
var step_duration := 0.33
var step_height := 0.081
var model: Node3D
var pelvis: Node3D
var chest: Node3D
var head: Node3D
var jaw: Node3D
var voice: AudioStreamPlayer3D
var claws: AudioStreamPlayer3D
var eyes: Array[Node3D] = []
var ears: Array[Node3D] = []
var arms: Array[Node3D] = []
var forearms: Array[Node3D] = []
var hands: Array[Node3D] = []
var legs: Array[Leg] = []
var pelvis_home: Vector3


func configure(points: PackedVector3Array, variation: int, size: float, first_call: float) -> void:
	route = points
	random.seed = variation
	strand = random.randf_range(0.0, TAU)
	position = route[0]
	rotation.y = -0.10 if position.x < 0.0 else 0.25
	scale = Vector3.ONE * size
	call_delay = first_call
	hold = first_call + 1.8


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model = CREATURE_MODEL.instantiate() as Node3D
	add_child(model)
	apply_materials()
	pelvis = model.find_child("Pelvis", true, false)
	chest = pelvis.get_node("Chest")
	head = chest.get_node("Head")
	jaw = head.get_node("Jaw")
	pelvis_home = pelvis.position
	for side in [-1.0, 1.0]:
		var suffix := "L" if side < 0.0 else "R"
		eyes.append(head.get_node("Eye" + suffix))
		ears.append(head.get_node("Ear" + suffix))
		var arm: Node3D = chest.get_node("Arm" + suffix)
		var forearm: Node3D = arm.get_node("Forearm" + suffix)
		arms.append(arm)
		forearms.append(forearm)
		hands.append(forearm.get_node("Hand" + suffix))
		var thigh: Node3D = pelvis.get_node("Leg" + suffix)
		var shin: Node3D = thigh.get_node("Shin" + suffix)
		legs.append(Leg.new(thigh, shin, shin.get_node("Foot" + suffix), side, rotation.y))
	var focus := Marker3D.new()
	focus.position = Vector3(0.0, 0.16, 0.12)
	head.add_child(focus)
	focus.add_to_group("photo_focus_targets")
	voice = AudioStreamPlayer3D.new()
	voice.name = "CreatureVoice"
	voice.position = Vector3(0.0, 0.11, 0.11)
	voice.unit_size = 4.5
	voice.max_distance = 19.0
	voice.attenuation_filter_cutoff_hz = 5200.0
	head.add_child(voice)
	claws = AudioStreamPlayer3D.new()
	claws.unit_size = 3.2
	claws.max_distance = 11.0
	add_child(claws)
	set_volume(0.8)


func apply_materials() -> void:
	var materials := {}
	var names := ["Gremlin Hide", "Gremlin Ear", "Gremlin Iris"]
	for index in range(names.size()):
		var material := ShaderMaterial.new()
		material.shader = SURFACE
		material.set_shader_parameter("relief", RELIEF)
		material.set_shader_parameter("surface_kind", index)
		materials[names[index]] = material
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var visual := node as MeshInstance3D
		visual.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for surface in range(visual.mesh.get_surface_count()):
			var original := visual.mesh.surface_get_material(surface)
			if materials.has(original.resource_name):
				visual.set_surface_override_material(surface, materials[original.resource_name])


func _exit_tree() -> void:
	voice.stop()
	claws.stop()


func set_active(enabled: bool) -> void:
	set_process(enabled)
	voice.stream_paused = not enabled
	claws.stream_paused = not enabled


func set_volume(level: float) -> void:
	var gain := linear_to_db(maxf(level, 0.0001))
	voice.volume_db = gain - 5.5
	claws.volume_db = gain - 19.0


func _process(delta: float) -> void:
	delta = minf(delta, 0.075)
	elapsed += delta
	var toward := observer.global_position - global_position if is_instance_valid(observer) else Vector3.FORWARD * 30.0
	toward.y = 0.0
	var distance := toward.length()
	hold -= delta
	update_route(toward, distance, delta)
	update_voice(distance, delta)
	update_body(toward, distance, delta)
	update_feet(delta)


func update_route(toward: Vector3, distance: float, delta: float) -> void:
	var destination := route[route_index]
	var travel := destination - position
	var intent := Vector3.ZERO
	if hold <= 0.0:
		if travel.length_squared() < 0.10:
			route_index = (route_index + 1) % route.size()
			hold = random.randf_range(0.85, 2.8)
		else:
			intent = travel.normalized() * (0.80 + 0.16 * sin(elapsed * 2.12 + strand))
	# When crowded, yield laterally out of the player's path within the clear patrol area.
	if distance < 1.3 and distance > 0.03:
		var away := toward / distance
		var retreat := position - away * 0.52
		var bound := Rect2(-2.15, -10.92, 4.30, 12.72)
		if position.z < -10.92:
			bound = Rect2(-3.85, -18.57, 7.70, 7.67)
		if bound.has_point(Vector2(retreat.x, retreat.z)):
			intent = -away * 1.13
		else:
			intent = Vector3.ZERO
	velocity = velocity.move_toward(intent, delta * 3.6)
	position += velocity * delta
	var move_weight := smoothstep(0.1, 0.68, velocity.length())
	walking = lerpf(walking, move_weight, 1.0 - exp(-8.0 * delta))
	var heading := velocity if velocity.length() > 0.27 else toward
	if heading.length_squared() > 0.006 and (distance < 13.0 or walking > 0.1):
		var desired := atan2(heading.x, heading.z)
		rotation.y += clampf(angle_difference(rotation.y, desired), -delta * 2.65, delta * 2.65)


func update_voice(distance: float, delta: float) -> void:
	if distance > 16.0:
		return
	call_delay -= delta
	if call_delay > 0.0 or voice.playing:
		return
	voice.stream = CALLS[0] if elapsed < 4.5 else CALLS[random.randi_range(0, CALLS.size() - 1)]
	voice.pitch_scale = random.randf_range(0.88, 1.10)
	if DisplayServer.get_name() != "headless":
		voice.play()
	call_delay = random.randf_range(6.8, 12.7)


func update_body(toward: Vector3, distance: float, delta: float) -> void:
	var exp_smoothing := 1.0 - exp(-7.0 * delta)
	curiosity = lerpf(curiosity, (1.0 - smoothstep(2.2, 11.0, distance)) * (1.0 - walking * 0.75), exp_smoothing)
	var glance := clampf(angle_difference(rotation.y, atan2(toward.x, toward.z)), -0.68, 0.68)
	watch_yaw = lerpf(watch_yaw, glance, exp_smoothing)
	var twitches := pow(maxf(0.0, sin(elapsed * 1.31 + strand)), 16.0)
	var inhale := sin(elapsed * 3.6 + strand)
	var vocal := 0.0
	if voice.playing:
		var age := voice.get_playback_position()
		vocal = pow(maxf(0.0, sin((age + 0.014) * (29.0 if voice.stream in [CALLS[0], CALLS[1]] else 11.0))), 0.72)
	gait += delta * velocity.length() * 12.8
	pelvis.position = pelvis_home
	pelvis.position.y += cos(gait * 2.0) * 0.017 * walking - 0.032 + inhale * 0.003
	pelvis.position.x += sin(gait) * walking * 0.022
	pelvis.rotation.z = sin(gait) * walking * 0.038
	chest.rotation = Vector3(0.09 + 0.065 * walking + 0.026 * inhale - vocal * 0.032,
		0.091 * sin(gait) * walking, -0.046 * sin(gait) * walking)
	head.rotation = Vector3(-0.09 - 0.09 * curiosity + 0.065 * vocal + cos(gait * 2.0) * walking * 0.038,
		watch_yaw * (curiosity * 0.87 + 0.16) + twitches * 0.098,
		sin(elapsed * 1.9 + strand) * 0.07 + curiosity * 0.13 + twitches * 0.09)
	jaw.rotation.x = 0.045 + 0.017 * inhale + vocal * 0.22
	blink_delay -= delta
	if blink_delay <= 0.0:
		blink = 0.16
		blink_delay = random.randf_range(2.2, 6.2)
	blink = maxf(0.0, blink - delta)
	for i in range(eyes.size()):
		var side := legs[i].side
		eyes[i].scale.y = 1.0 - 0.92 * sin(blink / 0.16 * PI)
		ears[i].rotation = Vector3(0.08 * sin(elapsed * 5.0 + side) + vocal * 0.10,
			side * (-0.09 * walking + 0.19 * twitches), side * (0.075 * twitches + 0.07 * inhale))
		arms[i].rotation = Vector3(sin(gait + i * PI) * walking * 0.34 + 0.07 * vocal,
			side * (0.055 + walking * 0.10), -side * (0.054 + 0.035 * inhale))
		forearms[i].rotation.x = -0.085 - 0.12 * walking - sin(gait + i * PI) * walking * 0.13
		hands[i].rotation.x = sin(gait + i * PI + 0.4) * walking * 0.13 - twitches * 0.095


func update_feet(delta: float) -> void:
	var stride := Vector3(velocity.x, 0.0, velocity.z) * 0.12
	var step_ongoing := false
	for leg in legs:
		if leg.progress < 1.0:
			leg.progress = minf(1.0, leg.progress + delta / step_duration)
			var blend := smoothstep(0.0, 1.0, leg.progress)
			leg.plant = leg.previous.lerp(leg.destination, blend)
			leg.plant.y += sin(PI * leg.progress) * step_height
			leg.plant_yaw = lerp_angle(leg.previous_yaw, leg.target_yaw, blend)
			step_ongoing = true
			if leg.progress >= 1.0 and walking > 0.2 and DisplayServer.get_name() != "headless":
				claws.global_position = leg.plant
				claws.stream = CLAW_STEPS[random.randi_range(0, CLAW_STEPS.size() - 1)]
				claws.pitch_scale = 1.2 + walking * 0.13
				claws.play()
	if not step_ongoing:
		var leg := legs[step_turn]
		var other := legs[1 - step_turn]
		var target := to_global(leg.home) + stride
		var other_target := to_global(other.home) + stride
		if other.plant.distance_to(other_target) > leg.plant.distance_to(target) + 0.099:
			leg = other
			target = other_target
		if leg.plant.distance_to(target) > lerpf(0.10, 0.18, walking):
			leg.previous = leg.plant
			leg.destination = target
			leg.previous_yaw = leg.plant_yaw
			leg.target_yaw = rotation.y - leg.side * 0.115
			leg.progress = 0.0
			step_turn = 1 - legs.find(leg)
			step_duration = lerpf(0.36, 0.26, walking)
			step_height = lerpf(0.051, 0.091, walking)
	for leg in legs:
		plant_leg(leg)


func plant_leg(leg: Leg) -> void:
	var hip := to_local(leg.thigh.global_position)
	var reach := to_local(leg.plant) - hip
	var axis := reach.normalized()
	var upper_length := leg.shin.position.length()
	var lower_length := leg.foot.position.length()
	var span := clampf(reach.length(), 0.025, upper_length + lower_length - 0.003)
	var knee_forward := Vector3(0.16 * leg.side, 0.0, 1.0)
	var pole := (knee_forward - axis * knee_forward.dot(axis)).normalized()
	var along := (upper_length * upper_length - lower_length * lower_length + span * span) / (2.0 * span)
	var bend := sqrt(maxf(0.0, upper_length * upper_length - along * along))
	var knee := to_global(hip + axis * along + pole * bend)
	var ankle := to_global(hip + axis * span)
	turn_joint(leg.thigh, leg.shin.position, knee)
	turn_joint(leg.shin, leg.foot.position, ankle)
	var toe_roll := sin(leg.progress * TAU) * 0.20
	leg.foot.basis = leg.shin.global_basis.orthonormalized().inverse() * Basis(Vector3.UP, leg.plant_yaw) * Basis(Vector3.RIGHT, toe_roll)


func turn_joint(joint: Node3D, rest_direction: Vector3, target: Vector3) -> void:
	var direction := joint.get_parent_node_3d().to_local(target) - joint.position
	joint.basis = Basis(Quaternion(rest_direction.normalized(), direction.normalized()))
