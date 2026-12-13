"""Author the original A-30 field camera model.

Run with Blender 4.3+:
blender --background --factory-startup --python tools/make_camera_model.py
"""
from collections import defaultdict
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[1] / "art/equipment"
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)


def world(vector):
    """Convert +Y-up game coordinates to Blender coordinates."""
    x, y, z = vector
    return (x, -z, y)


def finish(name, rgb, metal=0.0, roughness=0.5):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = roughness
    return material


shell = finish("Magnesium · graphite", (.073, .084, .094), .28, .41)
frame = finish("Anodized cage", (.048, .061, .064), .53, .43)
edge = finish("Milled edges", (.19, .22, .23), .76, .34)
rubber = finish("Molded black rubber", (.031, .037, .041), .01, .78)
rubber_edge = finish("Knurled rubber", (.045, .052, .054), .05, .67)
polymer = finish("Fiber composite", (.068, .078, .075), .13, .59)
black = finish("Seals and recesses", (.014, .021, .024), .12, .57)
warm = finish("Copper witness marks", (.39, .163, .061), .55, .37)
gold = finish("SD contacts", (.61, .34, .105), .72, .31)
glass = finish("Coated optical glass", (.041, .078, .103), .59, .14)
optics_inner = finish("Secondary lens coating", (.068, .032, .091), .63, .17)
diffuser = finish("Flash diffuser", (.73, .82, .84), .08, .33)
blue = finish("Blue SD shell", (.009, .024, .112), .24, .39)
blue_edge = finish("SD injection mold edge", (.017, .052, .157), .23, .37)
print_light = finish("Screen printing", (.65, .69, .64), .19, .5)

pieces = defaultdict(list)
group = "CameraBody"


def put(obj, material):
    obj.data.materials.append(material)
    pieces[group].append(obj)
    return obj


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def bevel(obj, radius, smooth=False):
    if radius:
        modifier = obj.modifiers.new("Machined bevel", "BEVEL")
        modifier.width = radius
        modifier.segments = 3 if radius >= .003 else (2 if radius >= .001 else 1)
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    if smooth or radius:
        for face in obj.data.polygons:
            face.use_smooth = True
        modifier = obj.modifiers.new("Face normals", "WEIGHTED_NORMAL")
        modifier.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def block(pos, dimensions, material, radius=.003, rotation=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=world(pos))
    obj = bpy.context.object
    obj.dimensions = world((dimensions[0], dimensions[1], -dimensions[2]))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bevel(obj, radius)
    if rotation:
        axis, angle = rotation
        obj.rotation_mode = "AXIS_ANGLE"
        obj.rotation_axis_angle = (angle, *world(axis))
    return put(obj, material)


def barrel(pos, radius, depth, material, axis=(0, 0, 1), segments=40, lip=.0012):
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments, radius=radius, depth=depth, location=world(pos))
    obj = bpy.context.object
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector(world(axis)).to_track_quat("Z", "Y")
    bevel(obj, lip, True)
    return put(obj, material)


def brace(start, end, width, depth, material):
    first, last = Vector(world(start)), Vector(world(end))
    center = (first + last) * .5
    # block() takes game coordinates and a local +Y length.
    x, y, z = center
    obj = block((x, z, -y), (width, (last - first).length, depth), material, .006)
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = (last - first).to_track_quat("Z", "Y")
    return obj


def screw(pos, axis=(0, 0, 1), radius=.006):
    barrel(pos, radius * 1.22, .003, black, axis, 16, .0005)
    face = tuple(p + a * .002 for p, a in zip(pos, axis))
    barrel(face, radius, .0027, edge, axis, 24, .00055)
    face = tuple(p + a * .0016 for p, a in zip(face, axis))
    barrel(face, radius * .45, .00065, black, axis, 6, 0)


# Cast shell, separate control surfaces, screen frame and grip.
block((-.011, -.003, -.004), (.336, .218, .176), shell, .024)
block((.151, -.014, -.015), (.107, .206, .207), rubber, .033)
block((-.011, -.100, -.002), (.326, .025, .172), frame, .011)
block((-.019, .095, .001), (.286, .036, .159), frame, .011)
block((-.036, -.002, .087), (.247, .164, .017), black, .011)
block((-.036, -.002, .096), (.235, .152, .008), edge, .006)
block((-.036, -.002, .101), (.228, .145, .009), black, .005)
block((.151, .043, .085), (.063, .089, .018), rubber_edge, .009)
for index in range(7):
    block((.162, .067 - index * .0065, .096), (.038, .0023, .0025), rubber, .001)

# Rear D-pad, menu buttons, live view toggle, a locator for the access LED.
barrel((.111, -.019, .095), .026, .009, black)
barrel((.111, -.019, .101), .022, .007, shell)
barrel((.111, -.019, .106), .009, .003, edge, segments=28)
for index in range(4):
    angle = index * pi / 2
    block((.111 + .015 * cos(angle), -.019 + .015 * sin(angle), .105),
          (.0031, .0031, .0019), print_light, .00055)
for x, y in [(0.094, .063), (0.094, .042), (0.111, -.064), (.154, -.057), (-.167, .052), (-.167, .025)]:
    barrel((x, y, .088), .0073, .007, black, segments=20)
    barrel((x, y, .093), .0053, .005, rubber_edge, segments=20)
for x in [-.153, .147]:
    screw((x, -.090, .085), radius=.004)
for y in [-.063, .009]:
    screw((.201, y, -.041), axis=(1, 0, 0), radius=.0044)

# Raised viewfinder, accessory shoe, flash support and frosted flash head.
block((-.013, .109, .050), (.091, .073, .097), shell, .016)
block((-.013, .120, .101), (.075, .048, .018), rubber, .01)
block((-.013, .120, .112), (.042, .025, .006), optics_inner, .006)
block((-.014, .146, .012), (.062, .008, .057), edge, .003)
block((-.014, .151, .013), (.047, .007, .045), black, .002)
for side in [-1, 1]:
    block((-.014 + side * .029, .188, .011), (.014, .098, .027), frame, .006,
          rotation=((1, 0, 0), .25))
    screw((-.014 + side * .038, .174, .006), (side, 0, 0), .0045)
block((-.014, .245, -.025), (.116, .057, .062), shell, .009)
block((-.014, .245, -.055), (.103, .043, .009), black, .004)
block((-.014, .245, .007), (.091, .033, .006), frame, .004)
for index in range(4):
    block((-.045 + index * .021, .244, .011), (.013, .003, .002), rubber_edge, .001)
group = "FlashEmitter"
block((-.014, .245, -.061), (.094, .036, .006), diffuser, .003)
for index in range(10):
    block((-.056 + index * .0093, .245, -.064), (.0015, .032, .0017), print_light, .0005)
group = "CameraBody"

# Machined focus and zoom barrels. Ribbed grips are geometry in silhouette.
lens_x = -.018
for z, radius, width, material in [
    (-.102, .116, .035, edge), (-.130, .109, .041, shell), (-.161, .112, .024, black),
    (-.207, .112, .074, rubber), (-.251, .100, .025, shell), (-.281, .100, .034, rubber),
    (-.303, .105, .007, warm), (-.325, .107, .041, shell), (-.348, .113, .014, black),
    (-.357, .107, .009, frame), (-.361, .092, .006, black), (-.364, .081, .003, optics_inner),
    (-.366, .071, .003, glass)
]:
    group = "FocusRing" if z == -.281 else "CameraBody"
    barrel((lens_x, .002, z), radius, width, material, segments=56)
for z, radius, width, count in [(-.207, .110, .068, 48), (-.281, .099, .031, 42)]:
    group = "FocusRing" if z == -.281 else "CameraBody"
    for index in range(count):
        angle = index * 2 * pi / count
        block((lens_x + cos(angle) * radius, .002 + sin(angle) * radius, z),
              (.005, .005, width), rubber_edge, .0009, rotation=((0, 0, 1), angle))
group = "CameraBody"
for angle in [0, pi * .5, pi, pi * 1.5]:
    block((lens_x + .103 * cos(angle), .002 + .103 * sin(angle), -.263),
          (.004, .004, .011), print_light, .001, rotation=((0, 0, 1), angle))
screw((.129, .049, -.106), axis=(0, 0, -1), radius=.004)

# Drive dial, hot shoe fasteners and shutter release on the hand grip.
group = "DriveDial"
barrel((-.115, .120, .010), .032, .017, edge, (0, 1, 0), 36)
barrel((-.115, .132, .010), .034, .017, rubber, (0, 1, 0), 36)
for index in range(24):
    angle = index * 2 * pi / 24
    block((-.115 + .033 * cos(angle), .132, .010 + .033 * sin(angle)),
          (.0048, .012, .0048), rubber_edge, .0008, rotation=((0, 1, 0), -angle))
block((-.118, .142, .030), (.005, .002, .008), warm, .0005)
group = "CameraBody"
barrel((.129, .111, -.014), .024, .017, shell, (0, 1, 0), 28)
group = "ShutterButton"
barrel((.129, .120, -.014), .013, .008, edge, (0, 1, 0), 28)
barrel((.129, .124, -.014), .010, .001, rubber, (0, 1, 0), 28, .0003)
group = "CameraBody"
barrel((.140, .103, .044), .011, .011, rubber_edge, (0, 1, 0), 24)
block((.018, .110, .044), (.047, .008, .032), black, .004)

# Dioptre hood, amber alignment stripe and the gasket around the viewfinder.
block((-.013, .120, .115), (.058, .037, .010), black, .004)
block((-.013, .120, .120), (.046, .028, .006), glass, .003)
block((-.013, .122, .124), (.029, .018, .003), optics_inner, .001)
for side in [-1, 1]:
    block((-.013 + side * .034, .120, .115), (.011, .047, .021), rubber, .004)
    block((-.013, .120 + side * .020, .115), (.073, .009, .021), rubber, .004)
    barrel((-.014 + side * .044, .244, .008), .004, .005, edge, segments=16)
    # Hinged strap eyes with exposed pins at the ends.
    x = side * .197 + .012
    block((x, .064, -.029), (.019, .023, .040), frame, .004)
    barrel((x, .064, -.012), .006, .016, edge, segments=16)
    block((x + side * .009, .064, -.029), (.008, .010, .025), black, .002)
for i in range(13):
    block((-.046 + .0054 * i, .263, .006), (.0027, .006, .003), black, .0006)
# Flash capacitor status window, vent slots, PC sync socket and weather seals.
block((-.014, .245, .010), (.074, .023, .005), black, .002)
for i in range(5):
    block((-.041 + i * .014, .238, .013), (.010, .002, .001), warm if i == 0 else edge, .0003)
for i in range(6):
    block((-.178, .018 + .008 * i, -.030), (.006, .003, .054), black, .0008)
barrel((-.182, -.053, -.051), .016, .009, edge, (-1,0,0), 28)
barrel((-.187, -.053, -.051), .012, .004, rubber, (-1,0,0), 24)
barrel((-.190, -.053, -.051), .007, .005, black, (-1,0,0), 18)
# Rear thumb wheel with a hairline index and engraved exposure scale.
barrel((.067, .095, .082), .021, .016, black, segments=32)
barrel((.067, .095, .091), .016, .006, rubber_edge, segments=32)
for i in range(22):
    a = i * 2 * pi / 22
    block((.067 + .018*cos(a), .095 + .018*sin(a), .092), (.003, .0025, .005),
          warm if i == 6 else edge, .00045, rotation=((0,0,1),a))
for i in range(9):
    x = -.133 + i * .0065
    block((x, .091, .087), (.0016, .007 if i % 4 == 0 else .004, .002),
          warm if i == 4 else print_light, .0003)

# Lower composite camera cage and a sculpted shoulder brace.
block((.002, -.140, -.034), (.342, .041, .298), frame, .007)
block((.002, -.117, -.018), (.266, .030, .204), edge, .005)
block((.007, -.167, -.023), (.218, .029, .242), black, .005)
for z in [-.154, -.109, -.065, -.022, .022, .066]:
    for side in [-1, 1]:
        block((side * .148, -.133, z), (.040, .043, .017), edge, .0020)
        block((side * .173, -.144, z + .0087), (.0045, .027, .018), black, .0012)
block((.018, -.185, .185), (.090, .065, .392), polymer, .018)
block((.018, -.166, .244), (.103, .028, .278), rubber, .010)
brace((.016, -.225, .078), (.016, -.321, .315), .070, .030, frame)
brace((.016, -.317, .309), (.016, -.314, .401), .074, .040, polymer)
brace((.016, -.174, .353), (.016, -.313, .401), .088, .037, polymer)
block((.015, -.257, .405), (.117, .170, .038), rubber, .016)
block((.015, -.258, .422), (.108, .157, .011), rubber_edge, .010)
for index in range(8):
    block((.017, -.194 - index * .017, .428), (.084, .005, .003), black, .0014)
for z in [.122, .191, .260, .328]:
    screw((.064, -.184, z), (1, 0, 0), .005)
block((.127, -.214, .060), (.092, .129, .077), polymer, .014, rotation=((1, 0, 0), -.25))
for index in range(5):
    block((.131, -.173 - index * .015, .025), (.068, .005, .018), rubber_edge, .002)
block((-.039, -.176, -.147), (.152, .049, .099), rubber_edge, .012)
for index in range(5):
    block((-.039, -.202, -.183 + index * .016), (.131, .006, .006), black, .002)

# Port-side card well, eject spring, and the separate hinged cover.
block((-.181, -.034, .025), (.017, .111, .095), black, .008)
block((-.190, -.037, .029), (.008, .071, .017), edge, .003)
block((-.195, -.037, .029), (.004, .063, .010), black, .0012)
block((-.197, -.037, .039), (.005, .042, .004), blue_edge, .0010)
for index in range(6):
    block((-.197, -.056 + index * .0075, .027), (.002, .003, .004), gold, .0004)
barrel((-.198, -.029, .080), .0042, .089, edge, (0, 1, 0), 20)
for y in [-.076, .013]:
    screw((-.200, y, .068), (-1, 0, 0), .0032)
group = "CardDoor"
block((-.203, -.030, .039), (.014, .100, .078), shell, .007)
block((-.211, -.018, .043), (.005, .056, .046), rubber, .005)
block((-.210, -.077, .031), (.006, .005, .055), edge, .0010)
for n in range(5):
    block((-.214, -.019 + n * .006, .036), (.003, .0025, .028), rubber_edge, .001)
group = "BlueCard"
# Full-size SD, long axis along the insertion rail. The UVs trace the
# supplied photograph in pixel coordinates. Keep the two side notches,
# sliding lock and gold contact rail in geometry, even on ejected cards.
outline = [
    (185, 6), (894, 6), (1045, 158), (1045, 370), (1019, 370), (1019, 436),
    (1045, 436), (1045, 1162), (1033, 1182), (1014, 1190), (707, 1190),
    (691, 1178), (607, 1178), (587, 1190), (177, 1190), (155, 1171),
    (155, 551), (185, 551), (185, 290), (155, 290), (155, 37), (165, 17)
]
points = [((600 - v) / 15000, (600 - u) / 15000) for u, v in reversed(outline)]
n = len(points)
vertices = [world((x, y, z)) for z in [-.0034, .0034] for x, y in points]
faces = [tuple(reversed(range(n))), tuple(range(n, 2*n))]
for i in range(n):
    j = (i + 1) % n
    faces.append((i, j, j + n, i + n))
mesh = bpy.data.meshes.new("SD injection mould")
mesh.from_pydata(vertices, [], faces)
card = bpy.data.objects.new("Card shell", mesh)
bpy.context.collection.objects.link(card)
activate(card)
bevel(card, .00039)
put(card, blue)
face = bpy.data.meshes.new("Printed SD face")
face.from_pydata([world((x, y, .00343)) for x, y in points], [], [tuple(range(n))])
uv = face.uv_layers.new(name="Label UV")
for loop in face.loops:
    u, v = outline[n - 1 - loop.vertex_index]
    uv.data[loop.index].uv = (u / 1200, 1 - v / 1200)
label = bpy.data.objects.new("SD label", face)
bpy.context.collection.objects.link(label)
put(label, finish("SD fascia", (1, 1, 1), 0, .46))
block((.0165, .0289, 0), (.0071, .0026, .0064), print_light, .00045)
for i in range(9):
    y = .024 - .0058 * i
    x = .0295 - (.003 if i in (0, 8) else 0)
    block((x, y, -.00349), (.014, .0046, .0005), gold, .00023)
    block((x, y - .0027, -.00391), (.016, .0007, .0014), blue_edge, .0003)
block((-.036, 0, -.0035), (.0021, .041, .0008), blue_edge, .0003)

pivots = {
    "CameraBody": (0, 0, 0),
    "ShutterButton": (.129, .120, -.014),
    "CardDoor": (-.198, -.029, .080),
    "BlueCard": (0, 0, 0),
    "DriveDial": (-.115, .120, .010),
    "FocusRing": (-.018, .002, -.281),
    "FlashEmitter": (0, 0, 0),
}
for name, objects in pieces.items():
    parent = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(parent)
    parent.location = world(pivots[name])
    bpy.context.view_layer.update()
    by_material = defaultdict(list)
    for obj in objects:
        by_material[obj.data.materials[0].name].append(obj)
    for material, objects_by_material in by_material.items():
        activate(objects_by_material[0])
        for obj in objects_by_material[1:]:
            obj.select_set(True)
        if len(objects_by_material) > 1:
            bpy.ops.object.join()
        obj = bpy.context.object
        if material != "SD fascia":
            while obj.data.uv_layers:
                obj.data.uv_layers.remove(obj.data.uv_layers[0])
        obj.name = f"{name} · {material}"
        obj.parent = parent
        obj.matrix_parent_inverse = parent.matrix_world.inverted()

OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT / "relay_camera.glb"), export_format="GLB",
                          export_texcoords=True, export_tangents=False, export_animations=False)
