"""Author the original station gremlin and its articulated game mesh in Blender."""
import math
import random
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[1] / "art/creatures"
rng = random.Random(90215)
TAU = math.tau
HIDE = (0.056, 0.048, 0.046)
OCHRE = (0.42, 0.233, 0.103)
BONE = (0.54, 0.389, 0.244)
MEMBRANE = (0.56, 0.238, 0.164)
CLAW = (0.015, 0.011, 0.012)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def pigment(point, dark=HIDE, light=OCHRE, amount=0.0):
    x, y, z = point
    wrinkle = math.sin(47 * x + 31 * z + 11 * y) * math.sin(38 * z - 23 * y)
    blotch = math.sin(19 * x - 27 * z + math.sin(26 * y)) * math.sin(13 * x + 22 * z)
    t = min(1.0, max(0.0, amount + 0.24 * blotch))
    return tuple(max(0.01, value * (1.0 + 0.23 * wrinkle)) for value in mix(dark, light, t))


def material(name, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    surface = mat.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Roughness"].default_value = roughness
    attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Pigment"
    mat.node_tree.links.new(attr.outputs["Color"], surface.inputs["Base Color"])
    return mat


def joint(name, point, parent=None):
    pivot = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(pivot)
    pivot.parent = parent
    pivot.location = Vector(point) - (Vector(parent["anchor"]) if parent else Vector())
    pivot["anchor"] = Vector(point)
    return pivot


class Part:
    def __init__(self, pivot):
        self.pivot = pivot
        self.vertices, self.faces, self.colors, self.surfaces = [], [], [], []

    def grid(self, rows, tint, surface, closed=False, reverse=False):
        start = len(self.vertices)
        width = len(rows[0])
        for row in rows:
            for point in row:
                self.vertices.append(Vector(point) - Vector(self.pivot["anchor"]))
                self.colors.append((*tint(point), 1.0))
        for row in range(len(rows) - 1):
            for col in range(width if closed else width - 1):
                i = start + row * width + col
                j = start + row * width + (col + 1) % width
                face = [i, j, j + width, i + width]
                self.faces.append(face[::-1] if reverse else face)
                self.surfaces.append(surface)

    def oval(self, point, radii, tint, surface=0, rows=11, sides=18, tilt=0.0, relief=0.02):
        cx, cy, cz = point
        rx, ry, rz = radii
        rings = []
        for j in range(rows + 1):
            lat = math.pi * (0.0002 + 0.9996 * j / rows)
            ring = []
            for i in range(sides):
                angle = TAU * i / sides
                ripple = 1 + relief * math.sin(angle * 7 + lat * 8) * math.sin(lat * 4)
                x = rx * math.sin(lat) * math.cos(angle) * ripple
                y = ry * math.sin(lat) * math.sin(angle) * ripple
                z = rz * math.cos(lat) * ripple
                ring.append((cx + x * math.cos(tilt) - z * math.sin(tilt), cy + y,
                             cz + x * math.sin(tilt) + z * math.cos(tilt)))
            rings.append(ring)
        self.grid(rings, tint, surface, closed=True, reverse=True)

    def tube(self, points, profile, tint, surface=0, sides=14):
        points = [Vector(point) for point in points]
        rings = []
        for i, (point, (rx, ry)) in enumerate(zip(points, profile)):
            tangent = (points[min(i + 1, len(points) - 1)] - points[max(0, i - 1)]).normalized()
            cross = (Vector((0, 1, 0)) - tangent * tangent.y).normalized()
            up = tangent.cross(cross)
            ring = []
            for j in range(sides):
                a = TAU * j / sides
                wave = 1 + 0.061 * math.sin(a * 5 + i * 1.3) + 0.024 * math.cos(a * 9 - i)
                ring.append(point + wave * (cross * (math.cos(a) * ry) + up * (math.sin(a) * rx)))
            rings.append(ring)
        self.grid(rings, tint, surface, closed=True)

    def finish(self):
        mesh = bpy.data.meshes.new(self.pivot.name + " sculpt")
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        attr = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="POINT")
        attr.data.foreach_set("color", [channel for rgba in self.colors for channel in rgba])
        for mat in MATERIALS:
            mesh.materials.append(mat)
        for polygon, index in zip(mesh.polygons, self.surfaces):
            polygon.material_index = index
            polygon.use_smooth = True
        obj = bpy.data.objects.new(self.pivot.name + "_Sculpt", mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = self.pivot


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
MATERIALS = [material("Gremlin Hide", 0.68), material("Gremlin Ear", 0.61),
             material("Gremlin Enamel", 0.31), material("Gremlin Wet", 0.25),
             material("Gremlin Iris", 0.28)]
skin = lambda p: pigment(p, amount=0.065)
dark = lambda p: pigment(p, (0.019, 0.015, 0.016), HIDE, 0.25)
horn = lambda p: pigment(p, CLAW, BONE, 0.18)
root = joint("Anatomy", (0, 0, 0))
hips = joint("Pelvis", (0, 0.028, 0.656), root)
chest = joint("Chest", (0, 0.018, 0.79), hips)

body = Part(hips)
body.oval((0, 0.023, 0.687), (0.168, 0.119, 0.153), skin, rows=18, sides=30)
body.finish()

torso = Part(chest)
torso.tube([(0, 0.025, 0.69), (0, 0.024, 0.735), (0, 0.024, 0.795),
            (0, 0.022, 0.858), (0, 0.022, 0.925), (0, 0.018, 1.003),
            (0, -0.001, 1.076), (0, -0.004, 1.134), (0, -0.038, 1.195),
            (0, -0.059, 1.281)],
           [(0.062, 0.064), (0.13, 0.091), (0.151, 0.107), (0.162, 0.116),
            (0.188, 0.121), (0.230, 0.144), (0.255, 0.139), (0.223, 0.123),
            (0.132, 0.103), (0.059, 0.077)],
           lambda p: pigment(p, amount=max(0, min(0.98, (-p[1] - 0.017) * 13
                                     - abs(p[0]) * 2.0 + 0.11 * math.sin(p[2] * 69)))),
           sides=52)
# The folds taper into the flanks rather than projecting from the sternum.
for i in range(5):
    z = 0.755 + i * 0.040
    width = 0.128 + i * 0.011
    fold = [(width * t, -(0.085 + i * 0.004) * (1 - t * t) - 0.004,
             z + 0.036 * abs(t) ** 1.55 + 0.004 * math.sin(4*t+i))
            for t in [j / 10 for j in range(-10, 11)]]
    torso.tube(fold, [(0.002 + 0.021 * math.sin(j * math.pi / 20),
                       0.002 + 0.018 * math.sin(j * math.pi / 20)) for j in range(21)],
               lambda p: pigment(p, amount=0.73 - abs(p[0]) * 4.7), sides=10)
for side in (-1, 1):
    torso.oval((side * .097, -.071, 1.039), (.139, .071, .090),
               lambda p: pigment(p, amount=1.04 - abs(p[0])*4.6), rows=13, sides=20, tilt=side*.31)
    # Throat tendons tie the skull into the sloped shoulders.
    for k in range(3):
        torso.tube([(side*.022, -.12, 1.012+k*.021), (side*.067, -.131, 1.10+k*.017),
                    (side*.115, -.086, 1.142+k*.016), (side*.13, -.06, 1.20+k*.02)],
                   [(.003,.002),(.013,.009),(.016,.015),(.007,.007)],
                   lambda p: pigment(p, amount=.23), sides=9)
for side in (-1, 1):
    for i in range(7):
        z = 0.83 + i * 0.045
        for k in range(2):
            torso.oval((side * (0.153 + i * 0.008 - k * 0.019), 0.069 + k * 0.025, z),
                       (0.021, 0.014, 0.017), lambda p: pigment(p, amount=0.24), rows=5, sides=9)
for i in range(8):
    z = 0.83 + i * 0.043
    torso.tube([(0, 0.119, z), (0, 0.147, z + 0.015), (0, 0.164, z + 0.036)],
               [(0.023, 0.026), (0.015, 0.013), (0.001, 0.001)], horn, 2, 10)
torso.finish()

head_center = (0, -0.045, 1.222)
head = joint("Head", head_center, chest)
face = Part(head)
face.oval((0, -0.04, 1.361), (0.219, 0.146, 0.155), skin, rows=25, sides=42, relief=0.05)
face.oval((0, -0.118, 1.451), (0.093, 0.067, 0.063), dark, rows=15, sides=22)
face.oval((0, -0.159, 1.343), (0.170, 0.094, 0.043), dark,
          rows=19, sides=36, relief=0.06)
for side in (-1, 1):
    face.oval((side * 0.142, -0.096, 1.360), (0.080, 0.088, 0.088), skin,
              rows=16, sides=26, tilt=-side * 0.43, relief=0.048)
    face.oval((side * 0.108, -0.149, 1.427), (0.084, 0.064, 0.052), dark,
              rows=13, sides=26, tilt=side * 0.44)
    lip = [(side * x, y, z) for x, y, z in
           [(0, -0.233, 1.302), (0.031, -0.237, 1.306), (0.07, -0.235, 1.309),
            (0.109, -0.217, 1.322), (0.154, -0.190, 1.341),
            (0.188, -0.157, 1.362), (0.198, -0.142, 1.370)]]
    face.tube(lip, [(0.009, 0.015), (0.012, 0.014), (0.013, 0.012), (0.013, 0.013),
                    (0.011, 0.011), (0.008, 0.010), (0.002, 0.002)], dark)
    for i in range(11):
        f = i / 10
        x = 0.030 + f * 0.111
        points = [(side * (x * 0.7), -0.229 + f * f * 0.037, 1.363 + 0.015 * f),
                  (side * (x * 0.86), -0.244 + f * f * 0.041, 1.342 + 0.012 * f),
                  (side * x, -0.238 + f * f * 0.048, 1.312 + 0.021 * f)]
        face.tube(points, [(0.001, 0.001), (0.0045, 0.004), (0.001, 0.001)],
                  lambda p: pigment(p, (0.070, 0.067, 0.057), HIDE, 0.46), sides=7)
    brow = [(side * x, y, z) for x, y, z in
            [(0.023, -0.184, 1.441), (0.056, -0.215, 1.454), (0.094, -0.217, 1.479),
             (0.143, -0.191, 1.506), (0.191, -0.143, 1.518), (0.225, -0.071, 1.505)]]
    face.tube(brow, [(0.015, 0.019), (0.023, 0.034), (0.022, 0.030),
                     (0.021, 0.029), (0.014, 0.019), (0.002, 0.002)],
              lambda p: pigment(p, amount=0.18), sides=20)
    # The cheek and brow roots are joined by layered temporal scales.
    face.oval((side * .159, -.120, 1.447), (.064, .049, .045), skin,
              rows=10, sides=15, tilt=side*.67)
    for k in range(4):
        face.oval((side * (.148 + k*.014), -.166 + k*.019, 1.464 + k*.01),
                  (.038, .024, .025), lambda p: pigment(p, amount=.22),
                  rows=6, sides=10, tilt=side*.45)
    # Lower eyelid and a hooked temple ridge frame the inset eyes.
    for row in range(2):
        edge = [(side*x, y+.008*row, z-.011*row) for x,y,z in [
            (.048,-.221,1.412), (.072,-.217,1.392), (.114,-.214,1.387),
            (.155,-.19,1.408), (.18,-.158,1.45), (.214,-.107,1.484)]]
        face.tube(edge, [(.003,.005),(.008,.010),(.01,.011),(.011,.009),(.009,.012),(.002,.003)],
                  lambda p: pigment(p, amount=.20 if row == 0 else .02), sides=9)
    for i in range(10):
        t = i / 9
        x = 0.05 + t * 0.147
        face.oval((side * x, -0.234 + 0.103 * t ** 2, 1.461 + 0.064 * t),
                  (0.014, 0.019, 0.010), lambda p: pigment(p, amount=0.36),
                  rows=6, sides=9, tilt=side * 0.56)
    for row in range(4):
        for i in range(11):
            t = i / 10
            z = 1.3 + 0.091 * t + row * 0.014
            x = 0.102 + t * 0.108 + row * 0.007
            y = -0.205 + t * t * 0.098 + row * 0.004
            face.oval((side * x, y, z), (0.011, 0.008, 0.009),
                      lambda p: pigment(p, amount=0.28), rows=5, sides=8, tilt=side * 0.6)
face.oval((0, -0.205, 1.375), (0.052, 0.049, 0.035), dark, rows=13, sides=22, relief=0.12)
for side in (-1, 1):
    face.oval((side * 0.024, -0.252, 1.367), (0.016, 0.006, 0.007),
              lambda p: (0.022, 0.009, 0.008), 3, 8, 14, side * 0.22)
for i in range(9):
    y = -0.094 + i * 0.026
    z = 1.493 + math.sin(i * math.pi / 8) * 0.022
    x = math.sin(i * 2.7) * 0.007
    face.tube([(x, y, z), (x + 0.006, y + 0.004, z + 0.024),
               (x + 0.011, y + 0.015, z + 0.039 + rng.random() * 0.019)],
              [(0.014, 0.013), (0.010, 0.008), (0.001, 0.001)], horn, 2, 12)
# Thick gingiva behind the interlocking needle teeth.
face.oval((0, -.178, 1.287), (.139, .058, .036), lambda p: (.031, .004, .003), 3, 12, 24)
jaw = Part(joint("Jaw", (0, -0.053, 1.308), head))
jaw.oval((0, -0.100, 1.263), (0.145, 0.110, 0.074), skin, rows=18, sides=32)
jaw.oval((0, -0.159, 1.286), (0.132, 0.058, 0.033),
         lambda p: pigment(p, (0.032, 0.008, 0.008), (0.117, 0.040, 0.031), 0.30), 3, 15, 25)
for side in (-1, 1):
    lip = [(side * x, y, z) for x, y, z in
           [(0, -0.228, 1.269), (0.037, -0.225, 1.268), (0.083, -0.216, 1.277),
            (0.121, -0.198, 1.298), (0.156, -0.171, 1.321), (0.183, -0.144, 1.344)]]
    jaw.tube(lip, [(0.013, 0.018), (0.016, 0.015), (0.013, 0.015),
                   (0.016, 0.018), (0.012, 0.013), (0.003, 0.003)], skin)
    for i in range(3):
        x = side * (0.025 + i * 0.037)
        jaw.tube([(x, -0.192, 1.262 + i * 0.01), (x * 0.94, -0.192, 1.23 + i * 0.012),
                  (x * 0.86, -0.172, 1.205 + i * 0.02)],
                 [(0.021, 0.015), (0.014, 0.011), (0.004, 0.004)], skin, sides=11)
for row, part in [(0, face), (1, jaw)]:
    for i in range(17):
        x = (i - 8) * (0.0171 if row == 0 else 0.016)
        t = abs(x) / 0.14
        y = -0.251 + 0.061 * t ** 1.9
        z = (1.308 if row == 0 else 1.277) + 0.026 * t ** 2
        tof = (0.022 + rng.random() * 0.014 + (0.010 if i in (3, 13) else 0.0)) * (1 if row else -1)
        part.tube([(x, y + row * 0.005, z), (x * 0.988, y - 0.003, z + tof * 0.43),
                   (x * 0.96, y + 0.002, z + tof * 0.91), (x * 0.94, y + 0.004, z + tof)],
                  [(0.0069, 0.0065), (0.0067, 0.0067), (0.0028, 0.003), (0.0004, 0.0004)],
                  lambda p: mix((0.46, 0.255, 0.093), (0.93, 0.77, 0.48),
                                min(1, abs(p[2] - z) / abs(tof) + 0.09)), 2, 10)
for k in range(-2, 3):
    x = k * .034
    length = .110 - abs(k) * .024
    jaw.tube([(x, -.207, 1.259), (x*.96, -.218, 1.224), (x*.84, -.186, 1.241-length*.78),
              (x*.77, -.170, 1.241-length)],
             [(.014,.012),(.020,.021),(.012,.012),(.001,.002)], skin, sides=12)
face.finish()
jaw.finish()

for side, suffix in [(-1, "L"), (1, "R")]:
    eye_center = (side * 0.109, -0.208, 1.427)
    eye = Part(joint("Eye" + suffix, eye_center, head))
    eye.oval(eye_center, (0.053, 0.030, 0.030), lambda p: (0.24, 0.090, 0.029),
             3, rows=16, sides=24, tilt=side * 0.43)
    rings = []
    for i in range(13):
        ring = []
        radius = max(0.001, i / 12)
        for j in range(56):
            a = TAU * j / 56
            local_x = 0.037 * radius * math.cos(a)
            local_z = 0.027 * radius * math.sin(a)
            x = local_x * math.cos(0.43) - local_z * side * math.sin(0.43)
            z = local_x * side * math.sin(0.43) + local_z * math.cos(0.43)
            y = -0.030 * math.sqrt(1.0 - (0.86 * radius) ** 2) - 0.004
            ring.append((eye_center[0] + x, eye_center[1] + y, eye_center[2] + z))
        rings.append(ring)

    def iris(p):
        dx, dz = p[0] - eye_center[0], p[2] - eye_center[2]
        x = (dx * math.cos(0.43) + dz * side * math.sin(0.43)) / 0.037
        z = (-dx * side * math.sin(0.43) + dz * math.cos(0.43)) / 0.027
        a = math.atan2(z, x)
        r = math.hypot(x, z)
        slit = 0.10 + 0.085 * math.sqrt(max(0.0, 1.0 - z * z))
        if abs(dx / 0.037 + 0.095) < slit and r < 0.88:
            return (0.003, 0.001, 0.001)
        noise = 0.12 * math.sin(a * 37 + r * 12) + 0.09 * math.cos(51 * a - r * 8)
        return mix((0.93, 0.116, 0.019), (0.22, 0.013, 0.008),
                   min(1.0, max(0.0, r ** 3 + noise)))
    eye.grid(rings, iris, 4, closed=True, reverse=True)
    eye.oval((eye_center[0]-.012, -.241, 1.437), (.004, .002, .004),
             lambda p: (.93,.81,.66), 3, rows=5, sides=8)
    eye.finish()

    hinge = (side * 0.176, -0.016, 1.423)
    ear = Part(joint("Ear" + suffix, hinge, head))
    # A rounded, scalloped cartilage rim is shared by both membrane faces.
    border = [(0.010, -0.074), (0.076, -0.146), (0.132, -0.144), (0.171, -0.114),
              (0.205, -0.109), (0.235, -0.075), (0.281, -0.055), (0.314, -0.010),
              (0.355, 0.017), (0.373, 0.060), (0.414, 0.103), (0.436, 0.159),
              (0.477, 0.207), (0.414, 0.207), (0.370, 0.206), (0.311, 0.178),
              (0.241, 0.151), (0.177, 0.097), (0.099, 0.061), (0.043, 0.043)]
    if side < 0:
        border[9] = (0.351, 0.048)
        border[10] = (0.406, 0.093)
    center = (0.103, -0.016)
    for back in (False, True):
        rows = []
        for i in range(13):
            t = max(0.001, i / 12)
            ring = []
            for j, (dx, dz) in enumerate(border):
                x = (center[0] + (dx - center[0]) * t)
                z = (center[1] + (dz - center[1]) * t) * (0.91 if side < 0 else 1.0)
                rim = 0.023 * t ** 2
                groove = (0.012 * math.sin(j * 1.55) + 0.005 * math.sin(j * 3.2)) * math.sin(t * math.pi)
                y = 0.018 + x * 0.19 + rim + groove
                depth = (0.013 if back else -0.010) * (1 - t * t)
                ring.append((hinge[0] + side * x, hinge[1] + y + depth, hinge[2] + z))
            rows.append(ring)
        ear.grid(rows, lambda p: pigment(p, HIDE if back else MEMBRANE, BONE,
                 0.15 if back else 0.26 + 0.21 * math.sin(p[2] * 43 + p[0] * 15)),
                 0 if back else 1, closed=True, reverse=(side > 0) != back)
    rim = [(hinge[0] + side * x, hinge[1] + 0.041 + x * 0.19,
            hinge[2] + z * (0.91 if side < 0 else 1)) for x, z in border]
    ear.tube(rim + [rim[0], rim[1]],
             [(0.007 + 0.005 * math.sin(math.pi * i / 21), 0.010) for i in range(22)],
             lambda p: pigment(p, amount=0.4 + 0.29 * math.sin(p[0] * 60)), sides=9)
    for branch in (2, 5, 8, 11, 14, 17):
        tip = Vector(rim[branch])
        base = Vector((hinge[0] + side * 0.033, hinge[1] + 0.005, hinge[2] - 0.018))
        points = [base.lerp(tip, t) + Vector((0, -0.022 - 0.006 * math.sin(t * math.pi), -0.027 * math.sin(t * math.pi)))
                  for t in (0, 0.22, 0.45, 0.67, 0.88, 0.98)]
        ear.tube(points, [(0.007, 0.009), (0.008, 0.008), (0.006, 0.006),
                          (0.005, 0.005), (0.003, 0.003), (0.0008, 0.0008)],
                 lambda p: pigment(p, (0.252, 0.105, 0.077), MEMBRANE, 0.54), 1, 8)
    ear.oval((hinge[0] + side*.024, hinge[1] + .015, hinge[2] - .020),
             (.062,.051,.075), dark, rows=10, sides=12)
    # Heavy, striped upper cartilage with a thin scalloped trailing edge.
    crest = [Vector(p) + Vector((0,-.007,0)) for p in rim[12:]]
    ear.tube(crest, [(.002,.004),(.014,.014),(.023,.019),(.027,.023),
                    (.035,.026),(.036,.029),(.044,.037),(.022,.018)],
             lambda p: pigment(p, amount=.19+.35*math.sin(52*p[0]+12*p[2])), sides=15)
    ear.finish()

for side, suffix in [(-1, "L"), (1, "R")]:
    s = side
    shoulder = Vector((s * 0.219, -0.013, 1.115))
    elbow = Vector((s * 0.374, 0.041, 0.874))
    wrist = Vector((s * 0.464, -0.095, 0.633))
    arm = joint("Arm" + suffix, shoulder, chest)
    upper = Part(arm)
    upper.tube([shoulder + Vector((-s * 0.062, 0, 0.025)), shoulder, shoulder.lerp(elbow, 0.26),
                shoulder.lerp(elbow, 0.55), shoulder.lerp(elbow, 0.80), elbow,
                elbow + Vector((s * 0.008, 0.000, -0.026))],
               [(0.032, 0.029), (0.086, 0.082), (0.094, 0.081), (0.080, 0.071),
                (0.065, 0.062), (0.059, 0.053), (0.026, 0.037)],
               lambda p: pigment(p, amount=0.33 + math.sin(p[2] * 38 + p[0] * 14) * 0.32), sides=26)
    # Large overlapping scales cap the shoulders and wrap down the outer arm.
    for i in range(6):
        center = shoulder.lerp(elbow, 0.05 + i * 0.122)
        for j in range(4):
            a = -1.55 + j * 0.69 + (i % 2) * 0.21
            offset = Vector((s * (0.081 - i * 0.004) * math.cos(a), 0.071 * math.sin(a), 0))
            upper.oval(center + offset, (0.043, 0.035, 0.018),
                       lambda p: pigment(p, amount=.16+.11*i), rows=6, sides=10, tilt=-s * 0.32)
    upper.finish()
    forearm = joint("Forearm" + suffix, elbow, arm)
    lower = Part(forearm)
    lower.tube([elbow + Vector((0, 0.0, 0.033)), elbow, elbow.lerp(wrist, 0.22),
                elbow.lerp(wrist, 0.47), elbow.lerp(wrist, 0.70), elbow.lerp(wrist, 0.86),
                wrist, wrist + Vector((0, -0.005, -0.016))],
               [(0.022, 0.027), (0.051, 0.055), (0.067, 0.058), (0.063, 0.053),
                (0.049, 0.047), (0.044, 0.039), (0.037, 0.034), (0.027, 0.024)],
               lambda p: pigment(p, amount=0.47 + 0.45 * math.sin(p[2] * 64 + p[1] * 18)), sides=27)
    for i in range(7):
        center = elbow.lerp(wrist, 0.22 + i * 0.105)
        lower.oval(center + Vector((s * (0.049 - i * 0.003), 0.022, 0)),
                   (0.020, 0.031, 0.012), lambda p: pigment(p, amount=0.3), rows=6, sides=12)
    lower.finish()
    palm = wrist + Vector((s * 0.027, -0.021, -0.041))
    hand = Part(joint("Hand" + suffix, wrist, forearm))
    hand.oval(palm, (0.063, 0.049, 0.067), skin, rows=16, sides=22, tilt=s * 0.25)
    for i in range(4):
        t = i - 1.5
        start = palm + Vector((s * (0.019 + t * 0.028), -0.021, -0.029 + t * 0.004))
        end = start + Vector((s * (0.019 + t * 0.032), -0.057, -0.127 + abs(t) * 0.019))
        knuckle = start.lerp(end, 0.51) + Vector((s * 0.008, 0.008, 0.0))
        last = end + Vector((-s * 0.009, -0.019, -0.011))
        hand.tube([start, start.lerp(knuckle, 0.42), knuckle, knuckle.lerp(end, 0.57), end, last],
                  [(0.017, 0.016), (0.014, 0.013), (0.017, 0.015), (0.012, 0.010),
                   (0.013, 0.011), (0.009, 0.008)],
                  lambda p: pigment(p, amount=0.50 + 0.46 * math.sin(p[2] * 115)), sides=14)
        hand.tube([end, last, last + Vector((-s * 0.007, -0.015, -0.011)),
                   last + Vector((-s * 0.019, -0.033, -0.031))],
                  [(0.012, 0.011), (0.011, 0.009), (0.007, 0.005), (0.0005, 0.0005)],
                  lambda p: pigment(p, CLAW, BONE, 0.018), 2, 12)
    thumb = palm + Vector((-s * 0.028, -0.012, 0.018))
    hand.tube([thumb, thumb + Vector((-s * 0.037, -0.010, -0.028)),
               thumb + Vector((-s * 0.045, -0.039, -0.053)),
               thumb + Vector((-s * 0.028, -0.048, -0.061))],
              [(0.018, 0.017), (0.016, 0.017), (0.013, 0.012), (0.008, 0.006)], skin, sides=14)
    hand.tube([thumb + Vector((-s * 0.044, -0.031, -0.051)), thumb + Vector((-s * 0.029, -0.049, -0.063)),
               thumb + Vector((-s * 0.004, -0.051, -0.069))],
              [(0.012, 0.010), (0.009, 0.008), (0.0005, 0.0005)], horn, 2, 11)
    hand.finish()

    hip = Vector((s * 0.127, 0.016, 0.663))
    knee = Vector((s * 0.172, -0.111, 0.363))
    ankle = Vector((s * 0.135, 0.004, 0.087))
    leg = joint("Leg" + suffix, hip, hips)
    thigh = Part(leg)
    thigh.tube([hip + Vector((-s * 0.016, 0.0, 0.053)), hip,
                hip.lerp(knee, 0.22), hip.lerp(knee, 0.47), hip.lerp(knee, 0.73),
                knee, knee + Vector((0, -0.003, -0.030))],
               [(0.046, 0.052), (0.099, 0.105), (0.104, 0.096), (0.086, 0.084),
                (0.071, 0.072), (0.062, 0.065), (0.037, 0.043)],
               lambda p: pigment(p, amount=0.38 + 0.33 * math.sin(p[2] * 44 + p[0] * 25)), sides=29)
    for i in range(7):
        center = hip.lerp(knee, 0.14 + i * 0.118)
        for j in range(3):
            x = (j - 1) * (0.044 - i * 0.002)
            thigh.oval(center + Vector((x, -0.086 + i * 0.004 + abs(x) * 0.46, 0.0)),
                       (0.032, 0.019, 0.019), lambda p: pigment(p, amount=0.30),
                       rows=6, sides=9, tilt=s * -0.15)
    thigh.finish()
    shin = joint("Shin" + suffix, knee, leg)
    calf = Part(shin)
    calf.tube([knee + Vector((0, 0.017, 0.037)), knee, knee.lerp(ankle, 0.20),
               knee.lerp(ankle, 0.43), knee.lerp(ankle, 0.67), knee.lerp(ankle, 0.87),
               ankle, ankle + Vector((0, 0, -0.025))],
              [(0.030, 0.030), (0.060, 0.063), (0.065, 0.070), (0.054, 0.062),
               (0.041, 0.048), (0.040, 0.041), (0.039, 0.037), (0.028, 0.028)],
              lambda p: pigment(p, amount=0.2 + 0.24 * math.sin(p[2] * 51)), sides=24)
    calf.finish()
    paw = Part(joint("Foot" + suffix, ankle, shin))
    paw.oval(ankle + Vector((0, -0.022, -0.043)), (0.058, 0.084, 0.042), skin,
             rows=13, sides=23)
    for i in range(3):
        base = ankle + Vector((s * (i - 1) * 0.031, -0.058, -0.051))
        toe = base + Vector((s * (i - 1) * 0.012, -0.055 + 0.013 * abs(i - 1), -0.008))
        paw.tube([base, base.lerp(toe, 0.61), toe, toe + Vector((0, -0.011, 0))],
                 [(0.025, 0.024), (0.021, 0.019), (0.015, 0.014), (0.006, 0.006)],
                 lambda p: pigment(p, amount=0.27 + 0.2 * math.sin(p[1] * 151)), sides=13)
        paw.tube([toe, toe + Vector((0, -0.018, 0.001)), toe + Vector((0, -0.039, -0.012))],
                 [(0.014, 0.015), (0.011, 0.009), (0.0005, 0.0005)], horn, 2, 12)
    paw.finish()

# Refit the complete hierarchy including the pivots so articulation and
# inverse kinematics see the same proportions as the surface mesh.
def sculpt(point):
    x, y, z = point
    weight = min(1., max(0., (z - 1.14) / .13))
    width = 1.04 + .13 * weight
    if z > 1.25 and abs(x) > .25:
        x = math.copysign(.25 + (abs(x) - .25) * .89, x)
    depth = 1.04 + .09 * weight
    height = z - .085 * min(1., max(0., (z-.09)/.57))
    return Vector((x * width, y * depth, height))

for obj in list(bpy.context.scene.objects):
    if obj.type == 'MESH':
        origin = Vector(obj.parent["anchor"])
        for v in obj.data.vertices:
            v.co = sculpt(origin + v.co) - sculpt(origin)
    elif obj.type == 'EMPTY':
        parent = Vector(obj.parent["anchor"]) if obj.parent else Vector()
        obj.location = sculpt(obj["anchor"]) - sculpt(parent)

OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT / "station_gremlin.glb"), export_format="GLB",
                          export_texcoords=False, export_normals=True, export_animations=False)
