extends CharacterBody3D

signal strike(damage: int)

enum State { HUNT, COIL, STRIKE, RECOVER, FALL }
const FALL_TIME := 0.64

const CREATURE_MODEL = preload("res://art/creatures/station_gremlin.glb")
const SURFACE = preload("res://game/gremlin_surface.gdshader")
const BOUNCE = preload("res://art/station_bounce.png")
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

static var skins := {}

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


var observer: Node3D
var station: Node3D
var pack: Array
var random := RandomNumberGenerator.new()
var focus: Marker3D
var state := State.HUNT
var age := 0.0
var death_time := 0.0
var fall_origin := Vector3.ZERO
var path_delay := 0.0
var waypoint := Vector3.ZERO
var run_speed := 1.0
var leap := false
var attack_axis := Vector3.ZERO
var attacking_side := 1.0
var dealt := false
var windup := 0.0
var extension := 0.0
var air := 0.0
var rage := 0.0
var pose_delay := 0.0
var jump_origin := Vector3.ZERO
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


func configure(point: Vector3, variation: int, size: float, pressure: float) -> void:
	random.seed = variation
	strand = random.randf_range(0.0, TAU)
	position = point
	var target := observer.global_position - point
	rotation.y = atan2(target.x, target.z)
	scale = Vector3.ONE * size
	call_delay = random.randf_range(0.35, 1.3)
	run_speed = random.randf_range(1.32, 1.65) + pressure * 0.83
	rage = pressure
	attacking_side = -1.0 if random.randf() < 0.5 else 1.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = 1
	var hull := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.42
	hull.shape = sphere
	hull.position.y = 0.56
	add_child(hull)
	model = CREATURE_MODEL.instantiate() as Node3D
	add_child(model)
	pelvis = model.find_child("Pelvis", true, false)
	chest = pelvis.get_node("Chest")
	head = chest.get_node("Head")
	jaw = head.get_node("Jaw")
	apply_materials()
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
	focus = Marker3D.new()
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
	var names := ["Gremlin Hide", "Gremlin Ear", "Gremlin Iris"]
	for index in range(names.size()):
		if skins.has(names[index]):
			continue
		var material := ShaderMaterial.new()
		material.shader = SURFACE
		material.set_shader_parameter("bounce_atlas", BOUNCE)
		material.set_shader_parameter("relief", RELIEF)
		material.set_shader_parameter("surface_kind", index)
		skins[names[index]] = material
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var visual := node as MeshInstance3D
		visual.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		visual.lod_bias = 0.68
		if visual.get_parent() == head or visual.get_parent() == jaw:
			visual.lod_bias = 1.18
		for surface in range(visual.mesh.get_surface_count()):
			var original := visual.mesh.surface_get_material(surface)
			if skins.has(original.resource_name):
				visual.set_surface_override_material(surface, skins[original.resource_name])


func _exit_tree() -> void:
	voice.stop()
	claws.stop()


func set_active(enabled: bool) -> void:
	set_physics_process(enabled)
	voice.stream_paused = not enabled
	claws.stream_paused = not enabled


func set_volume(level: float) -> void:
	var gain := linear_to_db(maxf(level, 0.0001))
	voice.volume_db = gain - 5.5
	claws.volume_db = gain - 19.0


func _physics_process(delta: float) -> void:
	elapsed += delta
	age += delta
	if state == State.FALL:
		death_time += delta
		var fall := smoothstep(0.0, 0.43, death_time)
		pelvis.rotation.x = -1.48 * fall
		pelvis.position = fall_origin.lerp(Vector3(0.0, 0.165, -0.18), fall)
		chest.rotation.y = attacking_side * fall * 0.34
		jaw.rotation.x = 0.31 * (1.0 - fall)
		model.scale = Vector3.ONE * maxf(0.001, 1.0 - smoothstep(0.4, FALL_TIME, death_time))
		return
	var toward := observer.global_position - global_position
	toward.y = 0.0
	var distance := toward.length()
	update_hunt(toward, distance, delta)
	update_voice(distance, delta)
	# Keep movement and strike timing at physics rate. Distant skeletons
	# only need a new pose every third tick.
	pose_delay += delta
	if distance > 9.0 and pose_delay < 0.049:
		return
	update_body(toward, distance, pose_delay)
	update_feet(pose_delay)
	pose_delay = 0.0


func collapse() -> void:
	state = State.FALL
	fall_origin = pelvis.position
	focus.remove_from_group("photo_focus_targets")
	voice.stop()
	claws.stop()
	velocity = Vector3.ZERO


func update_hunt(toward: Vector3, distance: float, delta: float) -> void:
	var axis := toward.normalized()
	var intent := Vector3.ZERO
	var heading := axis
	var acceleration := 10.0
	match state:
		State.HUNT:
			path_delay -= delta
			if path_delay <= 0.0:
				waypoint = station.paths.waypoint(position, observer.global_position)
				path_delay = random.randf_range(0.12, 0.24)
			var travel := waypoint - position
			if travel.length_squared() < 0.055:
				path_delay = 0.0
			heading = travel.normalized() if distance > 1.35 else axis
			var weave := sin(elapsed * 3.3 + strand) * smoothstep(1.7, 4.0, distance)
			intent = heading * run_speed + heading.cross(Vector3.UP) * weave * 0.48
			for other in pack:
				if other != self:
					var offset: Vector3 = position - other.position
					var gap := offset.length()
					if gap < 0.82:
						intent += offset.normalized() * (0.82 - gap) * 3.8
			if distance < 2.35 and (distance < 1.15 or sin(strand + elapsed * 3.2) > 0.25):
				var start := global_position + Vector3.UP * 0.5
				var ray := PhysicsRayQueryParameters3D.create(start, start + toward, 1, [observer.get_rid()])
				if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					leap = distance > 1.15
					attack_axis = axis
					attacking_side *= -1.0
					state = State.COIL
					age = 0.0
					dealt = false
					voice.stream = CALLS[2 if leap else 3]
					voice.pitch_scale = 1.13
					if DisplayServer.get_name() != "headless":
						voice.play()
		State.COIL:
			var preparation := (0.49 if leap else 0.36) - rage * 0.085
			windup = smoothstep(0.0, preparation, age)
			heading = attack_axis
			if age >= preparation:
				state = State.STRIKE
				age = 0.0
				jump_origin = position
		State.STRIKE:
			var phase := minf(1.0, age / (0.39 if leap else 0.255))
			heading = attack_axis
			windup = 1.0 - smoothstep(0.0, 0.49, phase)
			extension = smoothstep(0.0, 0.46, phase) * (1.0 - 0.42 * smoothstep(0.64, 1.0, phase))
			air = 4.0 * phase * (1.0 - phase) if leap else 0.0
			acceleration = 90.0
			var speed := 5.2 if leap else 1.65
			if (position - jump_origin).dot(attack_axis) < (1.74 if leap else 0.29):
				intent = attack_axis * speed
			if not dealt and phase >= 0.39 and phase < 0.86 and distance < 1.12 and axis.dot(attack_axis) > 0.48:
				dealt = true
				strike.emit(22 if leap else 16)
			if phase >= 1.0:
				state = State.RECOVER
				age = 0.0
		State.RECOVER:
			extension = move_toward(extension, 0.0, delta * 2.45)
			intent = -attack_axis * 0.72 if age < 0.29 else Vector3.ZERO
			if age >= 0.78 - rage * 0.21:
				state = State.HUNT
				path_delay = 0.0
				age = 0.0
	velocity = velocity.move_toward(intent, acceleration * delta)
	move_and_slide()
	# Leaps are posed above a grounded hull. A jumping player touching
	# the hull should never drag it up or push it under the level.
	position.y = 0.0
	velocity.y = 0.0
	var speed := get_position_delta().length() / delta
	walking = lerpf(walking, smoothstep(0.1, 1.15, speed), 1.0 - exp(-12.0 * delta))
	if heading.length_squared() > 0.001:
		rotation.y = rotate_toward(rotation.y, atan2(heading.x, heading.z), delta * 7.4)


func update_voice(distance: float, delta: float) -> void:
	if distance > 16.0 or state != State.HUNT:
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
		var voice_age := voice.get_playback_position()
		vocal = pow(maxf(0.0, sin((voice_age + 0.014) * (29.0 if voice.stream in [CALLS[0], CALLS[1]] else 11.0))), 0.72)
	gait += delta * velocity.length() * 10.8
	pelvis.position = pelvis_home
	pelvis.position.y += cos(gait * 2.0) * 0.017 * walking - 0.032 + inhale * 0.003
	pelvis.position.y += -0.089 * windup + 0.50 * air - 0.055 * walking
	pelvis.position.x += sin(gait) * walking * 0.022
	pelvis.rotation.z = sin(gait) * walking * 0.038
	chest.rotation = Vector3(0.09 + 0.065 * walking + 0.026 * inhale - vocal * 0.032,
		0.091 * sin(gait) * walking, -0.046 * sin(gait) * walking)
	head.rotation = Vector3(-0.09 - 0.09 * curiosity + 0.065 * vocal + cos(gait * 2.0) * walking * 0.038,
		watch_yaw * (curiosity * 0.87 + 0.16) + twitches * 0.098,
		sin(elapsed * 1.9 + strand) * 0.07 + curiosity * 0.13 + twitches * 0.09)
	var twist := attacking_side * (windup * 0.40 - extension * 0.55)
	chest.rotation += Vector3(0.16 + 0.22 * windup + 0.12 * extension, twist, -twist * 0.32)
	head.rotation += Vector3(-0.24 - windup * 0.26 - extension * 0.23, -twist * 0.72, twist * 0.26)
	jaw.rotation.x = 0.068 + 0.017 * inhale + vocal * 0.22 + windup * 0.20 + extension * 0.40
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
		var reach := 1.0 if leap or side == attacking_side else 0.16
		arms[i].rotation += Vector3(0.39 * windup - 1.96 * extension, -side * extension * 0.56, side * windup * 0.68) * reach
		forearms[i].rotation.x -= (0.84 * windup + 0.25 * extension) * reach
		hands[i].rotation = Vector3(sin(gait + i * PI + 0.4) * walking * 0.13 - twitches * 0.095,
			side * reach * extension * 0.58, side * windup * 0.28)
		ears[i].rotation.y += side * (0.46 * windup - 0.32 * extension)


func update_feet(delta: float) -> void:
	var stride := velocity.limit_length(2.4) * 0.085
	if state == State.STRIKE and leap:
		for leg in legs:
			leg.progress = 1.0
			leg.plant = to_global(leg.home + Vector3(0, air * 0.65, -air * (0.26 + leg.side * 0.12)))
			leg.plant_yaw = rotation.y
			plant_leg(leg)
		return
	var step_ongoing := false
	for leg in legs:
		if leg.progress < 1.0:
			leg.progress = minf(1.0, leg.progress + delta / step_duration)
			var blend := smoothstep(0.0, 1.0, leg.progress)
			leg.plant = leg.previous.lerp(leg.destination, blend)
			leg.plant.y += sin(PI * leg.progress) * step_height
			leg.plant_yaw = lerp_angle(leg.previous_yaw, leg.target_yaw, blend)
			step_ongoing = true
			if leg.progress >= 1.0 and position.distance_squared_to(observer.position) < 49.0 and walking > 0.2 and DisplayServer.get_name() != "headless":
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
		if leg.plant.distance_to(target) > lerpf(0.076, 0.118, walking):
			leg.previous = leg.plant
			leg.destination = target
			leg.previous_yaw = leg.plant_yaw
			leg.target_yaw = rotation.y - leg.side * 0.115
			leg.progress = 0.0
			step_turn = 1 - legs.find(leg)
			step_duration = clampf(0.245 / maxf(velocity.length(), 0.7), 0.095, 0.30)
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
