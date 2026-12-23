# Renders of the "DCT War" scene. SHOTS: list of (file, group, camera direction, frame width in m). Set by the caller.
import bpy, math
from mathutils import Vector
scene = bpy.data.scenes["DCT War"]
cam = bpy.data.objects.get("dctwar.camera") or bpy.data.objects.new("dctwar.camera", bpy.data.cameras.new("dctwar.camera"))
if cam.name not in scene.collection.objects: scene.collection.objects.link(cam)
scene.camera = cam
for n, e, r in (("key", 3.2, (50, 0, 35)), ("fill", 1.2, (60, 0, -120))):
    l = bpy.data.objects.get("dctwar." + n) or bpy.data.objects.new("dctwar." + n, bpy.data.lights.new("dctwar." + n, "SUN"))
    if l.name not in scene.collection.objects: scene.collection.objects.link(l)
    l.data.energy = e; l.rotation_euler = [math.radians(v) for v in r]; l.data.angle = .1
w = bpy.data.worlds.get("dctwar") or bpy.data.worlds.new("dctwar")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .7, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .7
scene.world = w
scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in {i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items} else scene.render.engine
scene.view_settings.view_transform = "Standard"
scene.render.film_transparent = TRANSPARENT
def shoot(path, group, direction, width, size=(1000, 560)):
    objs = [o for o in bpy.data.collections["dctwar_" + group].objects if o.type == "MESH"]
    for c in scene.collection.children: c.hide_render = c.name != "dctwar_" + group
    bpy.context.view_layer.update()
    scene.view_layers[0].update()
    pts = [o.matrix_world @ Vector(v) for o in objs for v in o.bound_box]
    mid = (Vector(map(min, zip(*pts))) + Vector(map(max, zip(*pts)))) / 2
    d = Vector(direction).normalized()
    cam.location = mid + d * 6; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "ORTHO"; cam.data.ortho_scale = width; cam.data.clip_end = 50
    scene.render.resolution_x, scene.render.resolution_y = size; scene.render.resolution_percentage = 100
    scene.render.filepath = path
    # with scene= alone, a scene that no window shows is rendered in its old state
    with bpy.context.temp_override(scene=scene, view_layer=scene.view_layers[0]): bpy.ops.render.render(write_still=True)
for s in SHOTS: shoot(*s)
for c in scene.collection.children: c.hide_render = False
result = {"shots": len(SHOTS)}
