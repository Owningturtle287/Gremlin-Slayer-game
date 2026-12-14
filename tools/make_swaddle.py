"""Original nursery model. Run with blender -b --factory-startup -P tools/make_swaddle.py"""
from pathlib import Path
from math import sin, cos, exp, sqrt, pi, tau
import bpy
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
dest = Path(__file__).resolve().parents[1] / 'art' / 'swaddle.glb'


def mat(name, rgb, rough=.84):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value = (*rgb, 1)
    shader.inputs['Roughness'].default_value = rough
    return m


wool = mat('Cotton', (.78, .674, .495))
knit = mat('Knitted seafoam', (.097, .337, .322))
hem = mat('Teal ribbon', (.032, .146, .148))
skin = mat('Skin', (.72, .334, .198), .54)
rose = mat('Ear folds', (.57, .185, .125), .62)
lash = mat('Lashes', (.064, .027, .019), .73)
brow = mat('Brow', (.253, .108, .064))
amber = mat('Ochre', (.91, .44, .094), .4)
dummy = mat('Silicone', (.049, .251, .244), .39)
parts = []


def xyz(p):
    return Vector((p[0], -p[2], p[1]))


def shape(name, coords, faces, material, tint=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([xyz(p) for p in coords], [], faces)
    mesh.update()
    for face in mesh.polygons:
        face.use_smooth = True
    mesh.materials.append(material)
    color = mesh.color_attributes.new(name='Color', type='FLOAT_COLOR', domain='POINT')
    for i, p in enumerate(coords):
        color.data[i].color = (*(tint(*p) if tint else (1., 1., 1.)), 1.)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    parts.append(ob)
    return ob


def rings(name, fn, material, count, sides, tint=None):
    points = [fn(i/count, tau*j/sides) for i in range(count+1) for j in range(sides)]
    faces = []
    for i in range(count):
        for j in range(sides):
            b = i*sides
            a, c = b+j, b+(j+1)%sides
            faces.append((a, c, c+sides, a+sides))
    return shape(name, points, faces, material, tint)


def oval(name, center, size, material, sides=16):
    def point(u, a):
        r = sin(pi*u)
        return (center[0]-size[0]*cos(pi*u), center[1]+size[1]*r*cos(a), center[2]+size[2]*r*sin(a))
    rings(name, point, material, sides//2, sides)


def cord(name, points, size, material, taper=False):
    pts = list(map(Vector, points))
    frames = []
    for i, p in enumerate(pts):
        tangent = (pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
        axis = frames[-1][0] if frames else Vector((0,0,1))
        normal = (axis - axis.dot(tangent)*tangent).normalized()
        frames.append((normal, tangent.cross(normal)))

    def point(u,a):
        i = round(u*(len(pts)-1))
        r = size*(.12 + .88*sin(pi*u)**.55 if taper else 1.)
        return pts[i] + (frames[i][0]*cos(a)+frames[i][1]*sin(a))*r
    rings(name,point,material,len(pts)-1,7)


# Elliptical padded wrap. Two diagonal overlaps change angle at the middle.
def blanket(u, a):
    x = -.103 - .238*cos(u*pi)
    r = sin(u*pi)**.65
    y = .13*r*cos(a)
    fold = .003*sin(6*a+13*u) + .002*sin(12*a-19*u)
    for cx, slope in [(-.205,.33),(-.1,-.68),(.028,.52)]:
        t = (x - cx - slope*y)/.022
        fold += .006*exp(-t*t)-.004*exp(-(t+.96)**2)
    return x, y+fold*cos(a)*r, (.12+fold)*r*sin(a)


rings('Padded wrap', blanket, wool, 52, 44)
oval('Lining',(.155,.018,-.047),(.176,.125,.083),knit,32)
oval('Inner hood',(.163,.018,-.035),(.158,.111,.081),wool,32)


def shawl(x0, slope, width, extra, material):
    def point(u,a):
        x = x0 + u*width
        r = sqrt(max(.001, 1-((x+.103)/.238)**2))**.65
        y = .132*r*cos(a)
        x += slope*y
        r = sqrt(max(.001, 1-((x+.103)/.238)**2))**.65
        ridge = .0038*sin(5*a+u*3)+.0019*sin(23*u+sin(a*6))
        # Both edges turn under the previous fold instead of ending in air.
        ridge -= (extra+.011)*exp(-(u/.043)**2)
        ridge -= .005*exp(-((u-1)/.075)**2)
        return x, (.133*r+extra+ridge)*cos(a), (.125*r+extra+ridge)*sin(a)
    rings('Fold',point,material,20,48)
    for u,r,trim in [(1,.005,knit),(.91,.00135,hem),(.088,.004,material)]:
        cord('Binding',[point(u, tau*i/52) for i in range(53)],r,trim)


shawl(-.21,.43,.123,.009,wool)
shawl(-.14,-.44,.174,.019,wool)
shawl(-.103,.38,.170,.031,knit)
# A sewn little five-pointed star on the outer fold.
def badge(x,y):
    u = (x+.103-.38*y)/.17
    a = pi/2 - y/.158
    z = .125*sqrt(1-((x+.103)/.238)**2)**.65 + .031 + .0038*sin(5*a+u*3)+.0019*sin(23*u+sin(a*6))
    return x,y,z*sin(a)+.0016


points = [badge(-.011,0)]
for i in range(10):
    r = .021 if i%2==0 else .010
    points.append(badge(-.011+r*cos(tau*i/10),r*sin(tau*i/10)))
shape('Badge',points,[(0,i+1,(i+1)%10+1) for i in range(10)],amber)

# A single continuous face with full cheeks and a recessed nose bridge.
X,Y,Z = .187,.025,.023
A,B,C = .108,.092,.092


def g(x,y,w,h):
    return exp(-(x/w)**2-(y/h)**2)


def sculpt(x,y):
    return (.013*g(x+.019,y,.014,.013)+.005*g(x+.001,y,.032,.011)
            +.008*g(x+.039,y,.029,.039)+.009*g(x+.029,abs(y)-.044,.030,.027)
            -.004*g(x-.002,abs(y)-.036,.014,.026)+.004*g(x-.021,abs(y)-.037,.017,.026))


def face(x,y):
    return X+x, Y+y, Z+C*sqrt(max(.001,1-(x/A)**2-(y/B)**2))+sculpt(x,y)


def shape_head(u,a):
    x = -A*cos(u*pi)
    y = B*sin(u*pi)*cos(a)
    return X+x,Y+y,Z+C*sin(u*pi)*sin(a)+sculpt(x,y)*max(0,sin(a))**.5


def blush(x,y,z):
    k = g(x-X+.034,abs(y-Y)-.047,.023,.023)
    return 1.,1.-.42*k,1.-.23*k


rings('Sleeping child',shape_head,skin,54,68,blush)
for side in [-1,1]:
    oval('Ear',(X-.013,Y+side*.088,Z),(.023,.012,.017),skin)
    oval('Ear fold',(X-.013,Y+side*.092,Z+.011),(.012,.006,.005),rose)
    for offset,thick,material in [(0,.00165,lash),(.004,.00085,rose),(.018,.0016,brow)]:
        curve = []
        for j in range(-9,10):
            t = j/9
            x = .001 + offset + (.005 if material==brow else -.004)*(1-t*t)+t*.001
            curve.append(face(x,side*(.036+t*.019)))
        cord('Closed lid',curve,thick,material,True)
    oval('Nostril',face(-.024,.007*side),(.00165,.0023,.0008),brow,10)

# Knitted cap and rolled ribbing follow the silhouette of the forehead.
def cap(u,a):
    angle = u*1.15 + .42
    ca,sa = cos(angle),sin(angle)
    ridge = .003*sin(a*8+u*3)*u
    return X+.121*sa-.012*cos(a)*ca, Y+ca*(.104+ridge)*cos(a), Z+ca*(.106+ridge)*sin(a)


rings('Beanie',cap,knit,16,40)
for u, r, material in [(0,.009,hem),(.083,.007,knit),(.14,.002,wool)]:
    cord('Beanie trim',[cap(u,tau*i/60) for i in range(61)],r,material)
oval('Cap knot',(.313,.035,.024),(.023,.027,.025),knit)
oval('Knot band',(.304,.03,.025),(.011,.026,.026),hem)
# The pacifier has a curved shield and an open handle.
px,py,pz = face(-.052,0.)
oval('Pacifier',(px,py,pz+.001),(.021,.035,.009),dummy,24)
oval('Shield',(px,py,pz+.009),(.013,.015,.008),wool)
oval('Button',(px,py,pz+.016),(.009,.011,.006),amber)
cord('Handle',[(px-.009-.015*sin(i*pi/24), py+.013*cos(i*pi/24),
                pz+.01+.014*sin(i*pi/24)) for i in range(25)],.0028,dummy)

for ob in parts:
    ob.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
child = bpy.context.object
child.name = 'Swaddle'
bpy.ops.export_scene.gltf(filepath=str(dest), export_format='GLB', export_animations=False,
                          export_texcoords=False,export_vertex_color='ACTIVE',use_selection=True)
