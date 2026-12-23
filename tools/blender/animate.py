# Puts the mod's animations (JSON from tools/preview.mjs) on the models of the "DCT War" scene as keyframes, 30 per
# second: every weapon draws, fires and reloads, with a marker at each start. DATA: path of the JSON, set by the caller.
import bpy, json, math
from mathutils import Matrix, Vector
S = 0.01
scene = bpy.data.scenes["DCT War"]
data = json.load(open(DATA))
def matrix(x, y, z, pitch, yaw, roll):       # Unreal's rotator, mirrored into Blender's axes
    p, w, r = (math.radians(v) for v in (pitch, yaw, roll))
    sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(w), math.cos(w), math.sin(r), math.cos(r)
    X, Y, Z = (cp * cy, cp * sy, sp), (sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp), (-(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp)
    m = Matrix((X, Y, Z)).transposed().to_4x4()
    d = Matrix.Diagonal((1, -1, 1, 1))
    return Matrix.Translation((x * S, -y * S, z * S)) @ d @ m @ d
scene.render.fps = 30
scene.timeline_markers.clear()
starts, end = {}, 1
for id, w in data.items():
    objs = {o.name.split(".")[1]: o for o in bpy.data.collections["dctwar_" + id].objects if o.type == "MESH"}
    for o in objs.values():
        o.animation_data_clear(); o.rotation_mode = "QUATERNION"
    frame = 1
    for clip, frames in w["clips"].items():
        starts[f"{id}.{clip}"] = (frame, len(frames))
        for f in frames:
            body = matrix(*f["body"][:6])
            for part, o in objs.items():
                v = f[part]
                if part.endswith("_arm"):    # hangs on the eye, not on the weapon; v[7]: how much longer
                    o.matrix_basis = matrix(*v[:6]) @ Matrix.Diagonal((v[7], 1, 1, 1))
                else:
                    o.matrix_basis = body if part == "body" else body @ matrix(*v[:6])
                o.hide_render = o.hide_viewport = v[6] == 1
                for path in ("location", "rotation_quaternion", "scale", "hide_render", "hide_viewport"): o.keyframe_insert(path, frame=frame)
            frame += 1
        frame += 10
    end = max(end, frame)
for k, (f, n) in starts.items():
    if k.startswith("rifle"): scene.timeline_markers.new(k.split(".")[1], frame=f)
scene.frame_start, scene.frame_end = 1, end
result = {k: list(v) for k, v in starts.items()}
