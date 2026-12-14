extends CharacterBody3D

signal step(weight: float)

const CAMERA_RIG = preload("res://game/camera_rig.gd")
const STANDING := 1.64
const CROUCHED := 1.10

var camera: Camera3D
var equipment: Node3D
var head: Node3D
var collider: CollisionShape3D
var controls_active := false
var mobile_mode := false
var move_stick := Vector2.ZERO
var look_stick := Vector2.ZERO
var mouse_motion := Vector2.ZERO
var sensitivity := 1.0
var motion := 1.0
var heading := 0.0
var pitch := 0.0
var eye_height := STANDING
var stride_phase := 0.0
var gait := 0.0
var foot_weight := 0.0
var breath := 0.0
var turn_lean := 0.0
var strafe_lean := 0.0
var stride_length := 1.36
var crouched := false
var sprinting := false
var air_time := 0.0
var landing := 0.0
var flinch := 0.0
var floor_was_live := false
var shape_query := PhysicsShapeQueryParameters3D.new()
var standing_shape := CapsuleShape3D.new()


func _ready() -> void:
	floor_snap_length = 0.16
	collider = CollisionShape3D.new()
	collider.shape = CapsuleShape3D.new()
	collider.shape.radius = 0.32
	collider.shape.height = 1.75
	collider.position.y = 0.875
	add_child(collider)
	standing_shape.radius = 0.30
	standing_shape.height = 1.73
	shape_query.shape = standing_shape
	shape_query.exclude = [get_rid()]
	head = Node3D.new()
	head.top_level = true
	head.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(head)
	head.global_position = global_position + Vector3.UP * STANDING
	camera = Camera3D.new()
	camera.near = 0.035
	camera.far = 44.0
	camera.fov = 64.0
	head.add_child(camera)
	equipment = CAMERA_RIG.new()
	camera.add_child(equipment)


func _unhandled_input(event: InputEvent) -> void:
	if controls_active and not mobile_mode and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse_motion += event.screen_relative


func _process(delta: float) -> void:
	if not controls_active:
		return
	var look := look_stick * (delta * 2.36 * sensitivity) if mobile_mode else mouse_motion * (0.00185 * sensitivity)
	mouse_motion = Vector2.ZERO
	if equipment.aiming:
		look *= 0.68
	heading = wrapf(heading - look.x, -PI, PI)
	pitch = clampf(pitch - look.y, -1.44, 1.44)
	head.rotation.y = heading
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var speed := horizontal.length()
	var grounded_speed := clampf(speed / 3.28, 0.0, 1.62) if is_on_floor() else 0.0
	foot_weight = lerpf(foot_weight, grounded_speed, 1.0 - exp(-7.2 * delta))
	gait = lerpf(gait, stride_phase, 1.0 - exp(-21.0 * delta))
	var weight_shift := sin(gait * PI)
	var heel_strike := pow(0.5 + 0.5 * cos(gait * TAU), 3.4)
	breath = fmod(breath + delta * (2.3 + grounded_speed * 0.44), TAU)
	landing = lerpf(landing, 0.0, 1.0 - exp(-12.0 * delta))
	var base_height := CROUCHED if crouched else STANDING
	eye_height = lerpf(eye_height, base_height, 1.0 - exp(-10.5 * delta))
	var bob := (0.018 - heel_strike * 0.034) * foot_weight
	var lateral := weight_shift * 0.019 * foot_weight
	var chest := sin(breath) * 0.0045 * (1.0 - minf(foot_weight, 1.0))
	var swivel := head.basis.x.dot(horizontal)
	var shift := Vector3.UP * eye_height
	shift += (head.basis.x * lateral + Vector3.UP * (bob + chest - landing)) * motion
	head.global_position = get_global_transform_interpolated().origin + shift
	turn_lean = lerpf(turn_lean, clampf(look.x * 0.32, -0.022, 0.022), 1.0 - exp(-12.0 * delta))
	strafe_lean = lerpf(strafe_lean, clampf(swivel * 0.0053, -0.024, 0.024), 1.0 - exp(-8.0 * delta))
	flinch *= exp(-7.0 * delta)
	camera.rotation.z = (flinch + weight_shift * 0.009 * foot_weight - strafe_lean + turn_lean) * motion
	var fov := 64.0 + smoothstep(3.30, 5.4, speed) * 4.6
	camera.fov = lerpf(camera.fov, 52.0 if equipment.aiming else fov, 1.0 - exp(-8.0 * delta))
	var dip: float = (equipment.view_pitch() - heel_strike * 0.006 * foot_weight) * motion
	# Apply the previous exposure's spring to the next frame. The first
	# photograph always samples the pose the player was looking through.
	camera.rotation.y = equipment.prop.impulse_side * equipment.prop.recoil * 0.105 * motion
	camera.rotation.x = clampf(pitch + dip - equipment.framing_pitch(camera.fov), -1.5, 1.5)
	equipment.update_pose(delta, foot_weight, look * 4.8, camera)


func _physics_process(delta: float) -> void:
	if not controls_active:
		return
	var move := move_stick if mobile_mode else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wants_crouch := not mobile_mode and Input.is_action_pressed("crouch")
	if crouched and not wants_crouch:
		shape_query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.9)
		wants_crouch = not get_world_3d().direct_space_state.intersect_shape(shape_query, 1).is_empty()
	if wants_crouch != crouched:
		crouched = wants_crouch
		collider.shape.height = 1.18 if crouched else 1.75
		collider.position.y = collider.shape.height * 0.5
	sprinting = not mobile_mode and not crouched and not equipment.aiming and move.y < -0.42 and Input.is_action_pressed("sprint")
	var speed := 1.58 if crouched else (5.4 if sprinting else 3.28)
	if equipment.aiming:
		speed *= 0.76
	var local_move := Vector3(move.x * 0.92, 0.0, move.y * (0.79 if move.y > 0.0 else 1.0))
	var intended := Basis(Vector3.UP, heading) * local_move * speed
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var accel := 13.2 if intended.length_squared() > 0.01 else 18.1
	if horizontal.dot(intended) < -0.05:
		accel = 17.9
	if not is_on_floor():
		accel = 4.7
	horizontal = horizontal.move_toward(intended, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity.y -= 16.0 * delta
		air_time += delta
	elif not mobile_mode and not crouched and Input.is_action_just_pressed("jump"):
		velocity.y = 4.65
	var before := global_position
	move_and_slide()
	equipment.update_focus(delta, camera, get_rid())
	if is_on_floor():
		if floor_was_live and air_time > 0.15:
			landing = minf(air_time * 0.14, 0.078)
			step.emit(clampf(0.43 + air_time * 0.63, 0.50, 0.85))
		floor_was_live = true
		air_time = 0.0
		var footfall := floori(stride_phase)
		stride_length = lerpf(stride_length, 0.82 if crouched else (1.62 if sprinting else 1.35), 1.0 - exp(-8.0 * delta))
		var movement := global_position - before
		stride_phase += Vector2(movement.x, movement.z).length() / stride_length
		if floori(stride_phase) != footfall:
			var weight := lerpf(0.24, 0.83, smoothstep(0.45, 5.4, horizontal.length()))
			step.emit(weight * 0.58 if crouched else weight)


func set_active(active: bool) -> void:
	controls_active = active
	equipment.set_live(active)
	mouse_motion = Vector2.ZERO
	move_stick = Vector2.ZERO
	look_stick = Vector2.ZERO
	if not active:
		velocity = Vector3.ZERO
		sprinting = false
		foot_weight = 0.0
		turn_lean = 0.0
		strafe_lean = 0.0
