# Builds the weapons and the weapon station of DCT War in Blender 5.x, in a scene of its own ("DCT War"), and exports
# them for the ModKit. Run it from the Text Editor, or: exec(compile(open(PATH).read(), PATH, "exec"), {"__file__": PATH})
# Units are the game's: cm, X forward, Y right, Z up. A weapon's origin is the top of its grip, where the hand is.
import bpy, bmesh, math, os
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "DCTWar", "models")
S = 0.01                                     # Blender metres per cm

PALETTE = {                                  # sRGB, close to the game's own machines
    "navy": "2B303D", "ink": "181B23", "slate": "4A5263", "steel": "8E99AB", "light": "C6D0E0", "white": "E9EEF6",
    "rubber": "23252B", "brass": "D9A441", "copper": "C4703A", "yellow": "FFB82E", "red": "F0504A", "orange": "FF7A33",
    "teal": "2BA39B", "cyan": "57E3FF", "purple": "8A5CF0", "olive": "66704F", "olivedark": "474F39", "blue": "4F7FC4",
    "bluedark": "36588C", "board": "DDDCD3", "hole": "B4B3AB", "wood": "B98A5A", "hand": "E0382F",
}

def linear(h):
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return out

# Scene -------------------------------------------------------------------------------------------------------------
old = bpy.data.scenes.get("DCT War")
if old:                                      # only what an earlier run of this script made
    for o in list(old.collection.all_objects):
        if len(o.users_scene) <= 1:
            bpy.data.objects.remove(o)
    for c in list(old.collection.children_recursive):
        bpy.data.collections.remove(c)
    scene = old
else:
    scene = bpy.data.scenes.new("DCT War")

def material(name):
    m = bpy.data.materials.get("dctwar_" + name) or bpy.data.materials.new("dctwar_" + name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*linear(PALETTE[name]), 1)
    b.inputs["Roughness"].default_value = 0.55
    m.diffuse_color = (*linear(PALETTE[name]), 1)
    return m

# Building blocks: each returns (material, bmesh) in game axes ----------------------------------------------------------
def finish(bm, bevel, segs=2, angle=30):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0:
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and math.degrees(e.calc_face_angle(0)) > angle]
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=segs, profile=0.6, affect="EDGES", clamp_overlap=True)
    return bm

def turn(bm, at, pitch=0, yaw=0, roll=0):    # around `at`; pitch > 0 lifts the front
    m = Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Rotation(math.radians(-pitch), 4, "Y") @ Matrix.Rotation(math.radians(roll), 4, "X")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(at) @ m @ Matrix.Translation(-Vector(at)), verts=bm.verts)
    return bm

def box(mat, at, size, bevel=0.15, segs=1, **rot):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    finish(bm, min(bevel, min(size) * 0.45), segs)
    bmesh.ops.translate(bm, vec=at, verts=bm.verts)
    return mat, turn(bm, at, **rot) if rot else bm

def prof(mat, pts, width, y=0, bevel=0.2, segs=2):          # an outline seen from the side (x, z), `width` thick
    bm = bmesh.new()
    a = [bm.verts.new((x, y - width / 2, z)) for x, z in pts]
    b = [bm.verts.new((x, y + width / 2, z)) for x, z in pts]
    bm.faces.new(a); bm.faces.new(b)
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((a[i], a[j], b[j], b[i]))
    return mat, finish(bm, bevel, segs)

def band(mat, pts, width, thick, y=0, bevel=0.08, closed=False):  # a strip that follows a line (x, z)
    n, left, right = len(pts), [], []
    for i, p in enumerate(pts):
        q0 = pts[i - 1] if (i > 0 or closed) else p
        q1 = pts[(i + 1) % n] if (i < n - 1 or closed) else p
        d = Vector((q1[0] - q0[0], q1[1] - q0[1])).normalized()
        left.append((p[0] - d.y * thick / 2, p[1] + d.x * thick / 2))
        right.append((p[0] + d.y * thick / 2, p[1] - d.x * thick / 2))
    bm = bmesh.new()
    rings = [[bm.verts.new((x, y + s * width / 2, z)) for (x, z), s in ((l, -1), (l, 1), (r, 1), (r, -1))] for l, r in zip(left, right)]
    for i in range(n if closed else n - 1):
        a, b = rings[i], rings[(i + 1) % n]
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
    if not closed:
        bm.faces.new(rings[0]); bm.faces.new(rings[-1])
    return mat, finish(bm, bevel, 1)

def lathe(mat, line, at=(0, 0, 0), axis="x", sides=20, closed=False):   # (along, radius) turned around an axis
    bm = bmesh.new()
    rings = []
    for a, r in line:
        if r <= 0:
            rings.append([bm.verts.new((a, 0, 0))])
        else:
            rings.append([bm.verts.new((a, r * math.cos(2 * math.pi * (i + .5) / sides), r * math.sin(2 * math.pi * (i + .5) / sides))) for i in range(sides)])
    pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
    for a, b in pairs:
        for i in range(sides):
            j = (i + 1) % sides
            if len(a) == 1 and len(b) == 1: continue
            if len(a) == 1: bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1: bm.faces.new((a[i], a[j], b[0]))
            else: bm.faces.new((a[i], a[j], b[j], b[i]))
    if not closed:
        for r in (rings[0], rings[-1]):
            if len(r) > 1: bm.faces.new(r)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = {"x": Matrix(), "y": Matrix.Rotation(math.radians(90), 4, "Z"), "z": Matrix.Rotation(math.radians(-90), 4, "Y")}[axis]
    bmesh.ops.transform(bm, matrix=Matrix.Translation(at) @ m, verts=bm.verts)
    return mat, bm

def rod(mat, x1, x2, r, y=0, z=0, sides=20, c=0.15):         # a round bar along X with chamfered ends
    c = min(c, r * .5, abs(x2 - x1) * .4)
    return lathe(mat, [(x1, r - c), (x1 + c, r), (x2 - c, r), (x2, r - c)], (0, y, z), sides=sides)

def tube(mat, x1, x2, r, inner, y=0, z=0, sides=20, c=0.12):
    return lathe(mat, [(x1, inner), (x1, r - c), (x1 + c, r), (x2 - c, r), (x2, r - c), (x2, inner)], (0, y, z), sides=sides, closed=True)

def pin(mat, x, z, r, width, y=0, sides=10):                 # a screw or pin through the sides
    w = width / 2
    return lathe(mat, [(-w, r * .7), (-w + .08, r), (w - .08, r), (w, r * .7)], (x, y, z), "y", sides)

# Parts to objects -----------------------------------------------------------------------------------------------------
made = {}

def part(group, name, pieces):
    mesh = bpy.data.meshes.new(f"{group}.{name}")
    whole, slots = bmesh.new(), []
    for mat, bm in pieces:
        if mat not in slots: slots.append(mat)
        for f in bm.faces: f.material_index = slots.index(mat)
        tmp = bpy.data.meshes.new("tmp"); bm.to_mesh(tmp); bm.free()
        whole.from_mesh(tmp); bpy.data.meshes.remove(tmp)
    # game axes (left-handed) to Blender (right-handed): Y is mirrored, so the faces are turned around
    bmesh.ops.transform(whole, matrix=Matrix.Diagonal((S, -S, S, 1)), verts=whole.verts)
    bmesh.ops.reverse_faces(whole, faces=whole.faces)
    bmesh.ops.triangulate(whole, faces=whole.faces)
    whole.to_mesh(mesh); whole.free()
    for m in slots: mesh.materials.append(material(m))
    o = bpy.data.objects.new(f"{group}.{name}", mesh)
    if group not in made:
        c = bpy.data.collections.new("dctwar_" + group); scene.collection.children.link(c)
        root = bpy.data.objects.new(f"{group}.root", None); root.empty_display_size = .05
        c.objects.link(root); made[group] = {"col": c, "root": root, "parts": {}}
    made[group]["col"].objects.link(o)
    o.parent = made[group]["root"]
    made[group]["parts"][name] = o
    return o

both = lambda f: [f(-1), f(1)]

# PISTOL ------------------------------------------------------------------------------------------------------------------
grip_axis = Vector((-0.31, 0, -0.951))
part("pistol", "body", [
    prof("navy", [(14.6, 4.0), (14.6, 2.5), (14.0, 2.0), (6.9, 2.0), (6.2, 1.5), (2.2, 1.5), (1.3, 0.6), (-1.0, -7.4), (-6.2, -6.2), (-4.2, 0.2),
                  (-4.6, 1.4), (-6.6, 2.7), (-6.4, 3.3), (-5.0, 4.0)], 2.5, bevel=.28),
    band("navy", [(6.9, 1.9), (7.1, 0.2), (6.5, -1.1), (5.4, -1.7), (2.6, -1.7), (0.9, -1.0)], 1.5, 0.55),
    prof("ink", [(3.3, 1.8), (4.4, 1.8), (4.1, 0.6), (4.6, -0.7), (4.0, -0.9), (3.3, 0.5)], 0.8, bevel=.1, segs=1),
    *both(lambda s: prof("rubber", [(0.6, -0.2), (-1.3, -6.7), (-5.2, -5.8), (-3.4, 0.1), (-3.0, 0.8), (0.2, 0.8)], .3, y=s * 1.33, bevel=.12)),
    *[box("slate", (0.25 - 0.31 * k * 1.02 - .1, 0, -1.2 - k * 1.0), (.35, 2.2, .45), .1, pitch=-18) for k in range(5)],
    *[box("slate", (-1.9 - .31 * k * .95 + d, s * 1.47, -1.0 - k * .95), (.5, .12, .5), .05, pitch=-18) for s in (-1, 1) for k in range(5) for d in (-1.1, 0, 1.1)],
    *[box("ink", (9.2 + 1.5 * k, 0, 1.95), (.7, 2.0, .35), .08) for k in range(4)],
    tube("steel", 9.0, 16.0, .85, .5, z=5.5), rod("ink", 9, 15.3, .5, z=5.5, sides=12),
    pin("steel", 5.4, 3.1, .28, 2.75), pin("steel", -3.2, 2.9, .28, 2.75), box("slate", (2.6, -1.4, 3.3), (2.4, .3, .5), .1), box("slate", (-0.2, -1.42, .9), (.8, .35, .8), .15),
])
part("pistol", "slide", [
    prof("slate", [(15.2, 4.1), (15.2, 6.4), (14.5, 7.4), (-5.2, 7.4), (-5.7, 6.9), (-5.7, 4.1)], 2.6, bevel=.32, segs=2),
    tube("ink", 15.0, 15.35, 1.0, .85, z=5.5, sides=16),
    *[box("navy", (-4.9 + .75 * k, s * 1.31, 5.7), (.32, .16, 2.3), .05, pitch=8) for s in (-1, 1) for k in range(6)],
    *[box("navy", (11.0 + .75 * k, s * 1.31, 5.7), (.32, .16, 2.3), .05, pitch=8) for s in (-1, 1) for k in range(4)],
    box("steel", (4.6, .72, 6.62), (4.6, 1.3, 1.65), .1), box("ink", (1.95, 1.3, 6.3), (.7, .2, .5), .05),
    prof("ink", [(13.2, 7.3), (14.3, 7.3), (14.1, 8.2), (13.6, 8.2)], .5, bevel=.06, segs=1), box("orange", (13.45, 0, 7.95), (.12, .3, .3), .03),
    *both(lambda s: box("ink", (-4.4, s * .72, 7.75), (1.1, .75, .85), .1)), box("ink", (-4.4, 0, 7.45), (1.1, 2.1, .4), .08),
    *both(lambda s: box("cyan", (-4.99, s * .72, 7.85), (.1, .28, .28), .02)),
    box("ink", (-5.75, 0, 5.4), (.2, 1.2, 1.4), .05),
])
part("pistol", "mag", [
    prof("steel", [(0.7, 1.2), (-1.9, -7.4), (-5.5, -6.5), (-3.2, 1.2)], 1.7, bevel=.12, segs=1),
    prof("ink", [(-0.7, -7.3), (-1.0, -8.4), (-6.9, -7.0), (-6.5, -6.0)], 2.7, bevel=.22),
    box("orange", (-3.75, 0, -7.95), (1.6, 2.8, .3), .06, pitch=-13.5),
    *[pin("brass", -2.0 - .31 * k * 1.3, -.7 - 1.3 * k, .3, 1.76) for k in range(5)],
    rod("brass", -2.6, .2, .48, z=1.45, sides=12), lathe("copper", [(.2, .45), (.8, .32), (1.15, 0)], (0, 0, 1.45), sides=12),
])

# RIFLE -------------------------------------------------------------------------------------------------------------------
def rail(x1, x2, z, w=2.0):
    n = int((x2 - x1) / 1.5)
    return [box("ink", ((x1 + x2) / 2, 0, z), (x2 - x1, w * .8, .4), .06)] + [box("ink", (x1 + .75 + 1.5 * k, 0, z + .4), (.85, w, .5), .1) for k in range(n)]

octagon = lambda r: [(r * math.cos(math.radians(22.5 + 45 * i)), r * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
part("rifle", "body", [
    prof("navy", [(17.5, 3.2), (17.5, 7.6), (16.8, 8.2), (-9.4, 8.2), (-10.4, 7.2), (-10.4, 4.6), (-9.0, 3.2)], 3.6, bevel=.35),
    prof("navy", [(14.4, 3.4), (14.4, -.6), (13.6, -1.4), (7.4, -1.4), (6.9, 1.0), (6.0, 1.4), (1.4, 1.4), (-4.6, 1.4), (-8.6, 2.0), (-9.4, 3.4)], 3.2, bevel=.3),
    prof("ink", [(15.0, -.4), (15.0, -1.6), (7.0, -1.6), (7.0, -.4)], 3.5, bevel=.25),
    band("navy", [(7.0, 0.6), (6.6, -1.2), (5.6, -1.9), (2.4, -1.9), (0.9, -.9)], 1.5, .6),
    prof("ink", [(3.4, 1.7), (4.6, 1.7), (4.3, .5), (4.8, -.9), (4.2, -1.1), (3.4, .5)], .8, bevel=.1, segs=1),
    prof("rubber", [(1.2, 1.6), (.9, -.2), (-1.7, -8.2), (-2.4, -8.8), (-6.4, -7.7), (-6.6, -7.0), (-4.2, .2), (-4.8, 1.6)], 2.8, bevel=.5, segs=2),
    *[box("slate", (-2.3 - .32 * k * 1.1, s * 1.42, -1.6 - 1.1 * k), (3.0, .16, .4), .05, pitch=16) for s in (-1, 1) for k in range(5)],
    # handguard with openings, barrel and muzzle brake
    lathe("light", [(17.6, 2.3), (17.9, 2.55), (39.2, 2.55), (39.6, 2.3)], (0, 0, 5.6), sides=8),
    *[box("ink", (20.8 + 4.6 * k, s * 2.36, 5.6), (3.2, .16, 1.0), .07) for s in (-1, 1) for k in range(4)],
    *[box("ink", (20.8 + 4.6 * k, 0, 3.26), (3.2, 1.0, .16), .07) for k in range(4)],
    box("teal", (28.6, 0, 7.98), (21.2, .9, .16), .05),
    rod("slate", 39, 50.2, .85, z=5.6), tube("slate", 41.5, 44, 1.25, .85, z=5.6), box("slate", (42.7, 0, 7.0), (1.6, 1.0, 1.9), .2),
    tube("ink", 49.4, 54.2, 1.25, .62, z=5.6, sides=16), rod("rubber", 49.8, 53.2, .62, z=5.6, sides=12),
    *[box("steel", (50.9 + 1.1 * k, s * 1.16, 5.6), (.5, .25, 1.2), .05) for s in (-1, 1) for k in range(3)],
    # stock
    rod("ink", -20, -9.8, 1.5, z=5.6), prof("navy", [(-13.6, 7.6), (-29.4, 7.8), (-30.2, 7.2), (-30.2, -2.6), (-29.2, -3.2), (-27.0, -2.8), (-19.6, 3.2), (-13.6, 3.6)], 3.0, bevel=.45),
    prof("rubber", [(-30.0, 7.9), (-31.4, 7.6), (-31.4, -3.0), (-30.0, -3.3)], 3.3, bevel=.35),
    *both(lambda s: prof("ink", [(-17, 6.2), (-26.8, 6.4), (-26.8, .6), (-21.6, 4.2), (-17, 4.6)], .16, y=s * 1.5, bevel=.05, segs=1)),
    box("teal", (-22, 0, 7.76), (8, 1.0, .16), .05),
    # details of the receiver
    *rail(-9, 17.5, 8.4), box("steel", (4.6, 1.72, 6.0), (6.6, .3, 1.9), .1), box("ink", (4.6, 1.86, 5.0), (6.8, .16, .35), .05),
    pin("steel", -6.4, 2.6, .36, 3.45), pin("steel", 12.6, 2.4, .36, 3.45), pin("steel", 5.6, 2.3, .3, 3.4),
    pin("steel", -1.8, 2.5, .5, 3.6), box("steel", (-1.2, -1.85, 2.5), (1.7, .2, .4), .06), box("red", (.6, -1.66, 2.5), (.3, .12, .3), .02),
    box("yellow", (10.7, -1.66, 1.2), (3.2, .14, .5), .04), box("yellow", (10.7, 1.66, 1.2), (3.2, .14, .5), .04),
    # reflex sight
    prof("ink", [(1.6, 9.0), (9.2, 9.0), (9.2, 9.9), (8.4, 10.3), (2.4, 10.3), (1.6, 9.9)], 2.8, bevel=.2),
    *both(lambda s: prof("ink", [(4.0, 10.0), (8.6, 10.0), (8.0, 14.2), (6.0, 14.2)], .34, y=s * 1.55, bevel=.1, segs=1)),
    box("ink", (7.0, 0, 14.15), (2.4, 3.44, .4), .12), box("red", (7.48, 0, 12.1), (.08, .3, .3), .03),   # open, to aim through; the dot floats
    pin("steel", 2.8, 9.7, .4, 3.0),
    # hand stop
    prof("rubber", [(24, 3.2), (30, 3.2), (28.6, 1.4), (27.2, -1.6), (25.4, -1.8), (24.6, .6)], 2.0, bevel=.3),
])
part("rifle", "bolt", [
    prof("steel", [(-10.2, 7.9), (-10.2, 7.0), (-12.0, 7.0), (-12.5, 7.9)], 1.6, bevel=.12, segs=1),
    prof("ink", [(-10.6, 8.0), (-10.6, 7.1), (-12.0, 7.1), (-12.6, 8.0)], 5.0, bevel=.2, segs=1), box("steel", (2.6, 1.95, 6.2), (1.4, .5, .7), .12),
])
curve = lambda t: (11.0 + 1.9 * t * t, -14.0 * t)
front = [(curve(t / 6)[0] + 3.0 - .1 * t, curve(t / 6)[1] + 1.4) for t in range(7)]
back = [(curve(t / 6)[0] - 3.0 + .1 * t, curve(t / 6)[1] + .6) for t in range(7)]
part("rifle", "mag", [
    prof("slate", front + back[::-1], 2.4, bevel=.25),
    *[band("ink", [(f[0] - .5, f[1] - .3), (b[0] + .5, b[1] - .1)], 2.6, .35) for f, b in list(zip(front, back))[2:6]],
    prof("ink", [(front[-1][0] + .5, front[-1][1] + .3), (front[-1][0] + .4, front[-1][1] - .9), (back[-1][0] - .5, back[-1][1] - 1.1), (back[-1][0] - .5, back[-1][1] + .2)], 2.9, bevel=.25),
    box("yellow", (curve(.55)[0], -1.22, -7), (1.6, .12, 2.6), .04), box("yellow", (curve(.55)[0], 1.22, -7), (1.6, .12, 2.6), .04),
    rod("brass", 8.3, 11.8, .5, z=1.7, sides=12), lathe("copper", [(11.8, .4), (13.2, .28), (14.0, 0)], (0, 0, 1.7), sides=12),
])

# ZAPPER ------------------------------------------------------------------------------------------------------------------
part("zapper", "body", [
    prof("white", [(10.6, 1.6), (10.6, 7.0), (9.4, 8.4), (2.4, 8.4), (1.4, 7.4), (-5.6, 7.4), (-7.6, 5.6), (-7.6, 3.6), (-6.2, 1.6)], 4.6, bevel=.7, segs=3),
    prof("navy", [(9.6, 2.0), (9.6, .6), (-5.4, .6), (-6.6, 2.0)], 4.0, bevel=.3),
    prof("navy", [(1.2, 1.4), (.9, 0), (-1.7, -8.0), (-2.4, -8.6), (-6.4, -7.5), (-6.6, -6.8), (-4.2, 0), (-4.8, 1.4)], 3.0, bevel=.55, segs=2),
    *[box("purple", (-2.1 - .32 * k * 1.2, s * 1.5, -2.2 - 1.2 * k), (2.6, .18, .4), .06, pitch=16) for s in (-1, 1) for k in range(4)],
    band("navy", [(8.0, .9), (7.8, -1.2), (6.6, -2.2), (2.4, -2.2), (.8, -1.2)], 1.6, .7),
    prof("purple", [(3.4, 1.0), (4.7, 1.0), (4.4, .1), (4.9, -1.1), (4.2, -1.3), (3.4, .1)], .9, bevel=.12, segs=1),
    *both(lambda s: prof("purple", [(8.8, 5.6), (8.8, 6.3), (-4.4, 6.3), (-5.4, 5.6)], .16, y=s * 2.32, bevel=.05, segs=1)),
    *both(lambda s: prof("ink", [(8.6, 2.6), (8.6, 4.8), (2.0, 4.8), (1.0, 2.6)], .16, y=s * 2.32, bevel=.05, segs=1)),
    *[box("cyan", (2.9 + 1.15 * k, s * 2.42, 3.7), (.7, .1, 1.3), .03) for s in (-1, 1) for k in range(5)],
    # barrel with coils, and the prongs
    lathe("navy", [(10.2, 3.1), (11.0, 3.3), (12.2, 3.3), (12.8, 2.7)], (0, 0, 4.6), sides=16), rod("slate", 12, 26, 1.2, z=4.6, sides=16),
    *[box("white", (18.6, 2.9 * math.cos(a), 4.6 + 2.9 * math.sin(a)), (12.6, .7, .7), .15, roll=0) for a in (math.pi / 2, math.pi * 7 / 6, math.pi * 11 / 6)],
    lathe("navy", [(24.6, 2.6), (25.0, 3.2), (26.4, 3.2), (26.9, 2.4)], (0, 0, 4.6), sides=16),
    *[band("steel", [(26.4, 4.6 + s * 1.9), (28.6, 4.6 + s * 2.3), (31.6, 4.6 + s * 1.0)], .7, .55) for s in (-1, 1)],
    lathe("cyan", [(26.6, 0), (26.9, 1.0), (27.8, 1.15), (28.7, .8), (29.1, 0)], (0, 0, 4.6), sides=12),
    # screen at the back and a small sight
    box("ink", (-6.2, 0, 7.0), (1.0, 3.2, 2.2), .2, pitch=38), box("cyan", (-6.62, 0, 7.36), (.16, 2.5, 1.4), .04, pitch=38),
    box("navy", (6.6, 0, 8.7), (4.0, 1.4, .8), .2), box("navy", (7, 0, 9.8), (.9, .7, 1.8), .1),
    tube("purple", 6.5, 7.5, 1.95, 1.55, z=12.4, sides=20, c=.1), box("ink", (7, 0, 11.6), (.2, .16, 1.4), .02), box("cyan", (6.95, 0, 12.4), (.24, .24, .24), .03),
    pin("steel", 7.4, 1.3, .32, 4.15), pin("steel", -4.2, 2.2, .32, 4.4),
])
part("zapper", "coil", [tube("copper", x, x + 1.7, r, 1.2, z=4.6, sides=18, c=.35) for x, r in ((13.6, 2.4), (17.0, 2.25), (20.4, 2.1))]
     + [box("cyan", (x + .85, (r + .02) * math.cos(a), 4.6 + (r + .02) * math.sin(a)), (.8, .3, .3), .05) for x, r in ((13.6, 2.4), (17.0, 2.25), (20.4, 2.1)) for a in [k * math.pi / 3 for k in range(6)]])
part("zapper", "mag", [                                     # the power cell, goes in from above
    lathe("navy", [(-4.8, 1.0), (-4.4, 1.6), (-3.4, 1.6), (-3.2, 1.3)], (0, 0, 8.6), sides=14), rod("cyan", -3.4, .2, 1.3, z=8.6, sides=14),
    lathe("navy", [(0, 1.3), (.2, 1.6), (1.2, 1.6), (1.6, 1.0)], (0, 0, 8.6), sides=14), *[tube("purple", -2.6 + 1.2 * k, -2.2 + 1.2 * k, 1.42, 1.25, z=8.6, sides=14, c=.05) for k in range(2)],
    box("steel", (-1.6, 0, 10.3), (3.0, .7, .5), .15),
])

# ROCKET LAUNCHER -----------------------------------------------------------------------------------------------------------
part("rocket", "body", [
    tube("olive", -38, 36, 5.4, 4.7, z=6, sides=24, c=.2), tube("olivedark", 33.5, 37.6, 6.2, 4.7, z=6, sides=24, c=.4), tube("olivedark", 14, 16, 5.9, 5.3, z=6, sides=24, c=.3),
    tube("olivedark", -26, -24, 5.9, 5.3, z=6, sides=24, c=.3),
    *[tube("yellow", x, x + 1.4, 5.47, 5.3, z=6, sides=24, c=.02) for x in (28.6, 31.2)],
    lathe("navy", [(-38.5, 4.4), (-38.5, 5.6), (-37.4, 5.9), (-40.8, 5.0), (-48, 7.4), (-48.6, 7.2), (-41, 4.2)], (0, 0, 6), sides=24, closed=True),
    # grips and trigger
    box("navy", (4, 0, .4), (22, 3.4, 2.0), .4, 2),
    prof("rubber", [(1.8, 0), (1.3, -1.6), (-1.0, -9.0), (-1.8, -9.6), (-5.6, -8.6), (-5.8, -7.9), (-3.4, -1.4), (-3.8, 0)], 3.0, bevel=.55, segs=2),
    band("navy", [(8.0, -.4), (7.8, -2.6), (6.6, -3.5), (2.8, -3.5), (1.2, -2.4)], 1.6, .7),
    prof("red", [(4.0, -.3), (5.3, -.3), (5.0, -1.3), (5.5, -2.5), (4.8, -2.7), (4.0, -1.3)], .9, bevel=.12, segs=1),
    prof("rubber", [(21.4, 1.4), (17.4, 1.4), (17.6, -6.4), (18.4, -7.0), (20.6, -7.0), (21.4, -6.4)], 3.0, bevel=.55, segs=2), box("navy", (19.4, 0, .9), (6, 3.6, 1.6), .3),
    *[box("slate", (19.5, s * 1.5, -1.4 - 1.3 * k), (2.6, .16, .5), .05) for s in (-1, 1) for k in range(4)],
    # shoulder rest and bands
    prof("rubber", [(-10, 1.2), (-23, 1.2), (-22, -1.4), (-18.6, -2.6), (-14, -2.4), (-11, -1.0)], 5.2, bevel=.6, segs=2),
    # sight on the left
    box("navy", (6, -6.4, 8.4), (6, 2.0, 1.6), .3), prof("navy", [(1.2, 8.0), (13.6, 8.0), (14.4, 9.0), (14.4, 11.4), (13.4, 12.2), (2.0, 12.2), (1.2, 11.4)], 4.2, y=-8.6, bevel=.5),
    box("yellow", (7.6, -10.74, 10.0), (6, .12, 1.0), .04), pin("steel", 3.4, 12.4, .8, 1.2, y=-8.6),
    # an open frame with a cross to aim through
    *both(lambda s: prof("ink", [(7.0, 12.0), (12.0, 12.0), (11.4, 19.2), (8.6, 19.2)], .5, y=-8.6 + s * 3.1, bevel=.12, segs=1)), box("ink", (10, -8.6, 19.2), (3.0, 6.7, .5), .15),
    box("red", (10, -8.6, 16), (.12, 1.6, .14), .02), box("red", (10, -8.6, 16), (.12, .14, 1.6), .02),
    *both(lambda s: box("ink", (10, -8.6 + s * 2.1, 16), (.12, 1.6, .1), .02)), box("ink", (10, -8.6, 13.7), (.12, .1, 3.0), .02),
    # plate, carrying handle
    box("light", (-6, 5.36, 6), (9, .3, 3.2), .1), box("red", (-9, 5.54, 6), (1.2, .14, 2.0), .03), *[box("slate", (-5, 5.54, 6.9 - .9 * k), (5 - k, .14, .35), .03) for k in range(3)],
    band("navy", [(-6, 11.2), (-5, 14.2), (-15, 14.2), (-16, 11.2)], 2.2, .9),
])
part("rocket", "mag", [                                     # the rocket
    rod("slate", 6, 37, 3.6, z=6, sides=20), lathe("olivedark", [(36.4, 3.6), (38.2, 4.5), (43, 4.5), (49, 2.4), (52, .9), (52.4, 0)], (0, 0, 6), sides=20),
    tube("yellow", 39.4, 40.8, 4.6, 4.4, z=6, sides=20, c=.03), rod("steel", 51.6, 54, .55, z=6, sides=12), rod("orange", 53.6, 54.6, .3, z=6, sides=10),
    *[box("navy", (9, 3.9 * math.cos(a), 6 + 3.9 * math.sin(a)), (4.4, .8, .8), .1) for a in [k * math.pi / 2 for k in range(4)]], rod("orange", 5, 6.4, 2.0, z=6, sides=14),
])

# WRENCH --------------------------------------------------------------------------------------------------------------------
part("wrench", "body", [
    prof("light", [(-1.7, 6), (-2.0, 18), (-3.4, 22), (-4.6, 25), (-4.4, 29.6), (-3.2, 31), (-1.6, 30.4), (-1.5, 27.2), (4.2, 27.2), (4.4, 24.6), (2.4, 21), (1.9, 18), (1.7, 6)], 1.7, bevel=.3),
    *both(lambda s: prof("steel", [(-.8, 8), (-.9, 17.4), (.9, 17.4), (.8, 8)], .16, y=s * .84, bevel=.05, segs=1)),
    prof("red", [(-1.9, 7), (-2.3, 4), (-2.0, -4), (-2.5, -8), (-1.6, -9.4), (1.6, -9.4), (2.5, -8), (2.0, -4), (2.3, 4), (1.9, 7)], 2.5, bevel=.5, segs=2),
    *[box("ink", (0, 0, 4.6 - 1.9 * k), (4.5 - .1 * k, 2.62, .5), .1) for k in range(6)], pin("ink", 0, -8.0, .75, 2.62),
    # moving jaw and its screw
    prof("steel", [(1.7, 26.6), (4.4, 26.6), (4.7, 28.2), (4.6, 31.2), (3.4, 32.0), (2.2, 31.2), (2.0, 28)], 1.6, bevel=.22),
    lathe("ink", [(-1.3, .8), (-1.1, 1.1), (1.1, 1.1), (1.3, .8)], (1.0, 0, 23.8), sides=12), *[tube("steel", .0 + .55 * k, .25 + .55 * k, 1.2, 1.0, z=23.8, sides=12, c=.04) for k in range(4)],
])

# HANDS -------------------------------------------------------------------------------------------------------------------
# Round and smooth like the game's people. Balls along lines, melted into one surface. The mod gives them the avatar's
# colour. Origin: the middle of what they hold. The forearm is a part of its own: 40 cm along X, from the wrist on.
def hand(name, lines, lean=0, mirror=False, faces=1500):
    bm = bmesh.new()
    for line in lines:                       # points (x, y, z, radius)
        for a, b in zip(line, line[1:]):
            n = max(1, math.ceil((Vector(b[:3]) - Vector(a[:3])).length / (min(a[3], b[3]) * .4)))
            for i in range(n + 1):
                x, y, z, r = (p + (q - p) * i / n for p, q in zip(a, b))
                bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r * S, matrix=Matrix.Translation(Vector((x + lean * z, y if mirror else -y, z)) * S))
    me = bpy.data.meshes.new("hand." + name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("hand." + name, me); hands_col.objects.link(o)
    m = o.modifiers.new("melt", "REMESH"); m.mode = "VOXEL"; m.voxel_size = .22 * S
    m = o.modifiers.new("smooth", "SMOOTH"); m.factor = .5; m.iterations = 7
    scene.view_layers[0].update()
    count = len(o.evaluated_get(scene.view_layers[0].depsgraph).data.polygons) * 2
    m = o.modifiers.new("less", "DECIMATE"); m.ratio = min(1, faces / count); m.use_collapse_triangulate = True
    scene.view_layers[0].update()
    done = bpy.data.meshes.new_from_object(o.evaluated_get(scene.view_layers[0].depsgraph))
    o.modifiers.clear(); o.data = done; bpy.data.meshes.remove(me)
    done.name = "hand." + name
    done.materials.clear(); done.materials.append(material("hand"))
    for p in done.polygons: p.use_smooth, p.material_index = True, 0
    return o

hands_col = bpy.data.collections.new("dctwar_hands"); scene.collection.children.link(hands_col)
finger = lambda z, r=1.0: [(-2.6, 2.5, z, r), (0.8, 2.75, z, r), (3.4, 2.1, z, r), (4.0, 0, z, r), (3.1, -2.0, z, r), (1.2, -2.5, z, r * .95)]
palm = [[(-3.9, 1.0, 1.3, 1.7), (-3.9, 1.2, -4.2, 1.7)], [(-2.6, 2.2, 1.0, 1.3), (-2.6, 2.3, -4.4, 1.3)]]
arm = [(-4.2, 1.2, -1.6, 2.1), (-5.6, 1.5, -2.6, 2.1)]            # the wrist
thumb = [(-3.8, .2, 1.4, 1.2), (-2.6, -2.2, 2.0, 1.15), (0.8, -2.7, 2.2, 1.0)]
HANDS = {
    "gun": hand("gun", palm + [arm, thumb, finger(-.6), finger(-2.5), finger(-4.3, .9), [(-2.6, 2.5, 1.4, 1.0), (1.8, 2.5, 1.8, .95), (4.6, 1.7, 1.6, .9), (5.6, .5, 1.4, .8)]], lean=.3),
    "fist": hand("fist", palm + [arm, thumb, finger(1.3), finger(-.6), finger(-2.5), finger(-4.3, .9)]),
    "fist_left": hand("fist_left", palm + [arm, thumb, finger(1.3), finger(-.6), finger(-2.5), finger(-4.3, .9)], mirror=True),
    "cup": hand("cup", [[(-2.6, -.4, -4.3, 1.6), (3.0, -.4, -4.3, 1.5)], [(-2.6, -1.4, -3.9, 1.4), (2.4, -1.4, -3.9, 1.3)],
        *[[(x, -.4, -4.2, 1.0), (x, 2.4, -3.8, 1.0), (x, 3.7, -1.8, .95), (x, 3.7, .9, .9)] for x in (-2.7, -.8, 1.1, 3.0)],
        [(-2.4, -1.8, -3.9, 1.2), (-.6, -3.7, -2.0, 1.1), (1.2, -3.7, .8, 1.0)],
        [(-2.8, -.8, -4.6, 2.0), (-4.6, -1.5, -5.4, 2.0)]]),
    "arm": hand("arm", [[(0, 0, 0, 2.1), (6, 0, 0, 2.2), (40, 0, 0, 3.4)]], faces=700),
}
# The same places as in DCTWar/anims.lua (hands, at): only for viewing here, animate.py moves them
WORN = {"pistol": ("gun", "fist_left"), "rifle": ("gun", "cup"), "zapper": ("gun", "cup"), "rocket": ("gun", "fist_left"), "wrench": ("fist",)}

# STATION -------------------------------------------------------------------------------------------------------------------
# Fits the game's storage shelf: 60 deep (X), 120 wide (Y), 220 high. The front looks to +X.
def drawer(y, z, w, h, stripe):
    return [box("blue", (28.4, y, z), (2, w, h), .35), box("light", (30.0, y, z + h * .22), (1.4, w * .42, 1.3), .3), box(stripe, (29.45, y + w * .38, z - h * .25), (.2, w * .12, h * .2), .04)]

part("station", "station", [
    box("ink", (0, 0, 4), (56, 116, 8), .8), box("bluedark", (-2, 0, 42), (54, 118, 70), .8),
    *[p for k in range(3) for p in drawer(-29.4, 66 - 23 * k, 55, 20.5, ("yellow", "teal", "purple")[k])],
    box("bluedark", (28.2, 29.4, 43), (1.6, 55, 66.5), .3), box("ink", (28.9, 29.4, 43), (.8, 49, 60), .3), *[box("slate", (29.4, 29.4, 20 + 5 * k), (.6, 45, 1.2), .1) for k in range(10)],
    *[box("ink", (29.6, 29.4 + s * 22, 43 + t * 27), (.6, 1.8, 1.8), .3) for s in (-1, 1) for t in (-1, 1)],
    box("light", (0, 0, 79), (60, 120, 4), .7, 2), box("navy", (4, 0, 81.3), (40, 104, .8), .3),
    # back wall, posts, canopy with a lamp and the sign
    box("board", (-27, 0, 138), (3, 112, 114), .3), *both(lambda s: box("blue", (-25, s * 57.5, 138), (9, 5, 116), .6)), box("blue", (-25, 0, 194), (9, 118, 5), .6),
    *[box("hole", (-25.4, -52 + 8 * i, 90 + 8 * k), (.3, 1.1, 1.1), 0) for i in range(14) for k in range(13)],
    box("navy", (-12, 0, 200), (34, 120, 6), .8), box("white", (-8, 0, 196.7), (20, 100, .9), .3), box("ink", (4.6, 0, 208), (3, 74, 14), .8, 2),
    box("cyan", (6.2, 0, 202.2), (.4, 68, .7), .1),
    box("cyan", (6.2, 0, 213.8), (.4, 68, .7), .1),
    # on the counter: cutting mat, ammo boxes, a crate
    box("teal", (10, -20, 81.9), (24, 46, .5), .2), *[box("olive", (-14, 28 + 14 * k, 87), (16, 11, 10), .5) for k in range(2)], *[box("yellow", (-5.8, 28 + 14 * k, 87), (.3, 7, 2.4), .05) for k in range(2)],
    *[box("olivedark", (-14, 28 + 14 * k, 92.6), (17, 12, 1.8), .4) for k in range(2)], *[lathe("brass", [(81.8, .9), (86.0, .9), (86.6, .6)], (14, 24 + 3.4 * k, 0), "z", 10) for k in range(6)],
    *[lathe("copper", [(86.4, .75), (88.4, .5), (89.4, 0)], (14, 24 + 3.4 * k, 0), "z", 10) for k in range(6)],
])
# The sign's letters, as strokes on a 4 x 6 grid
LETTERS = {"A": [((0, 0), (0, 5)), ((0, 5), (1, 6)), ((1, 6), (2, 6)), ((2, 6), (3, 5)), ((3, 5), (3, 0)), ((0, 2.6), (3, 2.6))], "R": [((0, 0), (0, 6)), ((0, 6), (2.4, 6)), ((2.4, 6), (3, 5.2)), ((3, 5.2), (3, 3.8)), ((3, 3.8), (2.4, 3)), ((2.4, 3), (0, 3)), ((1.6, 3), (3, 0))],
           "M": [((0, 0), (0, 6)), ((0, 6), (1.75, 3)), ((1.75, 3), (3.5, 6)), ((3.5, 6), (3.5, 0))], "O": [((0, 1), (0, 5)), ((0, 5), (1, 6)), ((1, 6), (2, 6)), ((2, 6), (3, 5)), ((3, 5), (3, 1)), ((3, 1), (2, 0)), ((2, 0), (1, 0)), ((1, 0), (0, 1))], "Y": [((0, 6), (1.5, 3)), ((3, 6), (1.5, 3)), ((1.5, 3), (1.5, 0))]}
strokes = []
for i, ch in enumerate("ARMORY"):
    for (y1, z1), (y2, z2) in LETTERS[ch]:
        # the reader stands in front (+X) and looks to -X: their right is -Y
        a, b = (25.5 - i * 9.3 - y1 * 1.25, 204.3 + z1 * 1.25), (25.5 - i * 9.3 - y2 * 1.25, 204.3 + z2 * 1.25)
        dy, dz = b[0] - a[0], b[1] - a[1]
        length, ang = math.hypot(dy, dz) + .9, math.degrees(math.atan2(dz, dy))
        strokes.append(box("white", (6.4, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2), (.6, length, .9), .1, roll=ang))
part("station", "sign", strokes)

# The weapons on the wall: side on, muzzle to the reader's left (+Y)
WALL = {"rifle": (6, 170), "rocket": (0, 141), "pistol": (30, 116), "zapper": (-20, 113), "wrench": (-46, 104)}
wall_objects, pegs = {}, []
for group, (y, z) in WALL.items():
    m = Matrix.Translation(Vector((-19 if group == "rocket" else -21.5, -y, z)) * S) @ Matrix.Rotation(math.radians(-90), 4, "Z")
    joined = []
    for o in list(made[group]["parts"].values()):
        c = bpy.data.objects.new(f"station.{group}.{o.name.split('.')[1]}", o.data)
        made["station"]["col"].objects.link(c); c.parent = made["station"]["root"]; c.matrix_basis = m
        joined.append(c)
    wall_objects[group] = joined
    at = [(y + d, z + h) for d, h in {"rifle": ((-20, 1.5), (30, 1.5)), "rocket": ((-30, -.5), (28, -.5)), "pistol": ((10, .8), (4.5, 1)), "zapper": ((14, 1.2), (3, -.2)), "wrench": ((0, 20), (0, 9))}[group]]
    pegs.append(part("station", "pegs_" + group, [box("steel", (-20.5, py, pz), (10, 1.2, 1.2), .2) for py, pz in at]))

# Export: OBJ in cm, Z up. The ModKit mirrors Y itself.
def write_obj(name, groups):
    lines, base, tris, used = ["mtllib dctwar.mtl"], 1, 0, set()
    for group, objects in groups:
        lines.append("o " + group)
        for o in objects:
            m = o.matrix_basis if group != "body" and o.name.startswith("station") else Matrix()
            me = o.data
            lines += ["v %.3f %.3f %.3f" % tuple(m @ v.co / S) for v in me.vertices]
            by = {}
            for p in me.polygons: by.setdefault(p.material_index, []).append(p)
            for i, ps in by.items():
                mat = me.materials[i].name[len("dctwar_"):]; used.add(mat)
                lines.append("usemtl " + mat)
                lines += ["f " + " ".join(str(v + base) for v in p.vertices) for p in ps]; tris += len(ps)
            base += len(me.vertices)
    with open(os.path.join(OUT, name + ".obj"), "w", newline="\n") as f: f.write("\n".join(lines) + "\n")
    return tris

os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT, "dctwar.mtl"), "w", newline="\n") as f:
    f.write("\n".join("newmtl %s\nKd %.4f %.4f %.4f\n" % (n, *linear(h)) for n, h in PALETTE.items()))
report = {}
for group, g in made.items():
    if group == "station": continue
    for name, o in g["parts"].items(): report[f"{group}_{name}"] = write_obj(f"{group}_{name}", [(name, [o])])
for name, o in HANDS.items(): report["hand_" + name] = write_obj("hand_" + name, [(name, [o])])
st = made["station"]["parts"]
report["station"] = write_obj("station", [("station", [st["station"], st["sign"], *pegs])] + [(k, v) for k, v in wall_objects.items()])

# Spread the weapons out for viewing in Blender
for i, group in enumerate(("pistol", "rifle", "zapper", "rocket", "wrench")):
    made[group]["root"].location = (0, i * .4, 1)
made["station"]["root"].location = (-2, .8, 0)
hands_col.hide_render = hands_col.hide_viewport = True
for group, names in WORN.items():
    for side, name in zip(("right", "left"), names):
        o = bpy.data.objects.new(f"{group}.{side}", HANDS[name].data)
        made[group]["col"].objects.link(o); o.parent = made[group]["root"]
        o = bpy.data.objects.new(f"{group}.{side}_arm", HANDS["arm"].data)
        made[group]["col"].objects.link(o); o.parent = made[group]["root"]
result = report
