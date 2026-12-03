extends Node3D

signal changed

const REST := Vector3(0.30, -0.29, -0.62)
const STEEL = preload("res://art/steel.webp")

var beam: SpotLight3D
var lens: MeshInstance3D
var lens_material: StandardMaterial3D
var fill: OmniLight3D
var rig: Node3D
var enabled := true
var inspection := 1.0
var focus := false
var stride := 0.0
var move_blend := 0.0
var look_sway := Vector2.ZERO
var level := 1.0
var motion := 1.0


func _ready() -> void:
	rig = Node3D.new()
	rig.position = REST
	add_child(rig)
	build_prop()
	beam = SpotLight3D.new()
	beam.position = Vector3(0.048, -0.08, -0.16)
	beam.rotation_degrees.x = -0.3
	beam.light_color = Color("#e6f4ff")
	beam.light_energy = 4.2
	beam.spot_range = 22.0
	beam.spot_attenuation = 1.08
	beam.spot_angle = 28.0
	beam.spot_angle_attenuation = 1.7
	beam.shadow_enabled = true
	beam.shadow_bias = 0.048
	beam.shadow_normal_bias = 0.65
	beam.light_cull_mask = 1
	add_child(beam)
	fill = OmniLight3D.new()
	fill.position = Vector3(-0.14, 0.14, -0.53)
	fill.light_color = Color("#d5e8f3")
	fill.light_energy = 0.7
	fill.omni_range = 1.55
	fill.light_cull_mask = 2
	add_child(fill)


func update_pose(delta: float, speed: float, look: Vector2, crouched: bool) -> void:
	move_blend = lerpf(move_blend, speed, 1.0 - exp(-7.0 * delta))
	stride += delta * (5.2 + speed * 1.15)
	look_sway = look_sway.lerp(look.limit_length(0.14), 1.0 - exp(-12.0 * delta))
	inspection = minf(inspection + delta / 0.82, 1.0)
	var check := sin(PI * inspection)
	var walk := Vector3(sin(stride) * 0.015, cos(stride * 2.0) * 0.012, sin(stride) * 0.012) * move_blend
	var hands := REST + walk * motion + Vector3(0.0, sin(stride * 0.54) * 0.004, 0.0) * motion
	hands += Vector3(-check * 0.21, check * 0.18, check * 0.055)
	rig.position = rig.position.lerp(hands + Vector3(-look_sway.x, look_sway.y, 0.0) * 0.32 * motion, 1.0 - exp(-15.0 * delta))
	var pose := Vector3(-0.06 - check * 0.48, -0.11 + check * 0.62, 0.08 + check * 0.63)
	pose.z += look_sway.x * 0.6 * motion
	rig.rotation = rig.rotation.lerp(pose, 1.0 - exp(-15.0 * delta))
	level = lerpf(level, 1.0 if enabled else 0.0, 1.0 - exp(-28.0 * delta))
	beam.spot_angle = lerpf(beam.spot_angle, 18.0 if focus else 28.0, 1.0 - exp(-9.0 * delta))
	beam.light_energy = level * (5.7 if focus else 4.2) * (1.0 - 0.62 * check)
	beam.rotation.x = -0.008 - check * 0.16 + walk.y * motion * 0.37
	beam.rotation.y = walk.x * motion * 0.37 + (0.01 if crouched else 0.0)
	beam.visible = level > 0.012
	lens_material.emission_energy_multiplier = level * 1.4


func toggle() -> void:
	enabled = not enabled
	changed.emit()


func inspect() -> void:
	inspection = 0.0
	changed.emit()


func toggle_focus() -> void:
	focus = not focus
	changed.emit()


func build_prop() -> void:
	var anodized := finish(Color("#272f32"), 0.46, 0.67)
	var edge := finish(Color("#687275"), 0.37, 0.56)
	var olive := finish(Color("#333b37"), 0.85, 0.0)
	var leather := finish(Color("#343b39"), 0.78, 0.0)
	var fabric := finish(Color("#4e5350"), 0.86, 0.0)
	var trim := finish(Color("#9a633d"), 0.56, 0.24)
	lens_material = finish(Color("#698c94"), 0.24, 0.33)
	lens_material.emission_enabled = true
	lens_material.emission = Color("#bedee3")
	const CENTER := Vector3(0.0, 0.036, 0.0)
	cylinder(CENTER + Vector3(0, 0, -0.01), 0.058, 0.25, anodized)
	cylinder(CENTER + Vector3(0, 0, 0.121), 0.065, 0.035, edge)
	cylinder(CENTER + Vector3(0, 0, -0.143), 0.084, 0.092, anodized)
	cylinder(CENTER + Vector3(0, 0, -0.19), 0.087, 0.023, edge)
	cylinder(CENTER + Vector3(0, 0, -0.202), 0.071, 0.009, lens_material)
	cylinder(CENTER + Vector3(0, 0, -0.107), 0.085, 0.012, trim)
	for i in range(8):
		var angle := i * TAU / 8.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		box(CENTER + radial * 0.081 + Vector3(0, 0, -0.16), Vector3(0.014, 0.017, 0.058), anodized, angle)
	for i in range(5):
		cylinder(CENTER + Vector3(0, 0, 0.105 - i * 0.019), 0.061, 0.006, edge)
	box(Vector3(0.004, 0.095, 0.021), Vector3(0.038, 0.012, 0.027), trim)
	capsule(Vector3(0.014, -0.084, 0.046), Vector3(0.109, 0.13, 0.18), leather, Vector3(0.48, 0.0, -0.21))
	capsule(Vector3(0.16, -0.196, 0.28), Vector3(0.165, 0.17, 0.44), olive, Vector3(0.38, -0.49, -0.08))
	capsule(Vector3(0.085, -0.141, 0.152), Vector3(0.142, 0.135, 0.1), fabric, Vector3(0.35, -0.36, 0.0))
	capsule(Vector3(0.037, 0.021, 0.052), Vector3(0.044, 0.047, 0.105), leather, Vector3(-0.26, 0.6, -0.08))
	for i in range(4):
		var z := -0.046 + i * 0.031
		capsule(Vector3(-0.052, -0.019, z), Vector3(0.044, 0.089, 0.034), leather, Vector3(0.0, 0.0, -0.4))
		capsule(Vector3(-0.043, 0.019, z), Vector3(0.047, 0.028, 0.03), fabric, Vector3.ZERO)


func finish(color: Color, roughness: float, metal: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metal
	material.albedo_texture = STEEL
	return material


func cylinder(pos: Vector3, radius: float, length: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 28
	mesh.rings = 0
	prop(mesh, pos, material).rotation.x = PI * 0.5


func box(pos: Vector3, size: Vector3, material: Material, roll: float = 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	prop(mesh, pos, material).rotation.z = roll


func capsule(pos: Vector3, size: Vector3, material: Material, angles: Vector3) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.0
	mesh.radial_segments = 16
	mesh.rings = 7
	var object := prop(mesh, pos, material)
	object.scale = Vector3(size.x / 0.7, size.y, size.z / 0.7)
	object.rotation = angles


func prop(mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var object := MeshInstance3D.new()
	object.mesh = mesh
	object.position = pos
	object.material_override = material
	object.layers = 2
	object.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(object)
	return object
