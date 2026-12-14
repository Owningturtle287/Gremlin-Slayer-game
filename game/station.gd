extends Node3D

const DUCT = preload("res://game/duct.gd")
const PLAN = preload("res://game/facility.gd")
const BOUNCE = preload("res://art/station_bounce.png")
const FINISH = preload("res://game/station_surface.gdshader")
const STATION_ATMOSPHERE = preload("res://game/station_atmosphere.gd")
const FOCUS_TARGET = preload("res://game/focus_target.gd")
const BOLD = preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const CONCRETE = preload("res://art/concrete.webp")
const NORMAL = preload("res://art/concrete_normal.webp")
const WEAR = preload("res://art/wear.webp")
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
var batches := {}
var finishes := {}
var shadow_budget := 1
var last_eye := Vector3.INF
var budget_delay := 0.0
var static_parts := 0
var batch_count := 0
var bounce_gain := 1.0
var facility = PLAN.new()
var ducts: Array[DUCT] = []
var section := -1
var paths = preload("res://game/station_paths.gd").new()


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
	facility.build(self)
	commit_station()
	build_ducts()
	build_inspection_carriage()
	atmosphere = STATION_ATMOSPHERE.new()
	add_child(atmosphere)
	add_reflections(Vector3(0, 1.57, -2.9), Vector3(7.2, 3.60, 16.1))
	add_reflections(Vector3(0, 1.57, -16.1), Vector3(19.1, 3.60, 9.7))


func vent(anchor: Vector3, normal := Vector3.DOWN) -> void:
	var duct := DUCT.new()
	duct.mount(anchor, normal)
	ducts.append(duct)
	add_child(duct)


func build_ducts() -> void:
	# First mouth is visible from the entry lock, beyond the checkpoint.
	vent(Vector3(0,3.69,-10.8))
	vent(Vector3(0,3.69,2.33))
	vent(Vector3(0,3.69,-2.47))
	vent(Vector3(3.53,2.46,-1.89), Vector3.LEFT)
	vent(Vector3(-3.53,2.46,-9.96), Vector3.RIGHT)
	vent(Vector3(-9.53,2.52,-13.53), Vector3.RIGHT)
	vent(Vector3(9.53,2.52,-13.53), Vector3.LEFT)
	vent(Vector3(0,3.69,-16.15))
	vent(Vector3(-1.45,3.69,-19.58))
	for row in PLAN.ROOMS.size():
		for col in range(-1, 2):
			if PLAN.ROOMS[row][col+1].is_empty():
				continue
			var center := PLAN.center(col, row)
			vent(center + Vector3(0,3.69,1.45 if (col+row)%2 == 0 else -1.45))
			if col != 0 or row == 4:
				var side := -1 if col <= 0 else 1
				vent(center + Vector3(side*7.87,2.52,0), Vector3.LEFT*side)


func _process(delta: float) -> void:
	elapsed += delta
	budget_delay -= delta
	if budget_delay <= 0.0:
		budget_delay = 0.22
		update_shadow_budget()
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
	environment.ambient_light_energy = 0.115
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("#152327")
	environment.fog_density = 0.027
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
	# Balanced uses the precomputed bounce volume and contact occlusion.
	environment.ssil_enabled = high
	environment.ssil_radius = 1.36
	environment.ssil_intensity = 0.37
	environment.ssr_enabled = high
	environment.sdfgi_enabled = high
	environment.sdfgi_min_cell_size = 0.16
	environment.sdfgi_use_occlusion = high
	environment.sdfgi_read_sky_light = false
	environment.sdfgi_cascades = 4
	environment.sdfgi_bounce_feedback = 0.43
	environment.sdfgi_energy = 0.91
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
	bounce_gain = 0.45 if high else (1.48 if enhanced else 1.65)
	for material in finishes.values():
		material.set_shader_parameter("bounce_gain", bounce_gain)
	shadow_budget = [1, 3, 5][quality] if forward else [1, 2, 3][quality]
	last_eye = Vector3.INF
	update_shadow_budget()
	for probe in probes:
		probe.intensity = 0.70 if enhanced else 0.43


func update_shadow_budget() -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else SPAWN
	if eye.distance_squared_to(last_eye) < 0.36:
		return
	last_eye = eye
	var ranked: Array[SpotLight3D] = []
	for light in key_lights:
		if light.position.distance_squared_to(eye) < 144.0:
			ranked.append(light)
		elif light.shadow_enabled:
			light.shadow_enabled = false
	# A small preference for resident shadow maps prevents thrashing when
	# crossing the midpoint between two overhead fixtures.
	ranked.sort_custom(func(a: SpotLight3D, b: SpotLight3D) -> bool:
		var da := a.position.distance_squared_to(eye) - (3.0 if a.shadow_enabled else 0.0)
		var db := b.position.distance_squared_to(eye) - (3.0 if b.shadow_enabled else 0.0)
		return da < db)
	for i in ranked.size():
		var light: SpotLight3D = ranked[i]
		light.shadow_enabled = i < shadow_budget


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
	spot.light_size = 0.18
	spot.light_bake_mode = Light3D.BAKE_STATIC
	spot.light_indirect_energy = 0.82
	spot.shadow_blur = 1.17
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 15.0
	spot.distance_fade_length = 4.0
	spot.distance_fade_shadow = 11.0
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
	for side in [-1.0, 1.0]:
		box(Vector3(side*5.9, 1.85, -20.9), Vector3(7.8, 3.7, .25), wall, true)
	box(Vector3(-6.78, 1.85, -11.15), Vector3(6.05, 3.7, 0.25), wall, true)
	box(Vector3(6.78, 1.85, -11.15), Vector3(6.05, 3.7, 0.25), wall, true)
	wall_run(-9.65, -11.15, -20.9, -1.0)
	wall_run(9.65, -11.15, -20.9, 1.0)
	facility.station = self
	facility.frame(Vector3(0,0,-20.9), false)
	facility.signboard(Vector3(0,0,-20.9), 0.0, "RECEPTION", "ENTRY LOCK")
	facility.station = null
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
	light.light_energy = 1.18 if alarm else 1.55
	light.light_bake_mode = Light3D.BAKE_STATIC
	light.light_indirect_energy = 0.62
	light.omni_range = 5.1 if alarm else 6.2
	light.omni_attenuation = 1.35
	light.distance_fade_enabled = true
	light.distance_fade_begin = 13.0
	light.distance_fade_length = 5.0
	add_child(light)
	if is_equal_approx(pos.z, -0.2) or is_equal_approx(pos.z, -10.68):
		fixtures.append(light)
		add_key_light(pos, alarm)
	else:
		add_key_light(pos, alarm)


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
	label.shaded = false
	label.visibility_range_end = 21.0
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
	light.light_bake_mode = Light3D.BAKE_STATIC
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
	var pose := Transform3D(Basis(Vector3.UP, yaw), pos)
	submit_part(meshes[key], material, pose)
	if solid:
		paths.mark(pos, size, yaw)
		if size.y >= 3.5 and maxf(size.x, size.z) >= 3.0:
			# Reuse structural wall dimensions for CPU visibility tests in
			# both views. Doorways remain open in the occlusion model.
			var occluder := OccluderInstance3D.new()
			var slab := BoxOccluder3D.new()
			slab.size = size * .98
			occluder.occluder = slab
			occluder.transform = pose
			add_child(occluder)
		var body := StaticBody3D.new()
		var albedo: Color = material.albedo_color.srgb_to_linear()
		body.set_meta("diffuse", Vector3(albedo.r, albedo.g, albedo.b) * (1.0 - material.metallic))
		var hitbox := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		hitbox.shape = shape
		body.add_child(hitbox)
		body.transform = pose
		add_child(body)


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
	var orientation := Basis(Quaternion(Vector3.UP, (end - start).normalized()))
	submit_part(meshes[key], material, Transform3D(orientation, start.lerp(end, 0.5)))


func submit_part(mesh: Mesh, material: StandardMaterial3D, pose: Transform3D) -> void:
	if geometry_parent:
		var moving := MeshInstance3D.new()
		moving.mesh = mesh
		moving.material_override = material
		moving.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		moving.transform = pose
		geometry_parent.add_child(moving)
		return
	# Keep room bounds small enough for frustum culling and local lighting.
	var sector := section
	if sector < 0:
		sector = 0 if pose.origin.z > -11.0 else (1 if pose.origin.x < -2.0 else (2 if pose.origin.x < 2.0 else 3))
	if not batches.has(material):
		batches[material] = {}
	if not batches[material].has(sector):
		batches[material][sector] = SurfaceTool.new()
		batches[material][sector].begin(Mesh.PRIMITIVE_TRIANGLES)
	batches[material][sector].append_from(mesh, 0, pose)
	static_parts += 1


func commit_station() -> void:
	for source: StandardMaterial3D in batches:
		var material: Material = source
		if not source.emission_enabled:
			var finish := ShaderMaterial.new()
			finish.shader = FINISH
			finish.set_shader_parameter("bounce_atlas", BOUNCE)
			finish.set_shader_parameter("finish_map", source.albedo_texture)
			finish.set_shader_parameter("concrete_normal", NORMAL)
			finish.set_shader_parameter("tint", source.albedo_color)
			finish.set_shader_parameter("base_roughness", source.roughness)
			finish.set_shader_parameter("metalness", source.metallic)
			finish.set_shader_parameter("concrete", source.normal_enabled)
			finish.set_shader_parameter("wear_map", WEAR)
			var style := 0
			if source == floor_material:
				style = 1
			elif source == wall:
				style = 2
			elif source == stripe:
				style = 3
			elif source == ochre:
				style = 4
			finish.set_shader_parameter("style", style)
			finishes[source] = finish
			material = finish
		for builder: SurfaceTool in batches[source].values():
			var visual := MeshInstance3D.new()
			visual.mesh = builder.commit()
			visual.material_override = material
			visual.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			visual.visibility_range_end = 42.0
			add_child(visual)
			batch_count += 1
	batches.clear()
	meshes.clear()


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
