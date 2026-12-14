extends Node3D

const MODEL = preload("res://art/swaddle.glb")
const COTTON = preload("res://game/cotton.gdshader")
var fabrics: Array[ShaderMaterial] = []


func _ready() -> void:
	var scene := MODEL.instantiate()
	var bundle := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	bundle.owner = null
	bundle.reparent(self, false)
	scene.free()
	bundle.visibility_range_end = 15.0
	for surface in bundle.mesh.get_surface_count():
		var source := bundle.mesh.surface_get_material(surface) as StandardMaterial3D
		if source.resource_name in ["Knitted seafoam", "Cotton", "Teal ribbon"]:
			var yarn := ShaderMaterial.new()
			yarn.shader = COTTON
			yarn.set_shader_parameter("tint", source.albedo_color)
			yarn.set_shader_parameter("ribbed", source.resource_name != "Cotton")
			fabrics.append(yarn)
			bundle.set_surface_override_material(surface, yarn)
