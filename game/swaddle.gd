extends Node3D

# The child lies across the cot with its face turned toward the approach.
# Bake the soft pieces together by material. Only the bundle breathes.
var parts := {}


func fabric(hex: String, sheen := .86) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = sheen
	return m


func soft(p: Vector3, scale3: Vector3, material: Material, tilt := 0.0) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 20
	sphere.rings = 12
	if not parts.has(material):
		parts[material] = SurfaceTool.new()
		parts[material].begin(Mesh.PRIMITIVE_TRIANGLES)
	var b := Basis(Vector3.BACK, tilt) * Basis.from_scale(scale3)
	parts[material].append_from(sphere,0,Transform3D(b,p))


func _ready() -> void:
	var wool := fabric("#e4ddc2")
	var border := fabric("#538881")
	var skin := fabric("#d99977",.64)
	var cheek := fabric("#d88470")
	var brow := fabric("#513735")
	var brass := fabric("#edb666",.35)
	soft(Vector3(-.09,0,0),Vector3(.325,.135,.146),wool)
	for i in 5:
		var p := Vector3(-.275+i*.075,.028,0)
		soft(p,Vector3(.113,.118,.148),border,-.38)
		soft(p+Vector3(.014,.004,.002),Vector3(.108,.117,.149),wool,-.38)
	soft(Vector3(.086,.011,0),Vector3(.101,.128,.145),border,.26)
	var face := Vector3(.21,.063,.043)
	soft(face+Vector3(0,-.021,-.064),Vector3(.157,.148,.142),wool)
	soft(face+Vector3(.045,.005,-.043),Vector3(.13,.131,.131),border)
	soft(face,Vector3(.117,.115,.109),skin)
	soft(face+Vector3(.082,.013,.025),Vector3(.068,.119,.095),wool)
	soft(face+Vector3(.142,.018,.018),Vector3(.046,.048,.046),border)
	for side in [-1.0,1.0]:
		soft(face+Vector3(-.02,side*.101,0),Vector3(.024,.022,.021),skin)
		soft(face+Vector3(-.026,side*.061,.083),Vector3(.018,.023,.008),cheek)
		for i in range(-3,4):
			soft(face+Vector3(.008+.0006*i*i,side*.043+i*.006,.101-i*side*.0023),
				Vector3(.0023,.0048,.003),brow)
	soft(face+Vector3(-.009,0,.106),Vector3(.014,.016,.012),skin)
	soft(face+Vector3(-.051,0,.101),Vector3(.026,.038,.012),border)
	soft(face+Vector3(-.051,0,.116),Vector3(.016,.016,.011),brass)
	for material in parts:
		var mesh := MeshInstance3D.new()
		mesh.mesh = parts[material].commit()
		mesh.material_override = material
		mesh.visibility_range_end = 15.0
		add_child(mesh)
	parts.clear()
