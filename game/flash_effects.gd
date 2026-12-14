extends MultiMeshInstance3D

# One bounded instance buffer per affected subject. Only newly emitted quads
# are written by the CPU. Their world-space motion runs in the vertex shader.
const PLUME = preload("res://art/creatures/plume.png")
const CAPACITY := 144
enum Kind { SMOKE, FIRE, ASH, SPARK }

var random := RandomNumberGenerator.new()
var clock := 0.0
var index := 0
var plume := ShaderMaterial.new()
var burn: ShaderMaterial
var light: OmniLight3D
var thud: AudioStreamPlayer3D
var burst := 0.0
var silence := 0.0
var gust := 0.0
var regions: Array[Node3D] = []


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	plume.shader = preload("res://game/cinders.gdshader")
	plume.set_shader_parameter("turbulence", PLUME)
	material_override = plume
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0


func emit_at(point: Vector3, kind: Kind, duration: float) -> void:
	var jitter := Vector3(random.randf_range(-0.069, 0.069), random.randf_range(-0.06, 0.06), random.randf_range(-0.069, 0.069))
	multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, point + jitter))
	multimesh.set_instance_custom_data(index, Color(clock, 1.0 / duration, float(kind), random.randf()))
	if index >= multimesh.visible_instance_count:
		multimesh.visible_instance_count = index + 1
	index = (index + 1) % CAPACITY
	silence = maxf(silence, duration)
	visible = true


func hit(point: Vector3, damage: float) -> void:
	for i in 4 + ceili(damage * 0.056):
		emit_at(point, Kind.SMOKE, random.randf_range(0.54, 1.02))
	for i in 3:
		emit_at(point, Kind.ASH, random.randf_range(0.18, 0.39))


func ignite(subject: CharacterBody3D, reduced: bool) -> void:
	burn = ShaderMaterial.new()
	burn.shader = preload("res://game/char.gdshader")
	burn.set_shader_parameter("turbulence", PLUME)
	burn.set_shader_parameter("offset", Vector2(random.randf(), random.randf()))
	burn.set_shader_parameter("burn_start",random.randf_range(.43,.74))
	gust = random.randf_range(-.32,.32)
	plume.set_shader_parameter("gust", gust)
	for mesh: MeshInstance3D in subject.model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = burn
	regions = [subject.focus, subject.pelvis, subject.chest, subject.arms[0], subject.arms[1],
		subject.hands[0], subject.hands[1], subject.legs[0].shin, subject.legs[1].shin]
	if not reduced:
		light = OmniLight3D.new()
		light.light_color = Color("#ff9137")
		light.omni_range = 2.38
		light.shadow_enabled = false
		light.light_energy = 0.0
		add_child(light)
	burst = 0.05
	for i in 12:
		emit_at(subject.chest.global_position,Kind.SPARK,random.randf_range(.31,.64))


func impact(point: Vector3, subject: CharacterBody3D) -> void:
	point.y = .042
	for i in random.randi_range(14,22):
		emit_at(point, Kind.SPARK, random.randf_range(.34,.69))
	for i in 5:
		emit_at(point, Kind.SMOKE, random.randf_range(.72,1.16))
	if DisplayServer.get_name() != "headless":
		thud = AudioStreamPlayer3D.new()
		thud.stream = subject.CLAW_STEPS[random.randi_range(0,subject.CLAW_STEPS.size()-1)]
		thud.bus = &"Station"
		thud.unit_size = 4.0
		thud.max_distance = 14.0
		thud.pitch_scale = random.randf_range(.52,.67)
		thud.volume_db = subject.voice_gain - 4.0
		add_child(thud)
		thud.global_position = point
		thud.play()


func advance(delta: float, subject: CharacterBody3D) -> void:
	if not burn and silence <= 0.0:
		return
	clock += delta
	silence -= delta
	var center: Vector3 = subject.global_position
	if multimesh.custom_aabb.size == Vector3.ZERO or center.distance_squared_to(multimesh.custom_aabb.get_center()) > 4.0:
		multimesh.custom_aabb = AABB(center - Vector3(6, 2, 6), Vector3(12, 6, 12))
	plume.set_shader_parameter("clock", clock)
	if burn:
		var age: float = subject.death_time
		burn.set_shader_parameter("elapsed", age)
		if light:
			light.global_position = subject.chest.global_position + Vector3.UP * 0.19
			light.light_energy = (2.15 + 0.21 * sin(age * 39.0) + 0.13 * sin(age * 63.0)) * (1.0 - smoothstep(0.46, 1.32, age))
			light.visible = age < 1.32
		burst += delta
		while burst >= 0.05 and age < 1.66:
			burst -= 0.05
			if age < 1.18:
				for i in (5 if age < 0.78 else 2):
					emit_at(source(), Kind.FIRE, random.randf_range(0.28, 0.48))
				emit_at(source(), Kind.SMOKE, random.randf_range(0.72, 1.19))
			for i in (2 if age < 0.58 else 5):
				emit_at(source(), Kind.ASH, random.randf_range(0.39, 0.85))
	visible = silence > 0.0


func source() -> Vector3:
	var point := regions[random.randi_range(0, regions.size() - 1)].global_position
	point.y = maxf(0.057, point.y)
	return point
