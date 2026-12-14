extends CharacterBody3D

signal strike(damage: int)

enum State { HUNT, COIL, STRIKE, RECOVER, FALL, EMERGE }
enum Fall { ARCH, BUCKLE, SPIN }
enum Pace { PROWL, LOPE, RUSH }
enum Move { CLOSE, CUT, CHECK, BURST }
const FALL_TIME := 2.56
const FLASH_HEALTH := 300.0
const EFFECTS = preload("res://game/flash_effects.gd")
const VOICES = preload("res://game/voice_envelopes.gd")
const DUCT = preload("res://game/duct.gd")
const TOUCHDOWN = preload("res://art/audio/touchdown.ogg")
const IGNITION = preload("res://art/creatures/ignition.ogg")

const CREATURE_MODEL = preload("res://art/creatures/station_gremlin.glb")
const SURFACE = preload("res://game/gremlin_surface.gdshader")
const BOUNCE = preload("res://art/station_bounce.png")
const RELIEF = preload("res://art/creatures/hide_relief.webp")
const CLAW_STEPS := [
	preload("res://art/audio/talon_01.ogg"),
	preload("res://art/audio/talon_02.ogg"),
	preload("res://art/audio/talon_03.ogg")
]

static var skins := {}

# Limbs share a distance-based gait clock but have individual stance windows.
# Once a limb touches down its contact stays in world space until push-off.
class Contact:
	var plant: Vector3
	var previous: Vector3
	var plant_yaw: float
	var previous_yaw: float
	var progress := 1.0


class Leg extends Contact:
	var thigh: Node3D
	var shin: Node3D
	var foot: Node3D
	var side: float
	var home: Vector3
	var palm := Contact.new()

	func _init(thigh_node: Node3D, shin_node: Node3D, foot_node: Node3D, handedness: float, yaw: float) -> void:
		thigh = thigh_node
		shin = shin_node
		foot = foot_node
		side = handedness
		home = Vector3(side * 0.155, 0.087, -0.004 + side * 0.02)
		plant = foot.global_position
		previous = plant
		plant_yaw = yaw


var observer: CharacterBody3D
var station: Node3D
var pack: Array
var random := RandomNumberGenerator.new()
# AI and cosmetic events must not advance one another's random streams.
var hunt_rng := RandomNumberGenerator.new()
var pace := Pace.LOPE
var maneuver := Move.CLOSE
var move_time := 0.0
var cut_side := 1.0
var lead := 1.0
var intercept := false
var trigger_range := 1.0
var preparation := 0.4
var recovery := 0.7
var ground_speed := 0.0
var stride_length := 0.84
var stride_bias := 1.0
var on_hands := 0.0
var turn_lean := 0.0
var recoil := 0.0
var ear_velocity: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var ear_meshes: Array[MeshInstance3D] = []
var fold_index: Array[int] = []
var flick_time := 0.0
var look_time := 0.0
var head_target := 0.0
var head_tilt := 0.0
var focus: Marker3D
var state := State.HUNT
var age := 0.0
var duct: DUCT
var entry_yaw := 0.0
var touched_down := false
var health := FLASH_HEALTH
var effects: EFFECTS
var hit_reaction := 0.0
var hit_side := 1.0
var last_cry: AudioStream
var cry_time := 0.0
var last_call: AudioStream
var last_attack: AudioStream
var mouth_track := ""
var vocal_pitch := 1.0
var death_time := 0.0
var fall_origin := Vector3.ZERO
var fall_side := 1.0
var fall_drift := Vector3.ZERO
var fall_style := Fall.ARCH
var impact_time := .37
var fall_turn := 0.0
var fall_roll := 0.0
var landed := false
var last_step: PackedVector3Array = PackedVector3Array()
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
var shadow_meshes: Array[MeshInstance3D] = []
var shadowed := true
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
var model: Node3D
var pelvis: Node3D
var chest: Node3D
var head: Node3D
var jaw: Node3D
var voice: AudioStreamPlayer3D
var claws: AudioStreamPlayer3D
var voice_gain := 0.0
var acoustic_timer := 0.0
var obstructed := false
var occlusion := 0.0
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
	# Each throat has a consistent register. Keep all variation below unity.
	vocal_pitch = lerpf(0.926, 0.993, strand / TAU)
	position = point
	var target := observer.global_position - point
	rotation.y = atan2(target.x, target.z)
	scale = Vector3.ONE * size
	call_delay = random.randf_range(0.35, 1.3)
	hunt_rng.seed = variation
	var pick := hunt_rng.randf()
	if pick < 0.30:
		pace = Pace.PROWL
		run_speed = hunt_rng.randf_range(1.91, 2.20)
	elif pick < 0.76:
		pace = Pace.LOPE
		run_speed = hunt_rng.randf_range(2.39, 2.83)
	else:
		pace = Pace.RUSH
		run_speed = hunt_rng.randf_range(3.08, 3.58)
	run_speed += pressure * 0.62
	lead = -1.0 if hunt_rng.randf() < 0.5 else 1.0
	gait = hunt_rng.randf()
	stride_bias = hunt_rng.randf_range(0.93, 1.07)
	move_time = hunt_rng.randf_range(0.48, 1.0)
	trigger_range = hunt_rng.randf_range(1.72, 2.31) if hunt_rng.randf() < 0.69 else 1.06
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
		var ear: Node3D = head.get_node("Ear" + suffix)
		var membrane: MeshInstance3D = ear.get_node("Ear" + suffix + "_Sculpt")
		ears.append(ear)
		ear_meshes.append(membrane)
		fold_index.append(membrane.find_blend_shape_by_name("Fold"))
		var arm: Node3D = chest.get_node("Arm" + suffix)
		var forearm: Node3D = arm.get_node("Forearm" + suffix)
		arms.append(arm)
		forearms.append(forearm)
		hands.append(forearm.get_node("Hand" + suffix))
		var thigh: Node3D = pelvis.get_node("Leg" + suffix)
		var shin: Node3D = thigh.get_node("Shin" + suffix)
		legs.append(Leg.new(thigh, shin, shin.get_node("Foot" + suffix), side, rotation.y))
		legs.back().palm.plant = hands.back().global_position
		legs.back().palm.plant_yaw = rotation.y
	focus = Marker3D.new()
	focus.position = Vector3(0.0, 0.16, 0.12)
	head.add_child(focus)
	focus.add_to_group("photo_focus_targets")
	voice = AudioStreamPlayer3D.new()
	voice.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	voice.bus = &"Station"
	voice.name = "CreatureVoice"
	voice.position = Vector3(0.0, 0.11, 0.11)
	voice.unit_size = 4.5
	voice.max_distance = 19.0
	voice.attenuation_filter_cutoff_hz = 12000.0
	voice.attenuation_filter_db = -9.0
	voice.panning_strength = 1.15
	head.add_child(voice)
	claws = AudioStreamPlayer3D.new()
	claws.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	claws.bus = &"Station"
	claws.unit_size = 3.2
	claws.max_distance = 11.0
	add_child(claws)
	set_volume(0.8)


func enter_duct(vent: DUCT) -> void:
	duct = vent
	state = State.EMERGE
	focus.remove_from_group("photo_focus_targets")
	model.hide()
	# Clear the narrow side of a ceiling hatch before turning broadside.
	entry_yaw = snappedf(rotation.y, PI) if duct.overhead else duct.rotation.y
	update_entry(0.0)
	reset_physics_interpolation()


func exposed() -> bool:
	return state != State.EMERGE or focus.is_in_group("photo_focus_targets")


func update_entry(delta: float) -> void:
	# The doors and the rig read the same physics clock, including on pause.
	var t := duct.timer
	var drop_time := .64 if duct.overhead else .55
	var flight := clampf((t - DUCT.RELEASE) / drop_time, 0.0, 1.0)
	var reach := smoothstep(.19, .51, t)
	var crouch := 1.0 - smoothstep(.32, .64, t)
	var touchdown := t - DUCT.RELEASE - drop_time
	var absorption := sin(PI * clampf(touchdown / .19, 0.0, 1.0))
	var tuck := sin(PI * flight)
	var brace := crouch + absorption
	if duct.overhead:
		position = duct.landing
		position.y = (duct.position.y - .914 - .297*reach) * (1.0 - flight*flight)
	else:
		var runout := .19 + .71*reach + .99*flight
		position = duct.position + duct.outward*runout
		position.y = (duct.position.y - .455 + .11*flight) * (1.0 - flight*flight)
	var toward := observer.global_position - position
	var turn := smoothstep(.44 if duct.overhead else .18, .97, flight)
	rotation.y = lerp_angle(entry_yaw, atan2(toward.x,toward.z), turn)
	pelvis.position = pelvis_home + Vector3(.036*lead*tuck, -.037-.172*brace+.042*tuck, 0)
	pelvis.rotation = Vector3(0, .14*lead*tuck, -.13*lead*tuck)
	var pitch := .22 + .53*brace + .14*tuck
	chest.rotation = Vector3(pitch - .22*hit_reaction, -.25*lead*tuck, .12*lead*absorption)
	head.rotation = Vector3(-pitch + .32*crouch - .23*hit_reaction, .18*lead*tuck, -.19*lead*reach*crouch)
	jaw.rotation.x = .042 + .26*tuck + .31*mouth_opening()
	for i in legs.size():
		var leg := legs[i]
		var side := leg.side
		var trail := .84 + .16*side*lead
		pose_ear(i,delta,.48*crouch,.24*tuck-.33*absorption,.82*crouch+.48*absorption,0)
		var lift := .143*tuck*trail + (.43*crouch if duct.overhead else 0.0)
		leg.plant = to_global(leg.home + Vector3(side*.085*brace, lift, .16*side*lead*tuck))
		leg.plant_yaw = rotation.y + side*.18
		plant_leg(leg)
		pose_arm(i, 0.0)
		# The hands brace against the sill, swing out during the drop, and
		# take some of the weight as the knees compress on contact.
		var grip := Vector3(side*.47, .34 if not duct.overhead else .77, .42)
		var spread := Vector3(side*.75, .74+.31*trail, .34)
		var palm := grip.lerp(spread, smoothstep(.0,.4,flight))
		palm = palm.lerp(Vector3(side*.36,.235,.48), smoothstep(.5,1.0,flight))
		var weight := 1.0 - smoothstep(.058,.19,touchdown)
		guide_hand(i, to_global(palm), Basis(Vector3.UP,rotation.y)*Basis(Vector3.RIGHT,.42), weight)
		leg.palm.plant = hands[i].global_position
		leg.palm.plant_yaw = rotation.y
	# Show the compressed body behind the still-closed slats. Hold autofocus
	# and damage until the doors have cleared the lens-to-subject path.
	model.visible = t >= DUCT.RATTLE + .035
	var clearance := (focus.global_position - duct.position).dot(duct.outward)
	if not exposed() and t >= DUCT.RELEASE and clearance >= DUCT.DEPTH:
		focus.add_to_group("photo_focus_targets")
		if random.randf() < .67:
			play_voice(VOICES.CHATTER, false)
	if touchdown >= 0.0 and not touched_down:
		touched_down = true
		claws.stream = TOUCHDOWN
		claws.volume_db = voice_gain - 1.0
		claws.pitch_scale = vocal_pitch
		if DisplayServer.get_name() != "headless":
			claws.play()
	if touchdown >= .19:
		position = duct.landing
		duct = null
		state = State.HUNT
		age = 0.0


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
		if visual.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_meshes.append(visual)
		visual.lod_bias = 0.68
		if visual.get_parent() == head or visual.get_parent() == jaw:
			visual.lod_bias = 1.18
		for surface in range(visual.mesh.get_surface_count()):
			var original := visual.mesh.surface_get_material(surface)
			if skins.has(original.resource_name):
				visual.set_surface_override_material(surface, skins[original.resource_name])


func set_shadows(enabled: bool) -> void:
	if enabled == shadowed:
		return
	shadowed = enabled
	for mesh in shadow_meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _exit_tree() -> void:
	voice.stop()
	claws.stop()


func set_active(enabled: bool) -> void:
	set_physics_process(enabled)
	voice.stream_paused = not enabled
	claws.stream_paused = not enabled
	if effects and effects.thud:
		effects.thud.stream_paused = not enabled


func set_volume(level: float) -> void:
	var gain := linear_to_db(maxf(level, 0.0001))
	voice_gain = gain - 5.5
	if effects and effects.thud:
		effects.thud.volume_db = voice_gain - 4.0
	voice.volume_db = voice_gain - 7.0 * occlusion
	claws.volume_db = gain - (6.0 if state == State.FALL else 19.0)


func update_acoustics(delta: float) -> void:
	# Trace from the animated mouth to the listener, only for audible calls.
	# Filter the direct path before it excites the shared room reflections.
	acoustic_timer -= delta
	if acoustic_timer <= 0.0:
		acoustic_timer = 0.12
		var ray := PhysicsRayQueryParameters3D.create(voice.global_position,
			observer.camera.global_position, 1, [get_rid(), observer.get_rid()])
		obstructed = not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	var amount := move_toward(occlusion, float(obstructed), delta * 8.0)
	if amount == occlusion:
		return
	occlusion = amount
	voice.volume_db = voice_gain - 7.0 * occlusion
	voice.attenuation_filter_cutoff_hz = lerpf(12000.0, 1550.0, occlusion)
	voice.attenuation_filter_db = lerpf(-9.0, -30.0, occlusion)


func _physics_process(delta: float) -> void:
	elapsed += delta
	age += delta
	if voice.playing:
		update_acoustics(delta)
	cry_time = maxf(0.0, cry_time - delta)
	if state == State.FALL:
		update_fall(delta)
		effects.advance(delta, self)
		return
	if effects:
		effects.advance(delta, self)
	hit_reaction *= exp(-10.0 * delta)
	if state == State.EMERGE:
		update_entry(delta)
		return
	var toward := observer.global_position - global_position
	toward.y = 0.0
	var distance := toward.length()
	update_hunt(toward, distance, delta)
	update_voice(distance, delta)
	# Hysteresis avoids rebuilding the shadow casters at the edge of the
	# light budget. Keep nearby and attacking gremlins at full pose rate.
	var reach := 11.0 if observer.equipment.quality == 2 else 8.0
	set_shadows(distance < (reach + 1.0 if shadowed else reach))
	pose_delay += delta
	if state == State.HUNT and distance > 6.0 and elapsed > delta and hit_reaction < 0.06 and not voice.playing:
		var interval := 0.049 if distance > 13.0 else 0.032
		# A distant subject can still fill the center of the raised LCD.
		if pose_delay < interval and not (observer.equipment.aiming and observer.equipment.sensor.is_position_in_frustum(focus.global_position)):
			return
	update_body(toward, distance, pose_delay)
	update_limbs()
	pose_delay = 0.0


func ensure_effects() -> void:
	if not effects:
		effects = EFFECTS.new()
		add_child(effects)


func receive_flash(damage: float, point: Vector3) -> bool:
	if state == State.FALL or not exposed() or damage <= 0.0:
		return false
	health = maxf(0.0, health - damage)
	ensure_effects()
	effects.hit(point, damage)
	hit_side = signf(to_local(point).x)
	if health <= 0.0:
		collapse()
		return true
	# A burst can hit every 100 ms. Let the current cry finish its attack
	# instead of stuttering the first syllable or layering six simultaneous voices.
	if cry_time <= 0.0:
		screech(false)
	# Briefly recoil without resetting the strike clock or steering the lunge.
	hit_reaction = clampf(damage / 100.0, 0.15, 1.0)
	blink = 0.13
	return false


func collapse() -> void:
	if state == State.FALL:
		return
	health = 0.0
	var lunging := state == State.STRIKE and leap
	# Rebase the rig onto the floor without moving a single joint. A lethal
	# airborne exposure carries its remaining height through the fall.
	var height := position.y if state == State.EMERGE else 0.0
	if height > 0.0:
		position.y = 0.0
		pelvis.position.y += height / scale.y
	duct = null
	state = State.FALL
	fall_origin = pelvis.position
	for leg in legs:
		last_step.append(to_local(leg.foot.global_position))
	fall_side = -hit_side if absf(hit_side) > .01 else lead
	fall_style = random.randi_range(Fall.ARCH, Fall.SPIN)
	if lunging and random.randf() < .65:
		fall_style = Fall.BUCKLE
	impact_time = maxf(random.randf_range(.325,.395), sqrt(height * .145))
	fall_turn = fall_side * random.randf_range(.09,.44)
	fall_roll = random.randf_range(.10,.31) * fall_side
	var forward := 1.0 if fall_style == Fall.BUCKLE else -1.0
	if fall_style == Fall.SPIN:
		fall_turn = fall_side * random.randf_range(1.17,1.93)
		fall_roll *= 1.65
	# Favor a clear patch of floor, carrying the last stride into the slide.
	var travel := (global_basis.inverse() * velocity).limit_length(5.0) * .061
	for adjustment in [0.0, PI*.5, -PI*.5, PI]:
		var angle: float = fall_turn + adjustment
		var axis := Vector3(sin(angle),0,cos(angle)) * forward
		if station.paths.clear_to(position, to_global(axis * 1.07 + travel)):
			fall_turn = wrapf(angle,-PI,PI)
			fall_drift = travel + axis * random.randf_range(.19,.36)
			break
	ensure_effects()
	effects.ignite(self, observer.equipment.reduced_flash)
	focus.remove_from_group("photo_focus_targets")
	screech(true)
	claws.stop()
	claws.position = Vector3.ZERO
	claws.stream = IGNITION
	claws.pitch_scale = random.randf_range(0.93, 1.06)
	claws.volume_db = voice_gain - 0.5
	if DisplayServer.get_name() != "headless":
		claws.play()
	velocity = Vector3.ZERO


func update_fall(delta: float) -> void:
	death_time += delta
	if shadowed and death_time > 0.57:
		set_shadows(false)
	if death_time >= 1.78:
		model.hide()
		return
	if death_time > 1.10:
		return
	var t := death_time / impact_time
	var forward := fall_style == Fall.BUCKLE
	var spinning := fall_style == Fall.SPIN
	var strength := 1.0 if spinning else .68
	var bend := smoothstep(.05, .66 if forward else 1.0, t)
	var tip := smoothstep(.33 if forward else .11, 1.0, t)
	var shock := sin(PI * smoothstep(.0,.65,t))
	var bounce := sin(PI * smoothstep(1.0,1.36,t))
	var shudder := sin(42.0*death_time) * (1.0-smoothstep(.96,2.1,t))
	var response := 1.0 - exp(-21.0 * delta)
	var sign_x := 1.0 if forward else -1.0
	pelvis.position = fall_origin + fall_drift * smoothstep(.0, 1.39, t)
	var rest := .203 if forward else (.177 if spinning else .154)
	pelvis.position.y = lerpf(fall_origin.y,rest,bend) + .063*bounce
	if fall_style == Fall.ARCH:
		pelvis.position.y += .146*shock
	pelvis.rotation.x = sign_x * (1.46*tip - .145*bounce) - .17*shock
	pelvis.rotation.y = fall_turn * smoothstep(.0,1.17,t)
	pelvis.rotation.z = fall_roll*tip + fall_side*(.37 if spinning else .10)*shock
	chest.rotation = chest.rotation.lerp(Vector3((.72 if forward else -.45)*shock - .065*tip,
		fall_side*strength*(.65*shock + .14), .05*shudder), response)
	head.rotation = head.rotation.lerp(Vector3(-.48*shock+.17*bounce,
		fall_side*(.37 + .28*tip), -.12*shudder), response)
	jaw.rotation.x = lerpf(jaw.rotation.x,.04+.42*shock+.33*mouth_opening(),response)
	for i in legs.size():
		var side := legs[i].side
		var trailing := 1.0 if side == fall_side else .37
		var kick := trailing * (shock + .61*bounce + .09*shudder)
		eyes[i].scale.y = maxf(.07,eyes[i].scale.y-delta*8.0)
		pose_ear(i,delta,.30,-.24-.24*shock+.35*bounce,.88,0.0)
		var spread := .68 + kick if not forward else .24+.42*kick
		var reach := -.24 - kick if not forward else .14 - .96*shock
		if spinning:
			spread = .36 + trailing*(.78 + .78*shock)
		arms[i].quaternion = arms[i].quaternion.slerp(Quaternion.from_euler(
			Vector3(reach,side*.22,side*spread)), response)
		forearms[i].quaternion = forearms[i].quaternion.slerp(Quaternion.from_euler(
			Vector3((.37 if forward else .19)-.78*kick, -side*.19,0)), response)
		hands[i].quaternion = hands[i].quaternion.slerp(Quaternion.from_euler(
			Vector3(.36*shudder,side*.18,side*kick*.4)),response)
		# Slide the trailing ankle out from under the pelvis, preserving the
		# last planted foot at the start. Solve in the plane of this fall.
		var facing := Basis(Vector3.UP, fall_turn)
		var end := facing * Vector3(side*.22, .10, -sign_x*(.45 - .10*trailing))
		end += Vector3(pelvis.position.x,0,pelvis.position.z)
		var ankle := last_step[i].lerp(end, smoothstep(.07,.97+.18*trailing,t))
		ankle.y = maxf(.09,ankle.y) + .13*kick
		var knee := facing * Vector3(side*.7,.18 if forward else .94,1.0)
		solve_chain(legs[i].thigh,legs[i].shin,legs[i].foot,to_global(ankle),knee)
		var foot_pose := global_basis.orthonormalized() * facing * Basis(Vector3.UP,side*.47)
		legs[i].foot.basis = legs[i].shin.global_basis.orthonormalized().inverse() * foot_pose
	if not landed and t >= 1.0:
		landed = true
		effects.impact(chest.global_position, self)


func choose_move(distance: float) -> void:
	var pick := hunt_rng.randf()
	if maneuver == Move.CHECK or (maneuver == Move.CUT and pick < 0.56):
		maneuver = Move.BURST
	elif maneuver == Move.BURST or distance < 2.9:
		maneuver = Move.CLOSE
	elif pick < (0.31 if pace == Pace.PROWL else 0.15) and distance < 8.0:
		maneuver = Move.CHECK
	elif pick < 0.64:
		maneuver = Move.CUT
	else:
		maneuver = Move.BURST
	match maneuver:
		Move.CHECK:
			move_time = hunt_rng.randf_range(0.19, 0.36)
		Move.CUT:
			cut_side = -1.0 if hunt_rng.randf() < 0.5 else 1.0
			move_time = hunt_rng.randf_range(0.32, 0.65)
		Move.BURST:
			move_time = hunt_rng.randf_range(0.51, 1.10)
		Move.CLOSE:
			move_time = hunt_rng.randf_range(0.42, 0.96)


func pursuit(heading: Vector3, distance: float, delta: float) -> Vector3:
	move_time -= delta
	if move_time <= 0.0:
		choose_move(distance)
	var speed := run_speed
	var direction := heading
	match maneuver:
		Move.CHECK:
			speed *= 0.13
		Move.BURST:
			speed = minf(4.85, speed * 1.41)
		Move.CUT:
			# Sidestep only on a clear stretch. Yield to the path around corners.
			var space := smoothstep(0.43, 1.03, position.distance_to(waypoint))
			var offset := heading.cross(Vector3.UP) * cut_side
			var ahead := position + heading * 0.40 + offset * 0.52
			if station.paths.walkable(ahead):
				direction = (heading + offset * space * smoothstep(2.1, 3.1, distance) * 0.92).normalized()
	var intent := direction * speed
	for other in pack:
		if other == self:
			continue
		var separation: Vector3 = position - other.position
		var gap := separation.length()
		if gap < 0.82:
			intent += separation.normalized() * (0.82 - gap) * 4.2
	return intent.limit_length(4.85)


func update_hunt(toward: Vector3, distance: float, delta: float) -> void:
	var axis := toward.normalized()
	var intent := Vector3.ZERO
	var heading := axis
	var acceleration := 16.0
	match state:
		State.HUNT:
			path_delay -= delta
			if path_delay <= 0.0:
				waypoint = station.paths.waypoint(position, observer.global_position)
				path_delay = hunt_rng.randf_range(0.09, 0.17)
			var travel := waypoint - position
			if travel.length_squared() < 0.073:
				path_delay = 0.0
			heading = travel.normalized() if distance > 1.35 or not station.paths.clear_to(position, observer.global_position) else axis
			intent = pursuit(heading, distance, delta)
			if maneuver == Move.CUT:
				heading = heading.lerp(intent.normalized(), 0.46)
			# Commit earlier when a runner is bearing down on us. The line
			# is fixed during the windup, so a sidestep still avoids the leap.
			var reach := trigger_range
			if intercept:
				reach = maxf(reach, 1.6 + maxf(0.0, -observer.velocity.dot(axis)) * .62)
			if distance < reach:
				var start := global_position + Vector3.UP * 0.5
				var ray := PhysicsRayQueryParameters3D.create(start, start + toward, 1, [observer.get_rid()])
				if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					leap = distance > 1.15
					attack_axis = axis
					attacking_side = -1.0 if hunt_rng.randf() < 0.5 else 1.0
					preparation = (0.49 if leap else 0.37) - rage * 0.064 + hunt_rng.randf_range(-0.035, 0.075)
					recovery = hunt_rng.randf_range(0.70, 0.92) - rage * 0.16
					state = State.COIL
					age = 0.0
					dealt = false
					intent = Vector3.ZERO
					acceleration = 28.0
					play_voice(VOICES.LEAPS if leap else VOICES.SWIPES, true)
		State.COIL:
			acceleration = 28.0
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
			if age < 0.28:
				intent = attack_axis * -0.95 + attack_axis.cross(Vector3.UP) * attacking_side * 0.84
			if age >= recovery:
				trigger_range = hunt_rng.randf_range(1.66, 2.25) if distance > 1.5 else 1.06
				maneuver = Move.CLOSE
				move_time = 0.35
				state = State.HUNT
				path_delay = 0.0
				age = 0.0
	velocity = velocity.move_toward(intent, acceleration * delta)
	move_and_slide()
	# Leaps are posed above a grounded hull. A jumping player touching
	# the hull should never drag it up or push it under the level.
	position.y = 0.0
	velocity.y = 0.0
	var motion := get_position_delta()
	motion.y = 0.0
	var previous_speed := ground_speed
	ground_speed = motion.length() / delta
	walking = lerpf(walking, smoothstep(0.13, 1.5, ground_speed), 1.0 - exp(-14.0 * delta))
	var old_yaw := rotation.y
	if heading.length_squared() > 0.001:
		rotation.y = rotate_toward(rotation.y, atan2(heading.x, heading.z), delta * 6.4)
	var bank := clampf(angle_difference(old_yaw, rotation.y) / delta * 0.18, -1.0, 1.0)
	turn_lean = lerpf(turn_lean, bank, 1.0 - exp(-9.0 * delta))
	recoil = lerpf(recoil, clampf((ground_speed - previous_speed) / delta / 19.0, -1.0, 1.0), 1.0 - exp(-12.0 * delta))
	# Integrate at physics rate, even when the distant pose is throttled.
	var support := 0.0
	if state == State.HUNT:
		support = smoothstep(1.74, 3.14, ground_speed)
		if maneuver == Move.BURST:
			support = maxf(0.97, support)
		elif maneuver == Move.CUT:
			support *= 0.46
		elif pace == Pace.LOPE and maneuver == Move.CLOSE:
			support = maxf(0.82, support)
	on_hands = lerpf(on_hands, support, 1.0 - exp(-10.0 * delta))
	stride_length = (0.99 + 0.61 * smoothstep(1.35, 4.35, ground_speed)) * scale.x * stride_bias
	if state != State.STRIKE:
		gait = fposmod(gait + motion.length() / stride_length, 1.0)


func update_voice(distance: float, delta: float) -> void:
	if distance > 16.0 or state != State.HUNT:
		return
	call_delay -= delta
	if call_delay > 0.0 or voice.playing or cry_time > 0.0:
		return
	# Give speech space in a crowd. Attack cues still take priority.
	for other in pack:
		if other != self and other.voice.playing:
			call_delay = random.randf_range(0.5, 1.6)
			return
	play_voice(VOICES.CACKLES if random.randf() < 0.46 else VOICES.TAUNTS, false)
	call_delay = random.randf_range(6.8, 12.7)


func screech(fatal: bool) -> void:
	var clips := VOICES.DEATH_CRIES if fatal else VOICES.SCREECHES
	last_cry = choose_clip(clips, last_cry)
	start_clip(last_cry)
	# Reflections now decay on the room bus after the direct cry ends.
	cry_time = last_cry.get_length() / voice.pitch_scale


func choose_clip(clips: Array, previous: AudioStream) -> AudioStream:
	var pick := random.randi_range(0, clips.size() - 1)
	if clips[pick] == previous:
		pick = (pick + 1) % clips.size()
	return clips[pick]


func play_voice(clips: Array, attacking: bool) -> void:
	if cry_time > 0.0:
		return
	var clip := choose_clip(clips, last_attack if attacking else last_call)
	if attacking:
		last_attack = clip
	else:
		last_call = clip
	start_clip(clip)


func start_clip(clip: AudioStream) -> void:
	acoustic_timer = 0.0
	voice.stop()
	voice.stream = clip
	voice.pitch_scale = vocal_pitch * random.randf_range(0.984, 1.0)
	mouth_track = VOICES.KEYS[clip]
	if DisplayServer.get_name() != "headless":
		if Engine.is_in_physics_frame():
			update_acoustics(0.13)
		voice.play()


func mouth_opening() -> float:
	if not voice.playing:
		return 0.0
	var frame := voice.get_playback_position() * 25.0
	var i := floori(frame)
	if i < 0 or i + 1 >= mouth_track.length():
		return 0.0
	return (lerpf(mouth_track.unicode_at(i), mouth_track.unicode_at(i + 1), frame - i) - 48.0) / 9.0


func update_body(toward: Vector3, distance: float, delta: float) -> void:
	var exp_smoothing := 1.0 - exp(-7.0 * delta)
	curiosity = lerpf(curiosity, (1.0 - smoothstep(2.2, 11.0, distance)) * (1.0 - walking * 0.75), exp_smoothing)
	var glance := clampf(angle_difference(rotation.y, atan2(toward.x, toward.z)), -0.68, 0.68)
	watch_yaw = lerpf(watch_yaw, glance, exp_smoothing)
	var twitches := pow(maxf(0.0, sin(elapsed * 1.31 + strand)), 16.0)
	var inhale := sin(elapsed * 3.6 + strand)
	var vocal := mouth_opening()
	look_time -= delta
	if look_time <= 0.0:
		look_time = random.randf_range(0.32, 1.58)
		head_target = random.randf_range(-0.21, 0.21)
		flick_time = 0.24
	flick_time = maxf(0.0, flick_time - delta)
	head_tilt = lerpf(head_tilt, head_target, 1.0 - exp(-11.0 * delta))
	var cycle := TAU * gait
	var sway := sin(cycle - 0.48) * walking * lead
	var load := cos(cycle * 2.0 - 0.86) * walking
	var push := sin(cycle - 0.35) * on_hands
	var twist := attacking_side * (windup * 0.43 - extension * (0.23 if leap else 0.56))
	var landing := sin(PI * minf(age / 0.22, 1.0)) if state == State.RECOVER else 0.0
	pelvis.position = pelvis_home
	pelvis.position.y += -0.037 + inhale * 0.005 - 0.063 * walking - 0.124 * on_hands
	pelvis.position.y += -0.126 * windup + 0.51 * air - 0.09 * landing
	pelvis.position.y += -0.025 * load - 0.038 * push
	pelvis.position.x += sway * 0.037 + 0.024 * turn_lean
	pelvis.rotation = Vector3(0.0, -0.125 * sway, 0.066 * sway - 0.08 * turn_lean)
	var pitch := 0.22 + walking * 0.17 + on_hands * 0.55 + inhale * 0.024
	pitch += 0.36 * windup + 0.23 * extension + 0.18 * landing + 0.126 * push + 0.095 * recoil
	chest.rotation = Vector3(pitch, 0.31 * sway + twist + 0.09 * lead * on_hands,
		-0.19 * sway - twist * 0.33 - 0.13 * turn_lean)
	# Counter the shoulder roll and keep the gaze on the photographer.
	var look_up := atan2(maxf(0.0, observer.eye_height - focus.global_position.y), maxf(0.93, distance))
	head.rotation = Vector3(-pitch - 0.61 * look_up + 0.044 * load + 0.043 * vocal,
		watch_yaw * 0.86 - twist * 0.78 - sway * 0.15 + twitches * 0.08,
		head_tilt * (0.66 + curiosity) + 0.12 * sway + twist * 0.24 + 0.075 * turn_lean)
	jaw.rotation.x = 0.043 + 0.017 * inhale + vocal * 0.27 + windup * 0.21 + extension * 0.45
	jaw.rotation.x += on_hands * (0.12 + 0.042 * load) + 0.06 * landing
	chest.rotation.x -= 0.17 * hit_reaction
	head.rotation += Vector3(-0.25, -0.19 * hit_side, 0.13 * hit_side) * hit_reaction
	jaw.rotation.x += 0.18 * hit_reaction
	blink_delay -= delta
	if blink_delay <= 0.0:
		blink = 0.16
		blink_delay = random.randf_range(2.2, 6.2)
	blink = maxf(0.0, blink - delta)
	for i in range(eyes.size()):
		eyes[i].scale.y = 1.0 - 0.92 * sin(blink / 0.16 * PI)
		express_ear(i, delta, inhale, vocal, load, landing)


func express_ear(i: int, delta: float, breath: float, vocal: float, load: float, landing: float) -> void:
	var side := legs[i].side
	var sweep := 0.0
	var lift := 0.0
	var fold := 0.0
	var flick := 0.0
	match state:
		State.HUNT:
			# Listen on the side of the head tilt, then pin both ears in a rush.
			var listening := 1.0 if side * head_target > 0.0 else 0.18
			var rush := smoothstep(2.25, 4.2, ground_speed)
			if maneuver == Move.BURST:
				rush = 1.0
			flick = sin(PI * flick_time / 0.24) * listening * (1.0 - rush)
			sweep = 0.04 + 0.51 * rush - 0.20 * flick + 0.14 * side * watch_yaw
			lift = 0.12 - 0.23 * rush + 0.20 * flick - 0.08 * recoil + 0.09 * load
			fold = 0.08 + 0.55 * rush + 0.17 * load
			if maneuver == Move.CHECK:
				lift += 0.12 + 0.19 * listening
				sweep -= 0.23
			elif maneuver == Move.CUT:
				lift -= 0.23 * side * cut_side
				sweep += 0.22 * side * cut_side
		State.COIL:
			# A brief alert flare gives way to a tucked silhouette before takeoff.
			sweep = lerpf(-0.15, 0.72, windup)
			lift = lerpf(0.33, -0.19, windup) + side * attacking_side * 0.08
			fold = windup * 0.78
		State.STRIKE:
			sweep = 0.77 if leap else 0.32 + side * attacking_side * 0.22
			lift = -0.13 + 0.17 * extension
			fold = 0.96 if leap else 0.48
		State.RECOVER:
			sweep = 0.31 * extension
			lift = 0.10 - 0.45 * landing
			fold = 0.13 + 0.72 * landing
	lift += 0.035 * breath + 0.085 * vocal - 0.11 * side * turn_lean
	pose_ear(i, delta, sweep, lift, clampf(fold, 0.0, 1.0), 0.16 * vocal - 0.18 * flick)


func pose_ear(i: int, delta: float, sweep: float, lift: float, fold: float, cup: float) -> void:
	# Damped hinge, followed by a softer bend at the tip. Keep the integration
	# step small even when pose updates drop to half rate in the distance.
	var side := legs[i].side
	var target := Vector3(cup, side * sweep, side * lift)
	var angle := ears[i].rotation
	var speed := ear_velocity[i]
	var steps := maxi(1, ceili(delta * 120.0))
	var dt := delta / steps
	var rate := 26.0 if side == lead else 23.0
	for step in steps:
		speed += ((target - angle) * rate * rate - 1.34 * rate * speed) * dt
		angle += speed * dt
	ear_velocity[i] = speed
	ears[i].rotation = angle
	var previous := ear_meshes[i].get_blend_shape_value(fold_index[i])
	ear_meshes[i].set_blend_shape_value(fold_index[i], lerpf(previous, fold, 1.0 - exp(-12.0 * delta)))


func advance_contact(contact: Contact, phase: float, stance: float, home: Vector3,
		lift: float, yaw: float) -> bool:
	var rest := to_global(home)
	var forward := velocity.normalized()
	var lead_distance := stride_length * stance * 0.5
	if walking < 0.10 or state != State.HUNT:
		contact.plant = contact.plant.lerp(rest, 0.43)
		contact.plant_yaw = lerp_angle(contact.plant_yaw, yaw, 0.43)
		contact.progress = 1.0
		return false
	if phase < stance:
		if contact.progress < 1.0 or contact.plant.distance_to(rest) > 0.44:
			contact.plant = rest + forward * (lead_distance - phase * stride_length)
			contact.plant_yaw = yaw
			contact.progress = 1.0
			return true
		return false
	if contact.progress >= 1.0:
		contact.previous = contact.plant
		contact.previous_yaw = contact.plant_yaw
	contact.progress = (phase - stance) / (1.0 - stance)
	var blend := smoothstep(0.0, 1.0, contact.progress)
	var destination := rest + forward * (lead_distance + (1.0 - phase) * stride_length)
	contact.plant = contact.previous.lerp(destination, blend)
	contact.plant.y += sin(PI * contact.progress) * lift * scale.x
	contact.plant_yaw = lerp_angle(contact.previous_yaw, yaw, blend)
	return false


func update_limbs() -> void:
	for i in range(legs.size()):
		var leg := legs[i]
		var side := leg.side
		# In a bound the trailing foot follows its partner quickly. A pair
		# of staggered forelimb contacts carries the next half of the stride.
		var lag := 0.0 if side == lead else lerpf(0.50, 0.245, on_hands)
		var phase := fposmod(gait - lag, 1.0)
		var home := leg.home + Vector3(side * 0.025 * windup, 0, -0.105 * on_hands)
		home.z += side * attacking_side * (0.104 * windup - 0.14 * extension)
		if state == State.STRIKE and leap:
			home += Vector3(side * 0.05, air * 0.65, -air * (0.29 + side * 0.12))
		var foot_down := advance_contact(leg, phase, 0.40 - 0.09 * on_hands, home,
			0.125 + 0.06 * on_hands, rotation.y + side * 0.14)
		var palm_home := Vector3(side * 0.321, 0.244, 0.51 + side * lead * 0.055)
		var hand_down := advance_contact(leg.palm, fposmod(phase - 0.49, 1.0), 0.28,
			palm_home, 0.245, rotation.y - side * 0.35)
		plant_leg(leg)
		pose_arm(i, phase)
		var impact := hand_down if on_hands > 0.71 else foot_down
		if impact and walking > 0.2 and position.distance_squared_to(observer.position) < 49.0 and DisplayServer.get_name() != "headless":
			claws.global_position = leg.palm.plant if on_hands > 0.71 else leg.plant
			claws.stream = CLAW_STEPS[random.randi_range(0, CLAW_STEPS.size() - 1)]
			claws.volume_db = voice_gain - 11.5
			claws.pitch_scale = random.randf_range(.94, 1.13)
			claws.play()


func pose_arm(i: int, phase: float) -> void:
	var leg := legs[i]
	var side := leg.side
	var swing := sin(TAU * phase + 0.65) * walking * (1.0 - extension)
	var reach := 1.0 if side == attacking_side else (0.81 if leap else 0.13)
	var gather := windup * reach
	var slash := extension * reach
	arms[i].rotation = Vector3(-0.21 + swing * 0.55 + gather * 0.58 - 1.82 * slash,
		side * (0.13 - slash * 0.39), side * (0.08 + 0.51 * gather - 0.11 * swing + 0.17 * slash))
	forearms[i].rotation = Vector3(-0.39 + 0.23 * swing - 0.86 * gather - 0.16 * slash,
		-side * (0.39 + 0.14 * sin(elapsed * 3.1 + strand)), -side * 0.17)
	# A shoulder twist must not turn the claws sideways. Define a mirrored
	# wrist in body space before blending to ground contact or a strike.
	var wrist := Basis.from_euler(Vector3(0.21 + 0.18 * swing + 0.12 * gather,
		-side * 0.14, -side * (0.14 + 0.07 * gather)))
	hands[i].basis = forearms[i].global_basis.orthonormalized().inverse() * global_basis.orthonormalized() * wrist
	if extension > 0.0 and (leap or side == attacking_side):
		reach_for_player(i, side)
		return
	var weight := smoothstep(0.16, 0.88, on_hands)
	if weight <= 0.001:
		return
	var palm_pitch := 0.40 - 0.72 * sin(PI * leg.palm.progress)
	var alignment := Basis(Vector3.UP, leg.palm.plant_yaw) * Basis(Vector3.RIGHT, palm_pitch)
	guide_hand(i, leg.palm.plant, alignment, weight)


func reach_for_player(i: int, side: float) -> void:
	# Throw both arms ahead on a pounce. A close swipe cuts in an arc
	# across the committed attack line, with the wrist following through.
	var across := smoothstep(0.24, 0.83, age / 0.255) if state == State.STRIKE else 1.0
	var x := side * (0.26 if leap else lerpf(0.54, -0.24, across))
	var y := to_local(arms[i].global_position).y + (0.16 if leap else 0.28 - across * 0.38)
	var target := to_global(Vector3(x, y, 0.88 if leap else 0.79))
	var yaw := -side * (0.17 if leap else 0.35 + across * 0.66)
	var facing := global_basis.orthonormalized() * Basis(Vector3.UP, yaw)
	guide_hand(i, target, facing * Basis(Vector3.RIGHT, -1.06), smoothstep(0.0, 0.92, extension))


func guide_hand(i: int, target: Vector3, alignment: Basis, weight: float) -> void:
	# Blend the wrist path before solving, so the arm cannot swing through
	# the floor in the transition from a bipedal lope to a low bound.
	var side := legs[i].side
	var wrist := hands[i].global_position.lerp(target, weight)
	var direction := hands[i].global_basis.orthonormalized().slerp(alignment, weight)
	var current_bend := to_local(forearms[i].global_position) - to_local(arms[i].global_position)
	var elbow := current_bend.normalized().lerp(Vector3(side * 0.76, 0.0, -1.0), weight)
	solve_chain(arms[i], forearms[i], hands[i], wrist, elbow)
	hands[i].basis = forearms[i].global_basis.orthonormalized().inverse() * direction


func plant_leg(leg: Leg) -> void:
	solve_chain(leg.thigh, leg.shin, leg.foot, leg.plant, Vector3(0.36 * leg.side, 0.0, 1.0))
	var toe_roll := sin(leg.progress * TAU) * 0.31 + 0.54 * air
	leg.foot.basis = leg.shin.global_basis.orthonormalized().inverse() * Basis(Vector3.UP, leg.plant_yaw) * Basis(Vector3.RIGHT, toe_roll)


func solve_chain(upper: Node3D, lower: Node3D, tip: Node3D, target: Vector3, bend_toward: Vector3) -> void:
	var start := to_local(upper.global_position)
	var reach := to_local(target) - start
	var axis := reach.normalized()
	var upper_length := lower.position.length()
	var lower_length := tip.position.length()
	var span := clampf(reach.length(), absf(upper_length - lower_length) + 0.003, upper_length + lower_length - 0.003)
	var pole := (bend_toward - axis * bend_toward.dot(axis)).normalized()
	var along := (upper_length * upper_length - lower_length * lower_length + span * span) / (2.0 * span)
	var bend := sqrt(maxf(0.0, upper_length * upper_length - along * along))
	turn_joint(upper, lower.position, to_global(start + axis * along + pole * bend))
	turn_joint(lower, tip.position, to_global(start + axis * span))


func turn_joint(joint: Node3D, rest_direction: Vector3, target: Vector3) -> void:
	var direction := joint.get_parent_node_3d().to_local(target) - joint.position
	joint.basis = Basis(Quaternion(rest_direction.normalized(), direction.normalized()))
