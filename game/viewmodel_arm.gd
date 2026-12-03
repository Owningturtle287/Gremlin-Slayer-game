extends Node3D

const SLEEVE = preload("res://art/equipment/sleeve.glb")
const CLOTH = preload("res://game/viewmodel_sleeve.gdshader")
const UPPER_LENGTH := 0.47
const FOREARM_LENGTH := 0.42

var materials: Array[ShaderMaterial] = []
var elbow := Vector3.ZERO


func _ready() -> void:
	var model := SLEEVE.instantiate() as Node3D
	add_child(model)
	var sleeve := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	sleeve.layers = 2
	sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sleeve.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The sleeve vertices follow the joints in the shader, outside the imported bounds.
	sleeve.custom_aabb = AABB(Vector3(-0.9, -0.95, -1.45), Vector3(1.8, 1.5, 1.5))
	for surface in range(sleeve.mesh.get_surface_count()):
		var fabric := sleeve.mesh.surface_get_material(surface) as StandardMaterial3D
		var material := ShaderMaterial.new()
		material.shader = CLOTH
		material.set_shader_parameter("cloth_color", fabric.albedo_color)
		material.set_shader_parameter("cloth_roughness", fabric.roughness)
		material.set_shader_parameter("vertex_tint", fabric.vertex_color_use_as_albedo)
		sleeve.set_surface_override_material(surface, material)
		materials.append(material)


func pose(wrist: Vector3, shoulder: Vector3, elbow_direction: Vector3) -> void:
	var reach := wrist - shoulder
	var distance := reach.length()
	var axis := reach / distance
	var pole := (elbow_direction - axis * elbow_direction.dot(axis)).normalized()
	# Preserve the length ratio as the camera reaches past the neutral stance.
	var extension := maxf(1.0, (distance + 0.028) / (UPPER_LENGTH + FOREARM_LENGTH))
	var upper := UPPER_LENGTH * extension
	var forearm := FOREARM_LENGTH * extension
	var along := (upper * upper - forearm * forearm + distance * distance) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, upper * upper - along * along))
	elbow = shoulder + axis * along + pole * bend
	var bend_normal := axis.cross(pole).normalized()
	for material in materials:
		material.set_shader_parameter("wrist", wrist)
		material.set_shader_parameter("elbow", elbow)
		material.set_shader_parameter("shoulder", shoulder)
		material.set_shader_parameter("bend_normal", bend_normal)
