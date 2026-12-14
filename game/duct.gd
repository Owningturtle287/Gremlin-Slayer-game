extends Node3D

# The mounting plane is local z = 0. The two doors pivot out into the room.
const OPEN = preload("res://art/audio/duct_open.ogg")
const SHUT = preload("res://art/audio/duct_close.ogg")
const DEPTH := .73
const RATTLE := .17
const RELEASE := .43
const CLOSE := 1.19
const RESET := 3.35
const FRAME := Color("#505d5d")
const EDGE := Color("#93a19e")
const TRIM := Color("#d69545")
const DARK := Color("#171d20")
static var casing: ArrayMesh
static var left: ArrayMesh
static var right: ArrayMesh

var landing: Vector3
var outward: Vector3
var overhead: bool
var timer := RESET
var doors: Array[MeshInstance3D] = []
var sound: AudioStreamPlayer3D
var pitch := 1.0


func mount(anchor: Vector3, normal: Vector3) -> void:
	position = anchor
	outward = normal
	overhead = normal == Vector3.DOWN
	landing = Vector3(anchor.x, 0, anchor.z)
	if overhead:
		rotation.x = PI / 2
	else:
		rotation.y = atan2(normal.x, normal.z)
		landing += normal * 1.89
	if not casing:
		casing = build_mesh(0)
		left = build_mesh(-1)
		right = build_mesh(1)
	part(casing, Vector3.ZERO)
	doors.append(part(left, Vector3(-.74, 0, DEPTH)))
	doors.append(part(right, Vector3(.74, 0, DEPTH)))


func part(mesh: ArrayMesh, offset: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = offset
	node.visibility_range_end = 39.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


# Bake all the ribs, hardware, slats and paint into three shared surfaces.
static func plate(tool: SurfaceTool, center: Vector3, size: Vector3, tint: Color, tilt := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	var data := box.get_mesh_arrays()
	var spin := Basis(Vector3.RIGHT, tilt)
	for index in data[Mesh.ARRAY_INDEX]:
		tool.set_color(tint)
		tool.set_normal(spin * data[Mesh.ARRAY_NORMAL][index])
		tool.set_uv(data[Mesh.ARRAY_TEX_UV][index])
		tool.add_vertex(center + spin * data[Mesh.ARRAY_VERTEX][index])


static func build_mesh(side: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = .46
	finish.metallic = .4
	finish.albedo_texture = preload("res://art/steel.webp")
	tool.set_material(finish)
	if side == 0:
		plate(tool, Vector3(0,0,.023), Vector3(1.72,1.19,.05), Color("#090d11"))
		for s in [-1.0, 1.0]:
			plate(tool, Vector3(s*.79,0,.37), Vector3(.098,1.17,.71), FRAME)
			plate(tool, Vector3(0,s*.548,.37), Vector3(1.5,.082,.71), FRAME)
			plate(tool, Vector3(0,s*.55,.726), Vector3(1.72,.11,.056), EDGE)
			plate(tool, Vector3(s*.81,0,.726), Vector3(.103,1.10,.056), EDGE)
			for z in [.088, .54]:
				plate(tool, Vector3(s*.84,0,z), Vector3(.035,1.17,.046), DARK)
				plate(tool, Vector3(0,s*.588,z), Vector3(1.67,.025,.046), DARK)
			for x in [-.804, -.48, .48, .804]:
				plate(tool, Vector3(x,s*.55,.764), Vector3(.039,.04,.024), DARK)
			for y in [-.32, .32]:
				plate(tool, Vector3(s*.75,y,.756), Vector3(.059,.158,.065), DARK)
			for i in 5:
				plate(tool, Vector3((i-2)*.145,s*.55,.756), Vector3(.104,.074,.008), TRIM)
	else:
		plate(tool, Vector3(-side*.369,0,-.042), Vector3(.731,.995,.039), DARK)
		for i in 9:
			var y := (i-4)*.102
			plate(tool, Vector3(-side*.37,y,0), Vector3(.68,.076,.038), FRAME, -.44)
			plate(tool, Vector3(-side*.37,y-.034,.025), Vector3(.68,.012,.023), EDGE, -.44)
		for x in [.032, .707]:
			plate(tool, Vector3(-side*x,0,.016), Vector3(.055,.99,.068), FRAME)
		for y in [-.466, .466]:
			plate(tool, Vector3(-side*.37,y,.028), Vector3(.73,.057,.046), EDGE)
		plate(tool, Vector3(-side*.689,0,.055), Vector3(.07,.151,.043), TRIM)
	tool.index()
	return tool.commit()


func reserve(variation: float) -> void:
	timer = 0.0
	pitch = variation
	if not sound:
		sound = AudioStreamPlayer3D.new()
		sound.bus = &"Station"
		sound.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		sound.position.z = DEPTH
		sound.unit_size = 5.8
		sound.max_distance = 25
		add_child(sound)


func cue(stream: AudioStream, gain: float) -> void:
	sound.stream = stream
	sound.pitch_scale = pitch
	sound.volume_db = linear_to_db(maxf(gain, .0001)) - 6.0
	if DisplayServer.get_name() != "headless":
		sound.play()


func reset() -> void:
	if sound:
		sound.stop()
	for door in doors:
		door.rotation.y = 0.0
	timer = RESET


func advance(delta: float, gain: float) -> void:
	if timer == 0.0:
		cue(OPEN, gain)
	if timer < CLOSE and timer + delta >= CLOSE:
		cue(SHUT, gain * .61)
	timer += delta
	if timer > CLOSE + .35:
		return
	var angle := smoothstep(RATTLE, RELEASE, timer) * 1.78
	if timer < RATTLE:
		angle = .062 * absf(sin(timer * 78.0))
	elif timer > RELEASE:
		angle += sin((timer-RELEASE)*38.0)*.16*exp(-(timer-RELEASE)*10.0)
	angle *= 1.0 - smoothstep(CLOSE, CLOSE+.13, timer)
	doors[0].rotation.y = -angle
	doors[1].rotation.y = angle
