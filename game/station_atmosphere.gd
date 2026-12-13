extends Node3D

const DAMP = preload("res://game/damp_floor.gdshader")
const STEEL = preload("res://art/steel.webp")

var rotors: Array[Node3D] = []
var work_light: Node3D
var work_spot: SpotLight3D
var elapsed := 0.0


func _ready() -> void:
	var graphite := metal(Color("#252e31"), 0.62, 0.3)
	var zinc := metal(Color("#667674"), 0.44, 0.65)
	var black := metal(Color("#141e21"), 0.84, 0.16)
	var screen := metal(Color("#bcdae0"), 0.49, 0.0)
	screen.emission_enabled = true
	screen.emission = Color("#bfe8e8")
	screen.emission_energy_multiplier = 1.55
	vent(Vector3(-3.48, 2.28, -3.58), PI * 0.5, graphite, zinc, black)
	vent(Vector3(3.48, 2.43, -7.22), -PI * 0.5, graphite, zinc, black)
	build_work_light(graphite, zinc, screen)
	add_damp(Vector3(0.72, 0.012, -3.12), Vector2(1.5, 3.1), Vector2(2.7, 3.5))
	add_damp(Vector3(-1.45, 0.013, -7.35), Vector2(2.22, 2.52), Vector2(7.2, 1.5))
	add_damp(Vector3(1.12, 0.013, -12.73), Vector2(3.7, 1.82), Vector2(9.5, 0.5))
	# Leaks beneath the pump manifold and the two medical airlocks.
	for puddle in [Vector3(-15.75,.014,-52.6), Vector3(-17.0,.013,-57.8),
			Vector3(15.74,.014,-36.1), Vector3(.20,.013,-75.8)]:
		add_damp(puddle, Vector2(2.5, 2.2), Vector2(puddle.x, puddle.z))
	add_dust(Vector3(0.0, 2.0, -2.7), Vector3(3.2, 1.2, 5.8), 38)
	add_dust(Vector3(0.1, 2.0, -14.6), Vector3(6.2, 1.1, 3.7), 26)


func _process(delta: float) -> void:
	elapsed += delta
	for index in range(rotors.size()):
		var rotation_rate := 3.4 + index * 0.85
		rotors[index].rotation.z = fmod(rotors[index].rotation.z + delta * rotation_rate, TAU)
	work_light.rotation.x = sin(elapsed * 0.79) * 0.14
	work_light.rotation.z = sin(elapsed * 1.03 + 0.21) * 0.23


func set_quality(quality: int) -> void:
	work_spot.shadow_enabled = quality == 2


func vent(pos: Vector3, facing: float, graphite: Material, zinc: Material, black: Material) -> void:
	var frame := Node3D.new()
	frame.position = pos
	frame.rotation.y = facing
	add_child(frame)
	block(frame, Vector3(0, 0, -0.018), Vector3(0.91, 0.89, 0.10), black)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.307
	rim.outer_radius = 0.401
	rim.rings = 36
	rim.ring_segments = 13
	part(frame, rim, zinc, Vector3(0, 0, 0.043)).rotation.x = PI * 0.5
	var rotor := Node3D.new()
	rotor.position.z = 0.093
	frame.add_child(rotor)
	rotors.append(rotor)
	var hub := CylinderMesh.new()
	hub.top_radius = 0.085
	hub.bottom_radius = 0.10
	hub.height = 0.085
	hub.radial_segments = 24
	part(rotor, hub, zinc, Vector3.ZERO).rotation.x = PI * 0.5
	for index in range(7):
		var angle := float(index) * TAU / 7.0
		var arm := Node3D.new()
		arm.rotation.z = angle
		rotor.add_child(arm)
		var blade := block(arm, Vector3(0.171, -0.027, -0.006), Vector3(0.232, 0.096, 0.045), graphite)
		blade.rotation = Vector3(0.24, 0.047, -0.24)
	for y in [-0.278, -0.142, 0.0, 0.142, 0.278]:
		var span := 2.0 * sqrt(0.315 * 0.315 - y * y)
		block(frame, Vector3(0, y, 0.153), Vector3(span, 0.017, 0.027), zinc)
	for x in [-0.405, 0.405]:
		for y in [-0.39, 0.39]:
			block(frame, Vector3(x, y, 0.045), Vector3(0.037, 0.037, 0.025), zinc)


func build_work_light(graphite: Material, zinc: Material, screen: Material) -> void:
	work_light = Node3D.new()
	work_light.position = Vector3(1.31, 3.68, -3.34)
	add_child(work_light)
	var chain := CylinderMesh.new()
	chain.top_radius = 0.016
	chain.bottom_radius = 0.016
	chain.height = 0.45
	chain.radial_segments = 12
	part(work_light, chain, zinc, Vector3(0.0, -0.236, 0.0))
	block(work_light, Vector3(0.0, -0.485, 0.0), Vector3(0.34, 0.12, 0.27), graphite)
	block(work_light, Vector3(0.0, -0.551, 0.0), Vector3(0.276, 0.025, 0.208), screen)
	for x in [-0.093, -0.03, 0.03, 0.093]:
		block(work_light, Vector3(x, -0.572, 0.0), Vector3(0.009, 0.018, 0.22), zinc)
	work_spot = SpotLight3D.new()
	work_spot.position = Vector3(0.0, -0.616, 0.0)
	work_spot.rotation.x = -1.35
	work_spot.light_color = Color("#d6eeee")
	work_spot.light_energy = 4.9
	work_spot.light_size = 0.22
	work_spot.spot_range = 9.0
	work_spot.spot_angle = 48.0
	work_spot.spot_attenuation = 1.3
	work_spot.light_volumetric_fog_energy = 2.7
	work_spot.shadow_bias = 0.073
	work_spot.shadow_normal_bias = 1.5
	work_light.add_child(work_spot)


func add_damp(pos: Vector3, extent: Vector2, variation: Vector2) -> void:
	var patch := PlaneMesh.new()
	patch.size = extent
	var material := ShaderMaterial.new()
	material.shader = DAMP
	material.set_shader_parameter("variation", variation)
	var surface := part(self, patch, material, pos)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.visibility_range_end = 21.0


func add_dust(pos: Vector3, span: Vector3, count: int) -> void:
	var particles := GPUParticles3D.new()
	particles.position = pos
	particles.amount = count
	particles.lifetime = 7.5
	particles.preprocess = 6.25
	particles.visibility_aabb = AABB(-span - Vector3.ONE, (span + Vector3.ONE) * 2.0)
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = span
	drift.gravity = Vector3(0.017, -0.019, -0.008)
	drift.direction = Vector3(0.42, 0.16, 0.42)
	drift.spread = 73
	drift.initial_velocity_min = 0.026
	drift.initial_velocity_max = 0.145
	drift.scale_min = 0.29
	drift.scale_max = 0.81
	var life := Gradient.new()
	life.set_color(0, Color(0.69, 0.83, 0.86, 0.0))
	life.add_point(0.30, Color(0.72, 0.83, 0.89, 0.38))
	life.add_point(0.73, Color(0.68, 0.82, 0.86, 0.28))
	life.set_color(3, Color(0.69, 0.83, 0.86, 0.0))
	var fade := GradientTexture1D.new()
	fade.gradient = life
	drift.color_ramp = fade
	particles.process_material = drift
	var mask := Gradient.new()
	mask.set_color(0, Color.WHITE)
	mask.set_color(1, Color(0.86, 0.98, 1.0, 0.0))
	mask.add_point(0.36, Color(0.89, 0.96, 1.0, 0.39))
	var sprite := GradientTexture2D.new()
	sprite.width = 24
	sprite.height = 24
	sprite.fill = GradientTexture2D.FILL_RADIAL
	sprite.fill_from = Vector2(0.5, 0.5)
	sprite.fill_to = Vector2(1.0, 0.5)
	sprite.gradient = mask
	var dust_material := StandardMaterial3D.new()
	dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_material.albedo_texture = sprite
	dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dust_material.vertex_color_use_as_albedo = true
	dust_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.046, 0.046)
	quad.material = dust_material
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(particles)


func metal(tint: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.albedo_texture = STEEL
	material.roughness = roughness
	material.metallic = metallic
	material.uv1_triplanar = true
	return material


func part(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
	var object := MeshInstance3D.new()
	object.mesh = mesh
	object.material_override = material
	object.position = pos
	object.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(object)
	return object


func block(parent: Node3D, pos: Vector3, bounds: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = bounds
	return part(parent, box, material, pos)
