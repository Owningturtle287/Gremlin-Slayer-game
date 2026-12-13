"""Author the original station gremlin and its articulated game mesh in Blender."""
import math
import random
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[1] / "art/creatures"
rng = random.Random(90215)
TAU = math.tau
HIDE = (0.044, 0.038, 0.039)
OCHRE = (0.65, 0.407, 0.197)
BONE = (0.85, 0.605, 0.313)
MEMBRANE = (0.68, 0.398, 0.201)
CLAW = (0.012, 0.009, 0.012)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def pigment(point, dark=HIDE, light=OCHRE, amount=0.0):
    x, y, z = point
    wrinkle = math.sin(47 * x + 31 * z + 11 * y) * math.sin(38 * z - 23 * y)
    blotch = math.sin(19 * x - 27 * z + math.sin(26 * y)) * math.sin(13 * x + 22 * z)
    t = min(1.0, max(0.0, amount + 0.084 * blotch))
    return tuple(max(0.01, value * (1.0 + 0.32 * wrinkle)) for value in mix(dark, light, t))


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
MATERIALS = [material("Gremlin Hide", 0.47), material("Gremlin Ear", 0.61),
             material("Gremlin Enamel", 0.31), material("Gremlin Wet", 0.25),
             material("Gremlin Iris", 0.28)]
skin = lambda p: pigment(p, amount=0.012)
dark = lambda p: pigment(p, (0.019, 0.015, 0.016), HIDE, 0.25)
horn = lambda p: pigment(p, CLAW, HIDE, 0.1)
ivory = lambda p: pigment(p, OCHRE, BONE, 0.66)


def armor(part, start, end, side, radii, angles):
    """Overlap convex scutes around the limb. A dark undercut follows each free edge."""
    axis = (end - start).normalized()
    outer = Vector((side, 0, 0))
    outer = (outer - axis * outer.dot(axis)).normalized()
    front = outer.cross(axis) * -side
    for i, radius in enumerate(radii):
        at = start.lerp(end, .045 + i * .115)
        for j, theta in enumerate(angles):
            center = theta + (i % 2) * .12
            rows = []
            for length, taper, raise_by in [(-.037, .76, -.015), (-.012, 1., .003),
                                            (.013, 1., .012), (.022, .86, .012),
                                            (.024, .80, .005), (.021, .72, -.011)]:
                row = []
                for k in range(-4, 5):
                    t = k / 4
                    a = center + t * taper * .47
                    radial = outer * math.cos(a) + front * math.sin(a)
                    edge = .009 * (1 - t*t) - .006 * t * (-1 if j == 0 else 1)
                    row.append(at + axis * (length + edge) +
                               radial * (radius + raise_by - .013*t*t + .002*math.cos(8*t+i)))
                rows.append(row)
            def scute(p):
                height = (Vector(p)-at).dot(axis)
                amount = .065 + .08*math.sin(i*1.5+j) + .18*math.exp(-((height-.025)/.008)**2)
                return pigment(p, HIDE, (.34, .205, .12), amount)
            part.grid(rows, scute, 0, reverse=side < 0)


def cuff(part, start, end, radii, bands, sides):
    """Place the colour boundaries perpendicular to the bone, including bent wrists."""
    points, widths = [], []
    for i in range(33):
        t = i/32
        points.append(start.lerp(end, t))
        q = t * (len(radii)-1)
        j = min(len(radii)-2, int(q))
        radius = radii[j] + (q-j) * (radii[j+1]-radii[j])
        widths.append((radius, radius*.91))
    axis = end-start
    def dye(p):
        t = (Vector(p)-start).dot(axis) / axis.length_squared
        t += .012*math.sin(104*p[0]+52*p[1]) + .011*math.cos(103*p[2]+32*p[1])
        amount = max(max(0, min(1, (width-abs(t-center))*43)) for center,width in bands)
        return pigment(p, HIDE, OCHRE, amount*.92)
    part.tube(points, widths, dye, sides=sides)



root = joint("Anatomy", (0, 0, 0))
hips = joint("Pelvis", (0, 0.028, 0.656), root)
chest = joint("Chest", (0, 0.018, 0.79), hips)

body = Part(hips)
body.oval((0, 0.023, 0.687), (0.148, 0.107, 0.149), skin, rows=18, sides=30)
body.finish()

torso = Part(chest)
torso.tube([(0, 0.025, 0.69), (0, 0.024, 0.735), (0, 0.024, 0.795),
            (0, 0.022, 0.858), (0, 0.022, 0.925), (0, 0.018, 1.003),
            (0, -0.001, 1.076), (0, -0.004, 1.134), (0, -0.038, 1.195),
            (0, -0.059, 1.281)],
           [(0.062, 0.064), (0.13, 0.091), (0.132, 0.098), (0.147, 0.112),
            (0.188, 0.121), (0.230, 0.144), (0.255, 0.139), (0.223, 0.123),
            (0.132, 0.103), (0.059, 0.077)],
           lambda p: pigment(p, amount=max(0, min(0.98, (-p[1] + 0.006) * 14
                                     - abs(p[0]) * (6.8 - 3.0 * math.sin((p[2]-.85)*8)) + 0.11 * math.sin(p[2] * 69)))),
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
               lambda p: pigment(p, amount=1.19 - abs(p[0]) * 9.7), sides=10)
for side in (-1, 1):
    torso.oval((side * .097, -.071, 1.039), (.139, .071, .090),
               lambda p: pigment(p, amount=1.8 - abs(p[0])*9.4 + .12*math.sin(p[2]*103)), rows=13, sides=20, tilt=side*.31)
    # Throat tendons tie the skull into the sloped shoulders.
    for k in range(3):
        torso.tube([(side*.022, -.12, 1.012+k*.021), (side*.067, -.131, 1.10+k*.017),
                    (side*.115, -.086, 1.142+k*.016), (side*.13, -.06, 1.20+k*.02)],
                   [(.003,.002),(.013,.009),(.016,.015),(.007,.007)],
                   lambda p: pigment(p, amount=.83 - abs(p[0])*5.2), sides=9)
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
# A flared muzzle following the lifted corners of the upper lip.
muzzle = []
for z, depth, width in [(1.300,.233,.92), (1.311,.25,1), (1.33,.254,1),
                        (1.349,.244,.96), (1.374,.222,.85), (1.395,.188,.64)]:
    muzzle.append([(t*width*.183, -depth+.083*t*t+.002*math.sin(t*52),
                    z+.051*t*t*width) for t in (j/22 for j in range(-22,23))])
face.grid(muzzle, lambda p: pigment(p, (.035,.027,.028), (.145,.107,.085), .21), 0)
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
        x = 0.004 + f * 0.153
        points = [(side * (x * 0.7), -0.235 + f * f * 0.046, 1.363 + 0.015 * f),
                  (side * (x * 0.86), -0.254 + f * f * 0.048, 1.342 + 0.012 * f),
                  (side * x, -0.248 + f * f * 0.058, 1.305 + 0.038 * f*f)]
        face.tube(points, [(0.001, 0.001), (0.0045, 0.004), (0.001, 0.001)],
                  lambda p: pigment(p, (0.070, 0.067, 0.057), HIDE, 0.46), sides=7)
    brow = [(side * x, y, z) for x, y, z in
            [(0.011, -0.215, 1.427), (0.041, -0.228, 1.448), (0.089, -0.223, 1.478),
             (0.143, -0.202, 1.496), (0.196, -0.156, 1.496), (0.249, -0.096, 1.483)]]
    face.tube(brow, [(0.015, 0.019), (0.023, 0.034), (0.022, 0.030),
                     (0.021, 0.029), (0.014, 0.019), (0.002, 0.002)],
              skin, sides=20)
    face.tube([(x, y+.016, z+.023) for x,y,z in brow],
              [(.011,.011),(.021,.022),(.022,.026),(.018,.024),(.012,.017),(.001,.001)],
              dark, sides=12)
    for strand in range(2):
        for k in range(1, 14):
            u = k/14 * 5
            idx = int(u)
            x,y,z = mix(brow[idx], brow[idx+1], u-idx)
            radius = .006 + .002 * math.sin(k*3.6)
            face.oval((x,y-.031 + .011*strand + .018*(k/14)**5,z+.023*strand-.003),
                      (radius, .005, radius*.81), ivory, rows=5, sides=8, tilt=side*.51)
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
                  lambda p: pigment(p, amount=.78 if row == 0 else .02), sides=9)
    for row in range(4):
        for i in range(11):
            t = i / 10
            z = 1.3 + 0.091 * t + row * 0.014
            x = 0.102 + t * 0.108 + row * 0.007
            y = -0.205 + t * t * 0.098 + row * 0.004
            face.oval((side * x, y, z), (0.011, 0.008, 0.009),
                      lambda p: pigment(p, amount=0.065), rows=5, sides=8, tilt=side * 0.6)
# Notched bat nose with raised alar ridges and recessed nostrils.
face.tube([(0,-.244,1.352), (0,-.249,1.363), (0,-.244,1.38),
           (0,-.23,1.397), (0,-.213,1.413)],
          [(.008,.01),(.029,.019),(.052,.027),(.046,.024),(.016,.012)], dark, sides=22)
for side in (-1,1):
    face.oval((side*.029,-.265,1.379),(.021,.006,.009),lambda p:(.004,.001,.001),
              3,7,13,side*.52)
    face.tube([(side*x,y,z) for x,y,z in [(.006,-.269,1.378), (.024,-.271,1.39),
               (.046,-.26,1.4), (.055,-.248,1.395), (.053,-.244,1.378)]],
              [(.004,.005),(.009,.008),(.009,.01),(.008,.009),(.003,.004)], skin,sides=10)
for i in range(9):
    y = -0.094 + i * 0.026
    z = 1.493 + math.sin(i * math.pi / 8) * 0.022
    x = math.sin(i * 2.7) * 0.007
    face.tube([(x, y, z), (x + 0.006, y + 0.004, z + 0.024),
               (x + 0.011, y + 0.015, z + 0.039 + rng.random() * 0.019)],
              [(0.014, 0.013), (0.010, 0.008), (0.001, 0.001)], horn, 2, 12)
# Thick gingiva behind the interlocking needle teeth.
face.oval((0, -.166, 1.296), (.152, .051, .047), lambda p: (.031, .004, .003), 3, 12, 24)
jaw = Part(joint("Jaw", (0, -0.053, 1.308), head))
jaw.tube([(0,-.165,1.122), (0,-.156,1.162), (0,-.132,1.206), (0,-.116,1.246),
          (0,-.100,1.279), (0,-.095,1.29)],
         [(.006,.008),(.042,.045),(.084,.078),(.132,.099),(.151,.095),(.104,.079)],
         skin, sides=32)
jaw.oval((0,-.178,1.301),(.098,.051,.021),lambda p: (.26,.042,.041),3,12,24)
for side in (-1, 1):
    jaw.oval((side*.023,-.178,1.313),(.038,.041,.01),lambda p:(.31,.059,.044),3,7,15)
jaw.oval((0, -0.159, 1.286), (0.132, 0.058, 0.033),
         lambda p: pigment(p, (0.032, 0.008, 0.008), (0.117, 0.040, 0.031), 0.30), 3, 15, 25)
for side in (-1, 1):
    lip = [(side * x, y, z) for x, y, z in
           [(0, -0.228, 1.245), (0.037, -0.225, 1.248), (0.083, -0.216, 1.264),
            (0.121, -0.198, 1.293), (0.156, -0.171, 1.321), (0.183, -0.144, 1.344)]]
    jaw.tube(lip, [(0.013, 0.018), (0.016, 0.015), (0.013, 0.015),
                   (0.016, 0.018), (0.012, 0.013), (0.003, 0.003)], skin)
    for i in range(3):
        x = side * (0.025 + i * 0.037)
        jaw.tube([(x, -0.192, 1.262 + i * 0.01), (x * 0.94, -0.192, 1.23 + i * 0.012),
                  (x * 0.86, -0.172, 1.205 + i * 0.02)],
                 [(0.021, 0.015), (0.014, 0.011), (0.004, 0.004)], skin, sides=11)
for row, part in [(0, face), (1, jaw)]:
    for i in range(17):
        x = (i - 8) * (0.0178 if row == 0 else 0.0169)
        t = abs(x) / 0.14
        y = -.247 + .045*t*t + .008*row
        z = (1.304 + .035*t*t if row == 0 else 1.251 + .059*t*t)
        tof = (.029 + rng.random()*.013 + (.011 if i in (3, 13) else 0.0) - .004*t) * (1 if row else -1)
        part.tube([(x, y + row * 0.001, z), (x * 0.988, y - 0.006, z + tof * 0.43),
                   (x * 0.96, y + 0.002, z + tof * 0.91), (x * 0.94, y + 0.004, z + tof)],
                  [(0.0084, 0.0076), (0.0074, 0.0071), (0.0028, 0.003), (0.0004, 0.0004)],
                  lambda p: mix((0.46, 0.255, 0.093), (0.93, 0.77, 0.48),
                                min(1, abs(p[2] - z) / abs(tof) + 0.09)), 2, 10)
for k in range(-2, 3):
    x = k * .034
    length = .132 - abs(k) * .032
    jaw.tube([(x, -.207, 1.259), (x*.96, -.218, 1.224), (x*.84, -.186, 1.241-length*.78),
              (x*.77, -.170, 1.241-length)],
             [(.014,.012),(.024,.023),(.016,.018),(.001,.002)], skin, sides=12)
face.finish()
jaw.finish()

for side, suffix in [(-1, "L"), (1, "R")]:
    eye_center = (side * 0.109, -0.208, 1.427)
    eye = Part(joint("Eye" + suffix, eye_center, head))
    eye.oval(eye_center, (0.054, 0.030, 0.036), lambda p: (0.58, 0.32, 0.105),
             3, rows=16, sides=24, tilt=side * 0.43)
    rings = []
    for i in range(13):
        ring = []
        radius = max(0.001, i / 12)
        for j in range(56):
            a = TAU * j / 56
            local_x = 0.041 * radius * math.cos(a)
            local_z = 0.035 * radius * math.sin(a)
            x = local_x * math.cos(0.43) - local_z * side * math.sin(0.43)
            z = local_x * side * math.sin(0.43) + local_z * math.cos(0.43)
            y = -0.030 * math.sqrt(1.0 - (0.86 * radius) ** 2) - 0.004
            ring.append((eye_center[0] + x, eye_center[1] + y, eye_center[2] + z))
        rings.append(ring)

    def iris(p):
        dx, dz = p[0] - eye_center[0], p[2] - eye_center[2]
        x = (dx * math.cos(0.43) + dz * side * math.sin(0.43)) / 0.041
        z = (-dx * side * math.sin(0.43) + dz * math.cos(0.43)) / 0.035
        a = math.atan2(z, x)
        r = math.hypot(x, z)
        slit = 0.10 + 0.085 * math.sqrt(max(0.0, 1.0 - z * z))
        if r > .94:
            return (.81, .415, .12)
        if abs(dx / .041 + side * .068) < slit and r < .92:
            return (0.003, 0.001, 0.001)
        noise = 0.12 * math.sin(a * 37 + r * 12) + 0.09 * math.cos(51 * a - r * 8)
        return mix((1., 0.028, 0.016), (0.28, 0.004, 0.006),
                   min(1.0, max(0.0, r ** 3 + noise)))
    eye.grid(rings, iris, 4, closed=True, reverse=True)
    eye.oval((eye_center[0]-.012, -.241, 1.437), (.0048, .002, .005),
             lambda p: (.93,.81,.66), 3, rows=5, sides=8)
    eye.finish()

    hinge = (side * 0.176, -0.016, 1.423)
    ear = Part(joint("Ear" + suffix, hinge, head))
    # Build both sides of the cupped pinna from the same scalloped silhouette.
    def pinna(u, v, back=False):
        top = .023 + .103 * math.sin(math.pi*u)**1.36 + .032*u + .022*side*u
        notch = .008*math.sin(49*u+.3*side) + .004*math.sin(93*u)
        bottom = -.078 - .136 * math.sin(math.pi*u)**.76 + .131*u**1.8 + .022*side*u
        bottom += notch*(1-u) + .003*u
        z = bottom+(top-bottom)*v
        x = .012+.546*u + .019*math.sin(v*math.pi)*(1-u)
        cup = math.sin(math.pi*u)*math.sin(math.pi*v)
        ripple = .006*math.sin(43*v-10*u+math.sin(14*u)) + .003*math.sin(81*v+8*u)
        depth = .041 + .098*u + (.044+ripple)*cup - .036*v
        depth += (.027 if back else -.004)*cup
        return (hinge[0]+side*x,hinge[1]+depth,hinge[2]+z)

    for back in (False, True):
        steps = 14 if back else 36
        rows = [[pinna(i/40, j/steps, back) for i in range(41)] for j in range(steps+1)]
        ear.grid(rows, skin if back else lambda p: pigment(p, (.30,.122,.066), BONE,
                 .64 + .25*math.cos(13*p[0]) - .18*math.sin((p[2]-1.37)*18)),
                 0 if back else 1, reverse=(side<0) != back)
    # A forked ridge fans into the smaller wrinkles.
    for index, end in enumerate([.28,.51,.76,.96]):
        points, widths = [], []
        for i in range(15):
            t = i/14
            point = Vector(pinna(.039+end*t, .58*(1-t)+index*.186*t-.08*math.sin(t*math.pi)))
            points.append(point + Vector((0,.002,0)))
            widths.append((.015*(1-t)+.001,.014*(1-t)+.001))
        ear.tube(points, widths, lambda p: pigment(p,MEMBRANE,BONE,.23), 1, 8)
    ear.tube([pinna(i/40,0) for i in range(41)],[(.004,.005)]*41,ivory,1,7)
    ear.oval((hinge[0]+side*.025, hinge[1]+.022, hinge[2]-.038),
             (.065,.05,.089), dark, rows=10, sides=14)
    crest, widths = [], []
    for i in range(54):
        t = i/53
        crest.append(Vector(pinna(t,1)) + Vector((0,-.006,0)))
        widths.append((.033*(1-t)**.59+.002,.036*(1-t)**.62+.002))
    ear.tube(crest,widths,lambda p: pigment(p,HIDE,BONE,max(0,min(.84,
             1.3*math.cos(66*abs(p[0])+13*p[2])-.32))),sides=14)
    ear.finish()

for side, suffix in [(-1, "L"), (1, "R")]:
    s = side
    shoulder = Vector((s * 0.219, -0.013, 1.115))
    elbow = Vector((s * 0.354, 0.053, 0.839))
    wrist = Vector((s * 0.403, -0.133, 0.575))
    arm = joint("Arm" + suffix, shoulder, chest)
    upper = Part(arm)
    upper.tube([shoulder + Vector((-s * 0.062, 0, 0.025)), shoulder, shoulder.lerp(elbow, 0.26),
                shoulder.lerp(elbow, 0.55), shoulder.lerp(elbow, 0.80), elbow,
                elbow + Vector((s * 0.008, 0.000, -0.026))],
               [(0.032, 0.029), (0.086, 0.082), (0.094, 0.081), (0.080, 0.071),
                (0.065, 0.062), (0.059, 0.053), (0.026, 0.037)],
               lambda p: pigment(p, amount=.85*math.exp(-((p[2]-.881)/.022)**2)), sides=26)
    armor(upper,shoulder,elbow,s,[.087,.093,.09,.084,.077],[-1.32,-.52,.28,1.08])
    upper.finish()
    forearm = joint("Forearm" + suffix, elbow, arm)
    lower = Part(forearm)
    cuff(lower,elbow,wrist,[.052,.063,.067,.063,.056,.05,.043,.039,.038],
         [(.053,.044),(.392,.052),(.73,.041),(.978,.048)],20)
    lower.oval(elbow,(.055,.056,.059),skin,rows=8,sides=13)
    lower.finish()
    palm = wrist + Vector((s * 0.027, -0.021, -0.041))
    hand = Part(joint("Hand" + suffix, wrist, forearm))
    hand.oval(wrist, (.040,.04,.044), skin, rows=8, sides=14)
    hand.tube([wrist + Vector((0,.005,.019)), wrist, wrist.lerp(palm,.54), palm,
               palm + Vector((s*.015,-.018,-.032)), palm + Vector((s*.021,-.021,-.048))],
              [(.029,.028),(.039,.035),(.049,.04),(.066,.042),(.064,.032),(.028,.017)],
              skin, sides=20)
    for i in range(4):
        t = i - 1.5
        start = palm + Vector((s * (0.019 + t * 0.028), -0.021, -0.029 + t * 0.004))
        end = start + Vector((s * (0.01 + t * 0.027), -0.044, -0.144 + abs(t) * 0.021))
        # Continue along each fingertip before hooking under it. Mirror the
        # finger fan and curl together so neither hand rakes across the palm.
        along = (end - start).normalized()
        hook = Vector((-s * .24, .96, 0))
        last = end + along * .019
        hand.tube([wrist + Vector((s*.011*t,.023,0)),
                   palm + Vector((s*(.008 + .021*t),.033,0)),start + Vector((0,.024,-.012))],
                  [(.003,.003),(.009,.011),(.012,.009)],skin,sides=7)
        cuff(hand,start,end,[.018,.017,.015,.016,.017,.014,.013,.012,.012],
             [(.19,.074),(.56,.081),(.95,.092)],9)
        hand.tube([end, last, last + along * .018 + hook * .005,
                   last + along * .032 + hook * .015, last + along * .042 + hook * .032],
                  [(.012, .011), (.012, .010), (.009, .008), (.005, .004), (.0005, .0005)],
                  horn, 2, 12)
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
               lambda p: pigment(p, amount=.13*max(0,math.sin(p[2]*42))), sides=29)
    armor(thigh,hip,knee,s,[.097,.105,.104,.099,.093,.087,.078,.071],[-.35,.4,1.15,1.9])
    thigh.finish()
    shin = joint("Shin" + suffix, knee, leg)
    calf = Part(shin)
    calf.tube([knee + Vector((0, 0.017, 0.037)), knee, knee.lerp(ankle, 0.20),
               knee.lerp(ankle, 0.43), knee.lerp(ankle, 0.67), knee.lerp(ankle, 0.87),
               ankle, ankle + Vector((0, 0, -0.025))],
              [(0.030, 0.030), (0.060, 0.063), (0.065, 0.070), (0.054, 0.062),
               (0.041, 0.048), (0.040, 0.041), (0.039, 0.037), (0.028, 0.028)],
              lambda p: pigment(p, amount=.05 + .081 * math.sin(p[2] * 105)), sides=24)
    calf.finish()
    paw = Part(joint("Foot" + suffix, ankle, shin))
    paw.oval(ankle + Vector((0, -0.022, -0.043)), (0.072, 0.097, 0.042), skin,
             rows=13, sides=23)
    for i in range(3):
        base = ankle + Vector((s * (i - 1) * 0.043, -0.071, -0.051))
        toe = base + Vector((s * (i - 1) * 0.031, -0.087 + 0.018 * abs(i - 1), -0.008))
        paw.tube([base, base.lerp(toe, 0.61), toe, toe + Vector((0, -0.011, 0))],
                 [(0.031, 0.029), (0.027, 0.024), (0.022, 0.018), (0.011, 0.009)],
                 lambda p: pigment(p, amount=.095 + .115 * math.sin(p[1] * 151)), sides=13)
        paw.tube([toe, toe + Vector((0, -0.018, 0.001)), toe + Vector((0, -0.055, -0.021))],
                 [(0.022, 0.019), (0.019, 0.016), (0.0005, 0.0005)], horn, 2, 12)
    paw.finish()

# Refit the complete hierarchy including the pivots so articulation and
# inverse kinematics see the same proportions as the surface mesh.
def sculpt(point):
    x, y, z = point
    weight = min(1., max(0., (z - 1.14) / .13))
    width = 1.01 + .035 * weight
    depth = 1.04 + .09 * weight
    height = z - .085 * min(1., max(0., (z-.09)/.57))
    return Vector((x * width, y * depth, height))

for obj in list(bpy.context.scene.objects):
    if obj.type == 'MESH':
        origin = Vector(obj.parent["anchor"])
        for v in obj.data.vertices:
            v.co = sculpt(origin + v.co) - sculpt(origin)
        if obj.parent.name in ("EarL", "EarR"):
            # The entire pinna, including the ridges and both membrane faces,
            # follows one continuous bend. Leave the cartilage at the base fixed.
            obj.shape_key_add(name="Basis")
            fold = obj.shape_key_add(name="Fold")
            for vertex in fold.data:
                x, y, z = vertex.co
                u = min(1., max(0., (abs(x) - .10) / .48))
                vertex.co = (x * (1. - .086 * u**3),
                             y + .116 * u**2, z - .121 * u**2)
    elif obj.type == 'EMPTY':
        parent = Vector(obj.parent["anchor"]) if obj.parent else Vector()
        obj.location = sculpt(obj["anchor"]) - sculpt(parent)

OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT / "station_gremlin.glb"), export_format="GLB",
                          export_texcoords=False, export_normals=True, export_animations=False)
