extends CharacterBody3D

signal step(sprinting: bool)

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
var gait := 0.0
var step_distance := 0.0
var crouched := false
var sprinting := false
var air_time := 0.0
var landing := 0.0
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
	camera.rotation.x = pitch
	var speed := Vector2(velocity.x, velocity.z).length()
	var ratio := clampf(speed / 3.5, 0.0, 1.6)
	gait += delta * (5.3 + speed * 1.75)
	var ground_weight := ratio if is_on_floor() else 0.0
	landing = lerpf(landing, 0.0, 1.0 - exp(-13.0 * delta))
	var eye := CROUCHED if crouched else STANDING
	eye += (sin(gait) * 0.024 * ground_weight - landing) * motion
	eye_height = lerpf(eye_height, eye, 1.0 - exp(-12.0 * delta))
	head.global_position = get_global_transform_interpolated().origin + Vector3.UP * eye_height
	camera.rotation.z = lerpf(camera.rotation.z, (cos(gait * 0.5) * 0.012 * ground_weight + look.x * 0.29) * motion, 1.0 - exp(-12.0 * delta))
	var fov := 69.0 if sprinting else 64.0
	camera.fov = lerpf(camera.fov, 52.0 if equipment.aiming else fov, 1.0 - exp(-9.0 * delta))
	equipment.update_pose(delta, ground_weight, look * 4.8, camera)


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
	sprinting = not mobile_mode and not crouched and move.y < -0.42 and Input.is_action_pressed("sprint")
	var speed := 1.85 if crouched else (5.65 if sprinting else 3.45)
	var intended := Basis(Vector3.UP, heading) * Vector3(move.x, 0.0, move.y) * speed
	var accel := (16.0 if move.length_squared() > 0.01 else 22.0) if is_on_floor() else 5.5
	velocity.x = move_toward(velocity.x, intended.x, accel * delta)
	velocity.z = move_toward(velocity.z, intended.z, accel * delta)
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
			step.emit(false)
		floor_was_live = true
		air_time = 0.0
		step_distance += Vector2(global_position.x - before.x, global_position.z - before.z).length()
		var stride_length := 1.66 if sprinting else (0.95 if crouched else 1.5)
		if step_distance >= stride_length:
			step_distance -= stride_length
			step.emit(sprinting)


func set_active(active: bool) -> void:
	controls_active = active
	equipment.set_live(active)
	mouse_motion = Vector2.ZERO
	move_stick = Vector2.ZERO
	look_stick = Vector2.ZERO
	if not active:
		velocity = Vector3.ZERO
		sprinting = false
