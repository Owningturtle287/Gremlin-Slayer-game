extends Node3D

const STATION_ATMOSPHERE = preload("res://game/station_atmosphere.gd")
const FOCUS_TARGET = preload("res://game/focus_target.gd")
const BOLD = preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const CONCRETE = preload("res://art/concrete.webp")
const NORMAL = preload("res://art/concrete_normal.webp")
const STEEL = preload("res://art/steel.webp")
const SPAWN = Vector3(0, 0.05, 3.15)

var wall: StandardMaterial3D
var stripe: StandardMaterial3D
var floor_material: StandardMaterial3D
var black: StandardMaterial3D
var steel: StandardMaterial3D
var bolt: StandardMaterial3D
var rust: StandardMaterial3D
var ochre: StandardMaterial3D
var red: StandardMaterial3D
var blue: StandardMaterial3D
var amber: StandardMaterial3D
var geometry_parent: Node3D
var fixtures: Array[OmniLight3D] = []
var key_lights: Array[SpotLight3D] = []
var probes: Array[ReflectionProbe] = []
var environment: Environment
var atmosphere: Node3D
var elapsed := 0.0
var meshes := {}


func _ready() -> void:
	wall = surface(Color("#697375"), 0.92, 0.0, CONCRETE, NORMAL)
	stripe = surface(Color("#3d5451"), 0.87, 0.0, CONCRETE, NORMAL)
	floor_material = surface(Color("#4b5659"), 0.47, 0.20, CONCRETE, NORMAL)
	black = surface(Color("#232b2c"), 0.79, 0.38, STEEL)
	steel = surface(Color("#5f6a68"), 0.57, 0.5, STEEL)
	bolt = surface(Color("#8b9590"), 0.53, 0.5, STEEL)
	rust = surface(Color("#815246"), 0.79, 0.42, CONCRETE)
	ochre = surface(Color("#ac8051"), 0.71, 0.22, CONCRETE)
	red = luminous(Color("#db6450"), 1.7)
	blue = luminous(Color("#99ccd5"), 1.7)
	amber = luminous(Color("#efbf81"), 2.2)
	make_environment()
	build_corridor()
	build_crossroads()
	build_inspection_carriage()
	atmosphere = STATION_ATMOSPHERE.new()
	add_child(atmosphere)
	add_reflections(Vector3(0, 1.57, -2.9), Vector3(7.2, 3.60, 16.1))
	add_reflections(Vector3(0, 1.57, -16.1), Vector3(19.1, 3.60, 9.7))


func _process(delta: float) -> void:
	elapsed += delta
	if not fixtures.is_empty():
		fixtures[0].light_energy = 1.65 + sin(elapsed * 2.3) * 0.14
		var pulse := pow(maxf(0.0, sin(elapsed * 0.76)), 10.0)
		fixtures[1].light_energy = 1.1 + pulse * 0.8


func make_environment() -> void:
	var world := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#0b1217")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#9ab7c2")
	environment.ambient_light_energy = 0.25
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("#152327")
	environment.fog_density = 0.037
	environment.fog_sky_affect = 0.0
	world.environment = environment
	add_child(world)


func set_quality(quality: int) -> void:
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	var enhanced := forward and quality > 0
	var high := forward and quality == 2
	environment.ssao_enabled = enhanced
	environment.ssao_radius = 0.82
	environment.ssao_intensity = 1.75
	environment.ssao_light_affect = 0.15
	environment.ssil_enabled = enhanced
	environment.ssil_radius = 1.36
	environment.ssil_intensity = 0.76
	environment.ssr_enabled = high
	environment.sdfgi_enabled = high
	environment.sdfgi_min_cell_size = 0.22
	environment.sdfgi_energy = 0.75
	environment.glow_enabled = enhanced
	environment.glow_intensity = 0.30
	environment.glow_bloom = 0.037
	environment.volumetric_fog_enabled = high
	environment.volumetric_fog_density = 0.016
	environment.volumetric_fog_albedo = Color("#95b5bb")
	environment.volumetric_fog_gi_inject = 0.35
	environment.volumetric_fog_length = 27.0
	environment.volumetric_fog_detail_spread = 1.71
	environment.volumetric_fog_anisotropy = 0.23
	atmosphere.set_quality(quality)
	for light in key_lights:
		light.shadow_enabled = quality > 0 or light == key_lights[0]
	for probe in probes:
		probe.intensity = 0.70 if enhanced else 0.43


func add_reflections(pos: Vector3, bounds: Vector3) -> void:
	var probe := ReflectionProbe.new()
	probe.position = pos
	probe.size = bounds
	probe.origin_offset.y = -0.35
	probe.cull_mask = 1
	probe.max_distance = 24.0
	probe.box_projection = true
	probe.interior = true
	probe.intensity = 0.43
	add_child(probe)
	probes.append(probe)


func add_key_light(pos: Vector3, alarm: bool) -> void:
	var spot := SpotLight3D.new()
	spot.position = pos + Vector3(0.0, -0.22, 0.0)
	spot.rotation.x = -PI * 0.5
	spot.light_color = Color("#ff8d6c") if alarm else Color("#bcdbe5")
	spot.light_energy = 3.05 if alarm else 2.55
	spot.light_size = 0.27
	spot.light_cull_mask = 1
	spot.spot_range = 8.0
	spot.spot_angle = 59.0 if alarm else 52.0
	spot.spot_angle_attenuation = 1.34
	spot.spot_attenuation = 1.2
	spot.shadow_bias = 0.074
	spot.shadow_normal_bias = 0.95
	add_child(spot)
	key_lights.append(spot)


func build_corridor() -> void:
	box(Vector3(0, -0.17, -2.8), Vector3(7.6, 0.34, 16.6), floor_material, true)
	box(Vector3(0, 3.85, -2.8), Vector3(7.6, 0.3, 16.6), wall, true)
	box(Vector3(0, 1.85, 5.35), Vector3(7.6, 3.7, 0.22), wall, true)
	door(Vector3(0, 0, 5.18), PI, "ENTRY LOCK")
	for side in [-1.0, 1.0]:
		wall_run(side * 3.65, 5.2, -11.05, side)
		for z in [3.4, -0.6, -4.6, -8.6]:
			box(Vector3(side * 3.39, 1.86, z), Vector3(0.29, 3.73, 0.35), steel, true)
			box(Vector3(side * 3.34, 0.26, z), Vector3(0.42, 0.53, 0.55), black)
			box(Vector3(side * 3.52, 2.55, z + 0.7), Vector3(0.044, 0.045, 1.2), ochre)
		pipe(Vector3(side * 3.35, 3.26, 5.2), Vector3(side * 3.35, 3.26, -11.05), 0.115, rust)
		pipe(Vector3(side * 3.25, 3.48, 5.2), Vector3(side * 3.25, 3.48, -11.05), 0.068, steel)
		for z in [4.1, 1.5, -1.1, -3.7, -6.3, -8.9]:
			pipe(Vector3(side * 3.35, 3.26, z - 0.075), Vector3(side * 3.35, 3.26, z + 0.075), 0.15, bolt)
		box(Vector3(side * 1.82, 0.006, -2.77), Vector3(0.052, 0.012, 15.9), ochre)
	for z in [1.0, -4.2, -9.4]:
		crossbeam(z, 7.2)
	for z in [-0.2, -6.9]:
		fixture(Vector3(-0.15, 3.49, z), false)
	fixture(Vector3(2.7, 2.95, -10.68), true)
	checkpoint()
	grate(-3.1, -3.9, 2.8)
	grate(3.05, 0.6, 3.05)
	crate(Vector3(2.67, 0.0, -3.3), Vector3(0.98, 0.78, 1.12), 0.08)
	crate(Vector3(2.70, 0.78, -3.39), Vector3(0.75, 0.53, 0.83), -0.12)
	crate(Vector3(-2.72, 0.0, -7.75), Vector3(1.05, 0.84, 1.15), -0.08)
	panel(Vector3(3.5, 0.8, -6.1), PI / 2, "POWER")
	panel(Vector3(-3.5, 0.8, -2.7), -PI / 2, "COMMS")


func checkpoint() -> void:
	const GATE_Z := -5.76
	for side in [-1.0, 1.0]:
		var x: float = side * 2.68
		box(Vector3(x, 1.68, GATE_Z), Vector3(0.26, 3.38, 0.31), black, true)
		box(Vector3(x, 0.21, GATE_Z), Vector3(0.41, 0.42, 0.45), steel)
		box(Vector3(x, 1.15, GATE_Z + 0.18), Vector3(0.16, 0.38, 0.04), steel)
		box(Vector3(x, 1.22, GATE_Z + 0.208), Vector3(0.052, 0.065, 0.02), amber)
		for index in range(4):
			box(Vector3(x, 0.41 + index * 0.12, GATE_Z + 0.169), Vector3(0.20, 0.037, 0.016), ochre)
	box(Vector3(0.0, 3.3, GATE_Z), Vector3(5.61, 0.35, 0.36), black)
	box(Vector3(0.0, 3.05, GATE_Z + 0.18), Vector3(2.21, 0.33, 0.12), black)
	box(Vector3(0.0, 2.89, GATE_Z + 0.25), Vector3(2.17, 0.022, 0.023), amber)
	world_sign(Vector3(0.0, 3.055, GATE_Z + 0.248), 0.0, "RELAY ACCESS", 63)


func build_crossroads() -> void:
	box(Vector3(0, -0.17, -16.03), Vector3(19.6, 0.34, 10.0), floor_material, true)
	box(Vector3(0, 3.85, -16.03), Vector3(19.6, 0.3, 10.0), wall, true)
	box(Vector3(0, 1.85, -20.9), Vector3(19.6, 3.7, 0.25), wall, true)
	box(Vector3(-6.78, 1.85, -11.15), Vector3(6.05, 3.7, 0.25), wall, true)
	box(Vector3(6.78, 1.85, -11.15), Vector3(6.05, 3.7, 0.25), wall, true)
	wall_run(-9.65, -11.15, -20.9, -1.0)
	wall_run(9.65, -11.15, -20.9, 1.0)
	door(Vector3(0, 0, -20.72), 0.0, "RELAY VAULT")
	door(Vector3(-9.48, 0, -16.42), -PI / 2, "SERVICE LIFT")
	door(Vector3(9.48, 0, -16.42), PI / 2, "PUMP ROOM")
	for x in [-7.2, -3.7, 3.7, 7.2]:
		box(Vector3(x, 1.85, -19.8), Vector3(0.42, 3.7, 0.56), steel, true)
		box(Vector3(x, 0.23, -19.8), Vector3(0.62, 0.46, 0.72), black)
	crossbeam(-12.25, 19.25)
	crossbeam(-18.3, 19.25)
	for x in [-7.3, -3.45, 3.45, 7.3]:
		fixture(Vector3(x, 3.48, -16.35), x == 7.3)
		pipe(Vector3(x, 3.3, -11.2), Vector3(x, 3.3, -20.75), 0.086, rust)
	box(Vector3(0, 0.006, -14.0), Vector3(15.4, 0.012, 0.055), ochre)
	box(Vector3(0, 0.006, -18.55), Vector3(15.4, 0.012, 0.055), ochre)
	crate(Vector3(-4.67, 0, -13.23), Vector3(1.5, 1.13, 0.93), 0.12)
	crate(Vector3(6.8, 0, -19.33), Vector3(1.25, 0.8, 1.0), -0.23)
	panel(Vector3(5.5, 0.76, -20.72), 0.0, "SWITCHGEAR")
	panel(Vector3(-5.3, 0.76, -20.72), 0.0, "RELAY A")
	world_sign(Vector3(5.38, 2.5, -20.7), 0.0, "EAST WING", 82)
	world_sign(Vector3(-5.38, 2.5, -20.7), 0.0, "WEST WING", 82)
	world_sign(Vector3(2.12, 2.65, -13.14), 0.0, "07", 140)


func build_inspection_carriage() -> void:
	var carriage := FOCUS_TARGET.new() as Node3D
	carriage.position = Vector3(0.56, 0.0, -17.0)
	add_child(carriage)
	var focal_point := Marker3D.new()
	focal_point.position = Vector3(0.0, 0.73, 0.03)
	carriage.add_child(focal_point)
	focal_point.add_to_group("photo_focus_targets")
	geometry_parent = carriage
	box(Vector3(0, 0.19, 0), Vector3(0.54, 0.18, 0.72), black)
	box(Vector3(0, 0.28, 0), Vector3(0.62, 0.065, 0.76), ochre)
	box(Vector3(0, 0.58, 0.03), Vector3(0.49, 0.55, 0.54), steel)
	box(Vector3(0, 0.69, 0.311), Vector3(0.38, 0.24, 0.035), black)
	box(Vector3(0, 0.718, 0.334), Vector3(0.11, 0.084, 0.016), blue)
	box(Vector3(0, 0.64, 0.333), Vector3(0.23, 0.014, 0.015), amber)
	box(Vector3(0, 0.86, -0.078), Vector3(0.53, 0.075, 0.38), black)
	box(Vector3(0, 0.91, -0.076), Vector3(0.27, 0.038, 0.075), amber)
	for side in [-1.0, 1.0]:
		box(Vector3(side * 0.191, 0.43, 0.319), Vector3(0.045, 0.10, 0.015), ochre)
		for end in [-1.0, 1.0]:
			pipe(Vector3(side * 0.21, 0.115, end * 0.24), Vector3(side * 0.31, 0.115, end * 0.24), 0.113, black)
	geometry_parent = null


func wall_run(x: float, start: float, end: float, side: float) -> void:
	var length := absf(start - end)
	var center := (start + end) * 0.5
	box(Vector3(x, 1.85, center), Vector3(0.22, 3.7, length), wall, true)
	box(Vector3(x - side * 0.117, 0.49, center), Vector3(0.018, 0.95, length), stripe)
	box(Vector3(x - side * 0.13, 0.13, center), Vector3(0.05, 0.18, length), black)
	var z := start - 1.4
	while z > end + 0.13:
		box(Vector3(x - side * 0.117, 2.34, z), Vector3(0.017, 2.36, 0.016), black)
		z -= 2.45


func crossbeam(z: float, width: float) -> void:
	box(Vector3(0, 3.58, z), Vector3(width, 0.24, 0.35), black)
	box(Vector3(0, 3.43, z), Vector3(width, 0.065, 0.52), steel)


func grate(x: float, z: float, length: float) -> void:
	box(Vector3(x, 0.008, z), Vector3(0.42, 0.015, length), black)
	for i in range(floori(length / 0.12)):
		box(Vector3(x, 0.023, z - length * 0.5 + 0.06 + i * 0.12), Vector3(0.33, 0.016, 0.035), bolt)


func fixture(pos: Vector3, alarm: bool) -> void:
	var length := 0.49 if alarm else 1.2
	box(pos, Vector3(length + 0.2, 0.14, 0.28), black)
	box(pos + Vector3(0, -0.073, 0), Vector3(length, 0.034, 0.11), red if alarm else blue)
	for offset in [-0.35, 0.0, 0.35]:
		box(pos + Vector3(offset * length, -0.095, 0), Vector3(0.022, 0.026, 0.19), steel)
	var light := OmniLight3D.new()
	light.position = pos + Vector3(0, -0.31, 0)
	light.light_color = Color("#ff6046") if alarm else Color("#b7d9e3")
	light.light_energy = 1.55 if alarm else 2.32
	light.omni_range = 5.1 if alarm else 6.2
	light.omni_attenuation = 1.35
	add_child(light)
	if is_equal_approx(pos.z, -0.2) or is_equal_approx(pos.z, -10.68):
		fixtures.append(light)
		add_key_light(pos, alarm)
	elif is_equal_approx(pos.z, -6.9):
		add_key_light(pos, false)


func world_sign(pos: Vector3, yaw: float, words: String, size: int) -> void:
	var label := Label3D.new()
	label.position = pos
	label.rotation.y = yaw
	label.text = words
	label.font = BOLD
	label.font_size = size
	label.outline_size = 0
	label.pixel_size = 0.0031
	label.modulate = Color("#b8bbb0")
	label.shaded = true
	add_child(label)


func door(origin: Vector3, yaw: float, words: String) -> void:
	var frame := Basis(Vector3.UP, yaw)
	var parts := [
		[Vector3(0, 1.55, 0), Vector3(2.60, 3.08, 0.13), black],
		[Vector3(-0.61, 1.37, 0.075), Vector3(1.17, 2.65, 0.07), steel],
		[Vector3(0.61, 1.37, 0.075), Vector3(1.17, 2.65, 0.07), steel],
		[Vector3(0, 2.95, 0.19), Vector3(2.72, 0.29, 0.26), black],
		[Vector3(0, 2.82, 0.32), Vector3(1.24, 0.025, 0.024), amber],
		[Vector3(0, 0.29, 0.13), Vector3(2.40, 0.26, 0.035), rust]
	]
	for part in parts:
		box(origin + frame * part[0], part[1], part[2], false, yaw)
	for side in [-1, 1]:
		box(origin + frame * Vector3(side * 1.25, 1.44, 0.19), Vector3(0.18, 2.85, 0.26), black, false, yaw)
		box(origin + frame * Vector3(side * 0.17, 1.13, 0.16), Vector3(0.086, 0.44, 0.083), bolt, false, yaw)
		for i in range(5):
			box(origin + frame * Vector3(side * 0.65, 0.62 + i * 0.085, 0.133), Vector3(0.68, 0.025, 0.035), black, false, yaw)
	world_sign(origin + frame * Vector3(0, 2.58, 0.145), yaw, words, 64)
	var light := OmniLight3D.new()
	light.position = origin + frame * Vector3(0, 2.73, 0.59)
	light.light_color = Color("#ffd694")
	light.light_energy = 1.7
	light.omni_range = 3.9
	light.omni_attenuation = 1.55
	add_child(light)


func crate(origin: Vector3, dimensions: Vector3, yaw: float) -> void:
	var frame := Basis(Vector3.UP, yaw)
	box(origin + Vector3.UP * dimensions.y * 0.5, dimensions, stripe, true, yaw)
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var shift := Vector3(side * dimensions.x * 0.47, dimensions.y * 0.5, end * dimensions.z * 0.47)
			box(origin + frame * shift, Vector3(0.09, dimensions.y, 0.09), black, false, yaw)
		box(origin + frame * Vector3(0, dimensions.y * 0.22, side * dimensions.z * 0.503), Vector3(dimensions.x, 0.09, 0.026), steel, false, yaw)
	box(origin + Vector3.UP * (dimensions.y + 0.024), Vector3(dimensions.x + 0.054, 0.048, dimensions.z + 0.054), black, false, yaw)


func panel(origin: Vector3, yaw: float, words: String) -> void:
	var frame := Basis(Vector3.UP, yaw)
	box(origin + Vector3.UP * 0.48, Vector3(0.9, 0.95, 0.18), black, false, yaw)
	box(origin + frame * Vector3(0, 0.48, 0.11), Vector3(0.73, 0.78, 0.07), steel, false, yaw)
	box(origin + frame * Vector3(0, 0.55, 0.155), Vector3(0.47, 0.26, 0.036), black, false, yaw)
	for i in range(3):
		box(origin + frame * Vector3(-0.12 + i * 0.12, 0.55, 0.178), Vector3(0.052, 0.045, 0.012), blue if i < 2 else red, false, yaw)
	world_sign(origin + frame * Vector3(0, 0.79, 0.155), yaw, words, 38)


func box(pos: Vector3, size: Vector3, material: Material, solid := false, yaw := 0.0) -> void:
	var key := Vector3(snappedf(size.x, 0.001), snappedf(size.y, 0.001), snappedf(size.z, 0.001))
	if not meshes.has(key):
		var geometry := BoxMesh.new()
		geometry.size = size
		meshes[key] = geometry
	var object := MeshInstance3D.new()
	object.mesh = meshes[key]
	object.material_override = material
	object.gi_mode = GeometryInstance3D.GI_MODE_STATIC if not geometry_parent else GeometryInstance3D.GI_MODE_DISABLED
	object.position = pos
	object.rotation.y = yaw
	(geometry_parent if geometry_parent else self).add_child(object)
	if solid:
		var body := StaticBody3D.new()
		var hitbox := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		hitbox.shape = shape
		body.add_child(hitbox)
		object.add_child(body)


func pipe(start: Vector3, end: Vector3, radius: float, material: Material) -> void:
	var key := Vector2(radius, snappedf(start.distance_to(end), 0.001))
	if not meshes.has(key):
		var geometry := CylinderMesh.new()
		geometry.radial_segments = 14
		geometry.rings = 0
		geometry.height = key.y
		geometry.top_radius = radius
		geometry.bottom_radius = radius
		meshes[key] = geometry
	var object := MeshInstance3D.new()
	object.mesh = meshes[key]
	object.material_override = material
	object.position = start.lerp(end, 0.5)
	(geometry_parent if geometry_parent else self).add_child(object)
	object.quaternion = Quaternion(Vector3.UP, (end - start).normalized())


func surface(tint: Color, roughness: float, metal: float, texture: Texture2D = null, normal: Texture2D = null) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = roughness
	material.metallic = metal
	material.albedo_texture = texture
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.78
	material.normal_enabled = normal != null
	material.normal_texture = normal
	material.normal_scale = 0.32
	return material


func luminous(tint: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = energy
	return material
