"""Build the original skinned first-person hand and cloth sleeve meshes.

Run with Blender 4.3+:
blender --background --factory-startup --python tools/make_player_hands.py
"""
import json
import math
import struct
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

OUT = Path(__file__).resolve().parents[1] / "art/equipment"
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

# Fingers extend along +Y here, which becomes -Z in Godot. +Z is the back of the hand.
DIGITS = {
    "index": [(-.025, .077, .001), (-.032, .119, .004), (-.034, .148, .002), (-.034, .173, -.001)],
    "middle": [(-.005, .083, .003), (-.006, .130, .004), (-.006, .162, .001), (-.005, .185, -.003)],
    "ring": [(.016, .079, .001), (.020, .121, .002), (.022, .149, 0), (.023, .172, -.002)],
    "little": [(.035, .070, -.002), (.045, .104, -.001), (.049, .127, -.002), (.051, .146, -.005)],
    "thumb": [(-.035, .029, -.004), (-.054, .054, -.005), (-.068, .077, -.008), (-.078, .101, -.011)],
}
WIDTHS = {
    "index": [.0118, .0101, .0090],
    "middle": [.0120, .0107, .0094],
    "ring": [.0114, .0100, .0087],
    "little": [.0094, .0087, .0075],
    "thumb": [.0149, .0131, .0108],
}


def shader(name, color, roughness, vertex_color=False):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    bsdf = material.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = roughness
    if vertex_color:
        attr = material.node_tree.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Color"
        material.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return material


cloth = shader("Olive slate twill", (.08, .094, .076), .87, True)
cuff = shader("Elastic cuff", (.036, .041, .039), .87)
seam = shader("Sewn seam", (.05, .060, .051), .9)

parts = []


def active(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def ball(position, dimensions, orientation=None):
    rotation = orientation.to_matrix() if orientation else None
    parts.append((position, dimensions, rotation))


def skin_mesh():
    spacing = .00225
    minimum = np.array((-.108, -.047, -.038))
    maximum = np.array((.070, .202, .037))
    axes = [np.arange(low, high, spacing, dtype=np.float32) for low, high in zip(minimum, maximum)]
    coordinates = np.stack(np.meshgrid(*axes, indexing="ij"), axis=-1)
    field = np.full(coordinates.shape[:3], 1.0, dtype=np.float32)
    for center, radii, rotation in parts:
        space = coordinates - np.array(center, dtype=np.float32)
        if rotation is not None:
            space = space @ np.array(rotation, dtype=np.float32)
        scales = np.array(radii, dtype=np.float32)
        k0 = np.linalg.norm(space / scales, axis=-1)
        k1 = np.linalg.norm(space / (scales * scales), axis=-1)
        distance = k0 * (k0 - 1.0) / np.maximum(k1, 1e-5)
        distance = np.where(k0 < .0001, -min(radii), distance)
        blend = np.maximum(.005 - np.abs(field - distance), 0)
        field = np.minimum(field, distance) - blend * blend / .020

    corners = [(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0),
               (0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)]
    tetrahedra = [(0, 1, 2, 6), (0, 2, 3, 6), (0, 3, 7, 6),
                  (0, 7, 4, 6), (0, 4, 5, 6), (0, 5, 1, 6)]
    nx, ny, nz = field.shape
    corners_at = [field[x:nx - 1 + x, y:ny - 1 + y, z:nz - 1 + z] for x, y, z in corners]
    states = np.stack([samples < 0 for samples in corners_at], axis=0)
    cells = np.argwhere(np.any(states, axis=0) & ~np.all(states, axis=0))
    vertices, faces, edges = [], [], {}
    for ix, iy, iz in cells.tolist():
        sample = [float(field[ix + x, iy + y, iz + z]) for x, y, z in corners]
        positions = [Vector((axes[0][ix + x], axes[1][iy + y], axes[2][iz + z]))
                     for x, y, z in corners]
        ids = [((ix + x) * ny + iy + y) * nz + iz + z for x, y, z in corners]

        def cut(a, b):
            key = tuple(sorted((ids[a], ids[b])))
            if key not in edges:
                point = positions[a].lerp(positions[b], sample[a] / (sample[a] - sample[b]))
                edges[key] = len(vertices)
                vertices.append(point)
            return edges[key]

        for tetra in tetrahedra:
            inside = [index for index in tetra if sample[index] < 0]
            outside = [index for index in tetra if sample[index] >= 0]
            if not inside or not outside:
                continue
            outward = positions[outside[0]] - positions[inside[0]]
            if len(inside) == 2:
                a, b = inside
                c, d = outside
                ring = [cut(a, c), cut(a, d), cut(b, d), cut(b, c)]
            else:
                one, many = (inside, outside) if len(inside) == 1 else (outside, inside)
                ring = [cut(one[0], index) for index in many]
            p, q, r = (vertices[index] for index in ring[:3])
            if (q - p).cross(r - p).dot(outward) < 0:
                ring.reverse()
            faces.append(ring)
    mesh = bpy.data.meshes.new("Continuous hand surface")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Hand skin", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


ball((0, .018, -.003), (.034, .045, .021))
ball((.001, .047, -.002), (.043, .037, .022))
ball((.002, .064, .000), (.045, .026, .016))
# The radial mound of the thumb and the two bony wrist landmarks.
ball((-.030, .030, -.010), (.018, .031, .017))
ball((-.026, -.002, .001), (.009, .016, .012))
ball((.026, -.001, .002), (.009, .014, .014))
ball((-.024, .044, -.011), (.022, .031, .016))
ball((.024, .037, -.010), (.021, .035, .014))
ball((-.002, -.014, -.003), (.030, .029, .019))
for name, coordinates in DIGITS.items():
    radii = WIDTHS[name]
    if name != "thumb":
        # Slight raised tendons converge toward the wrist. Give the palm pads
        # separate volumes, leaving a shallow hollow through the center.
        root = Vector(coordinates[0])
        origin = Vector((root.x * .39, .008, .014))
        knuckle = root + Vector((0, -.004, .015))
        tendon = knuckle - origin
        ball(origin.lerp(knuckle, .55), (.0038, tendon.length * .48, .0046),
             tendon.to_track_quat("Y", "Z"))
        ball(root + Vector((0, -.008, -.010)), (.0127, .014, .010))
    for index, radius in enumerate(radii):
        start, end = Vector(coordinates[index]), Vector(coordinates[index + 1])
        direction = end - start
        # Overlap successive ellipsoids to make a continuous hand.
        half_length = direction.length * .55 + radius * .63
        center = start.lerp(end, .46 if index == 2 else .5)
        if index == 2:
            half_length = direction.length * .46 + radius * .28
            ball(end - .17 * direction + Vector((0, 0, -.0013)),
                 (radius * .86, radius * .78, radius * .75), direction.to_track_quat("Y", "Z"))
        ball(center, (radius, half_length, radius * .85), direction.to_track_quat("Y", "Z"))
        if index < 2:
            ball(end + Vector((0, 0, .0010)), (radius * .92, radius * .79, radius * .92))
        if index == 0 and name != "thumb":
            ball(start + Vector((0, -.006, .007)), (radius * 1.04, radius * 1.14, radius * .96))

hand = skin_mesh()
active(hand)
smooth = hand.modifiers.new("Skin smoothing", "SMOOTH")
smooth.factor = .58
smooth.iterations = 5
bpy.ops.object.modifier_apply(modifier=smooth.name)
decimate = hand.modifiers.new("Game geometry", "DECIMATE")
decimate.ratio = .43
bpy.ops.object.modifier_apply(modifier=decimate.name)
bone_names = ["palm"]
bone_ranges = [(Vector((0, 0, 0)), Vector((0, .073, 0)))]
parent_indices = [-1]
for name, coordinates in DIGITS.items():
    parent = 0
    for index, (first, last) in enumerate(zip(coordinates, coordinates[1:])):
        bone_names.append(f"{name}_{index + 1}")
        bone_ranges.append((Vector(first), Vector(last)))
        parent_indices.append(parent)
        parent = len(bone_names) - 1


def distance_to(segment, point):
    first, last = segment
    direction = last - first
    t = max(0, min(1, (point - first).dot(direction) / direction.length_squared))
    return (first.lerp(last, t) - point).length


def color_skin(x, y, z):
    # Paint capillary colour around moving joints, fine transverse folds on
    # their flexor sides and muted veins under the back of the hand.
    joint, fold, vein = 0., 0., 0.
    for name, digit in DIGITS.items():
        for i, (a, b, c) in enumerate(digit):
            if abs(x-a) > .026 or abs(y-b) > .025:
                continue
            joint = max(joint, math.exp(-((x-a)/.012)**2 - ((y-b)/.011)**2))
            if i < 3:
                f = y-b + 7*(x-a)**2 + .0008*math.sin(x*327)
                fold = max(fold, math.exp(-(f/.0015)**2 - ((x-a)/.010)**2))
        if name != "thumb" and y < .070 and z > .010:
            v = digit[0][0] * (.43 + y*7.4) + .003*math.sin(y*119 + x*60)
            vein += math.exp(-((v-x)/.0024)**2) * math.exp(-((y-.032)/.030)**2)
    grain = .012 * math.sin(x*740 + y*261 + z*550) * math.sin(y*990 - z*312)
    warmth = .036 * joint + .036 * max(0., min(1., -z/.019))
    shade = grain - .056*fold - .025*vein
    return (.452 + shade + warmth - .018*vein, .274 + .76*shade - .5*warmth,
            .202 + .59*shade - .21*warmth + .016*vein, 1.0)


def skin_weights(point):
    candidates = []
    for digit, (name, coordinates) in enumerate(DIGITS.items()):
        start = Vector(coordinates[0])
        offset = (point - start).dot((Vector(coordinates[1]) - start).normalized())
        if offset < -.015:
            continue
        joints = [digit * 3 + i for i in (1, 2, 3)]
        distances = [distance_to(bone_ranges[joint], point) for joint in joints]
        if min(distances) < .023:
            candidates.append((min(distances), joints, distances, offset))
    if not candidates:
        return [0, 0, 0, 0], [1, 0, 0, 0]
    _, joints, distances, offset = min(candidates, key=lambda row: row[0])
    # Keep the shared web close to the palm until a finger separates.
    t = min(1., max(0., (offset + .009) / .027))
    palm = 1 - t*t*(3-2*t)
    weights = [math.exp(-((d - min(distances)) / .007) ** 2) for d in distances]
    weights = [w / sum(weights) * (1 - palm) for w in weights]
    return [*joints, 0], [*weights, palm]


for face in hand.data.polygons:
    face.use_smooth = True
nails = []
# Curved nails are skinned to the distal bones with individually shaped edges.
for name, coordinates in DIGITS.items():
    first, last = Vector(coordinates[-2]), Vector(coordinates[-1])
    length = (last - first).length
    direction = (last - first).normalized()
    across = direction.cross(Vector((0, 0, 1))).normalized()
    radius = WIDTHS[name][-1]
    verts = []
    columns = 10
    rows = 11
    for j in range(rows):
        t = j / (rows - 1)
        narrow = (.60 + .36 * math.sin(math.pi * t * .80))
        for i in range(columns):
            edge = (i / (columns - 1) - .5) * 2
            p = first + direction * (length * (.36 + .56 * t))
            if j == rows - 1:
                p -= direction * (edge * edge) * .0019
            p += across * (edge * radius * .64 * narrow)
            p.z += radius * (.93 - .19 * edge * edge - .20 * t * t)
            verts.append(tuple(p))
    faces = []
    for j in range(rows - 1):
        for i in range(columns - 1):
            k = j * columns + i
            faces.append([k, k + 1, k + columns + 1, k + columns])
    mesh = bpy.data.meshes.new(f"{name.title()} nail")
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(mesh.name, mesh)
    bpy.context.collection.objects.link(obj)
    for face in mesh.polygons:
        face.use_smooth = True

    nails.append((obj, bone_names.index(f"{name}_3"), (rows - 2) * (columns - 1)))

# Low-cost irregular cloth rings provide a proper forearm silhouette and cuff.
verts = []
sides = 72
rings = 65
for j in range(rings):
    t = j / (rings - 1)
    y = t * .36
    for i in range(sides):
        a = i * math.tau / sides
        fold = (.0025 * math.sin(a * 7 + t * 17) + .0018 * math.sin(a * 10 - t * 26))
        fold *= (.2 + .8 * min(1, t * 6))
        # Narrow compression folds around the crook, diagonal creases on the
        # forearm and raised edges on the elastic wrist binding.
        for center, angle, height in [(.14, .3, .004), (.22, 2.1, .0047),
                                       (.33, 1.1, .003), (.43, 3.0, .005), (.54, 1.5, .004)]:
            d = (t - center - .027 * math.sin(a + angle)) / .021
            fold += height * (math.exp(-d*d) - .64*math.exp(-(d-.99)**2))
        if j < 7:
            fold = .00092 * math.sin(a * 24) + (.0014 if j in (1, 5) else 0)
        if j in (7, 8):
            fold += .003
        rx = .036 + .032 * math.sin(t * math.pi * .51) + fold
        rz = .031 + .028 * math.sin(t * math.pi * .51) + fold
        verts.append((rx * math.cos(a), y, rz * math.sin(a)))
faces = []
for j in range(rings - 1):
    for i in range(sides):
        n = (i + 1) % sides
        faces.append([j * sides + i, (j + 1) * sides + i, (j + 1) * sides + n, j * sides + n])
mesh = bpy.data.meshes.new("Tailored sleeve surface")
mesh.from_pydata(verts, [], faces)
sleeve = bpy.data.objects.new("Sleeve", mesh)
bpy.context.collection.objects.link(sleeve)
for material in [cloth, cuff, seam]:
    mesh.materials.append(material)
surface = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
for vertex in mesh.vertices:
    x, y, z = vertex.co
    t = .007 * math.sin(x * 851 + y * 633 + z * 135) + .007 * math.sin(y * 468 - z * 119)
    surface.data[vertex.index].color = (.093 + t, .102 + t, .086 + t, 1)
for face in mesh.polygons:
    j, i = divmod(face.index, sides)
    face.material_index = 1 if j < 6 else (2 if i in (12, 13) or (j in (6, 8) and i % 3 != 0) else 0)
    face.use_smooth = True

OUT.mkdir(parents=True, exist_ok=True)
active(sleeve)
bpy.ops.export_scene.gltf(filepath=str(OUT / "sleeve.glb"), export_format="GLB", use_selection=True,
                          export_texcoords=False, export_animations=False)
# Write standard glTF skinning directly so the three joint weights on each
# finger remain identical across Blender versions and Godot's importer.
def write_hand_glb(filename, left=False):
    basis = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
    mirror = Matrix.Diagonal(Vector((-1 if left else 1, 1, 1)))
    geometry_basis = mirror @ basis
    nodes = [{"name": "HandSkeleton", "children": [1]}]
    doc = {"asset": {"version": "2.0", "generator": "Gremlin Slayer hand authoring"},
           "scenes": [{"nodes": [0]}], "scene": 0, "nodes": nodes, "meshes": [],
           "buffers": [{}], "bufferViews": [], "accessors": [], "skins": [], "materials": []}

    for name, color, roughness in [
        ("Tonal skin", (1, 1, 1, 1), .69),
        ("Semi-matte fingernails", (.51, .309, .252, 1), .35),
        ("Fingernail tips", (.622, .479, .386, 1), .43)
    ]:
        doc["materials"].append({"name": name, "pbrMetallicRoughness": {
            "baseColorFactor": color, "metallicFactor": 0.0, "roughnessFactor": roughness}})
    data = bytearray()

    def accessor(array, kind, component=5126, limits=False, normalized=False):
        while len(data) % 4:
            data.append(0)
        view = len(doc["bufferViews"])
        payload = array.tobytes()
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(data), "byteLength": len(payload)})
        data.extend(payload)
        index = len(doc["accessors"])
        result = {"bufferView": view, "componentType": component, "count": len(array), "type": kind}
        if limits:
            result.update(min=array.min(axis=0).tolist(), max=array.max(axis=0).tolist())
        if normalized:
            result["normalized"] = True
        doc["accessors"].append(result)
        return index

    matrices = []
    for name, (head, tail), parent in zip(bone_names, bone_ranges, parent_indices):
        rotation = (tail - head).to_track_quat("Y", "Z").to_matrix()
        # Reflect the bone in both spaces so the left bind pose stays right-handed.
        matrix = (geometry_basis @ rotation @ mirror).to_4x4()
        matrix.translation = geometry_basis @ head
        local = matrices[parent].inverted() @ matrix if parent >= 0 else matrix
        node_index = len(nodes)
        q = local.to_quaternion()
        nodes.append({"name": name, "translation": list(local.translation), "rotation": [q.x, q.y, q.z, q.w]})
        if parent >= 0:
            nodes[parent + 1].setdefault("children", []).append(node_index)
        matrices.append(matrix)
    inverse = np.array([np.array(m.inverted()).T.flatten() for m in matrices], dtype="<f4")
    doc["skins"].append({"joints": list(range(1, len(matrices) + 1)),
                         "inverseBindMatrices": accessor(inverse, "MAT4"), "skeleton": 1})

    def mesh(obj, joint=-1, tip_start=-1):
        source = obj.data
        source.calc_loop_triangles()
        points = np.array([list(geometry_basis @ v.co) for v in source.vertices], dtype="<f4")
        normals = np.array([list(geometry_basis @ v.normal) for v in source.vertices], dtype="<f4")
        weighting = [skin_weights(v.co) if joint < 0 else ([joint, 0, 0, 0], [1, 0, 0, 0])
                     for v in source.vertices]
        joints = np.array([w[0] for w in weighting], dtype=np.uint8)
        weights = np.array([w[1] for w in weighting], dtype="<f4")
        attrs = {"POSITION": accessor(points, "VEC3", limits=True), "NORMAL": accessor(normals, "VEC3"),
                 "JOINTS_0": accessor(joints, "VEC4", 5121), "WEIGHTS_0": accessor(weights, "VEC4")}
        material_indices = {}
        if joint < 0:
            rgba = np.array([color_skin(*v.co) for v in source.vertices])
            rgba = np.clip(np.round(rgba * 255), 0, 255).astype(np.uint8)
            # Rest-space coordinates stay glued to the skin as the fingers flex.
            uvs = points[:, [0, 2]] + points[:, 1:2] * np.array([.59, .43])
            attrs["TEXCOORD_0"] = accessor((uvs * 17 + 3).astype("<f4"), "VEC2")
            attrs["COLOR_0"] = accessor(rgba, "VEC4", 5121, normalized=True)
        for triangle in source.loop_triangles:
            material = 0 if joint < 0 else (2 if triangle.polygon_index >= tip_start else 1)
            winding = list(triangle.vertices)
            material_indices.setdefault(material, []).extend(winding[::-1] if left else winding)
        assert len(points) <= 65535
        primitives = []
        for material, indices in material_indices.items():
            index_array = np.array(indices, dtype="<u2")
            primitives.append({"attributes": attrs, "indices": accessor(index_array, "SCALAR", 5123),
                               "material": material})
        nodes[0]["children"].append(len(nodes))
        nodes.append({"name": obj.name, "mesh": len(doc["meshes"]), "skin": 0})
        doc["meshes"].append({"primitives": primitives})

    mesh(hand)
    for nail_obj, joint, tip_start in nails:
        mesh(nail_obj, joint, tip_start)
    doc["buffers"][0]["byteLength"] = len(data)
    packed_json = json.dumps(doc, separators=(",", ":")).encode()
    packed_json += b" " * (-len(packed_json) % 4)
    data.extend(b"\0" * (-len(data) % 4))
    header = struct.pack("<5I", 0x46546C67, 2, 28 + len(packed_json) + len(data), len(packed_json), 0x4E4F534A)
    (OUT / filename).write_bytes(header + packed_json + struct.pack("<2I", len(data), 0x004E4942) + data)


write_hand_glb("hand.glb")
write_hand_glb("hand_left.glb", left=True)
