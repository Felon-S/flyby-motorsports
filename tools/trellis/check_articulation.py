"""Render a processed multi-part vehicle GLB with wheels steered/spun (QA for the rig cut).

Usage (Blender 4.5 headless):
  blender -b --factory-startup -P tools/trellis/check_articulation.py -- \
      --glb assets/models/trellis/apex_v10/apex_v10.glb --out ../../flyby-work/trellis3/inspect/apex_articulation.png \
      [--steer-deg 24] [--spin-deg 57] [--azimuth 35] [--elevation 14] [--res 900x520] [--samples 16]
"""
import argparse, math, os, sys
import bpy
from mathutils import Vector


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--glb", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--steer-deg", type=float, default=24.0)
    ap.add_argument("--spin-deg", type=float, default=57.0)
    ap.add_argument("--azimuth", type=float, default=35.0)
    ap.add_argument("--elevation", type=float, default=14.0)
    ap.add_argument("--res", default="900x520")
    ap.add_argument("--samples", type=int, default=16)
    return ap.parse_args(a)


def look_at(obj, target):
    d = target - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def main():
    a = args()
    w, h = (int(x) for x in a.res.lower().split("x"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.glb))
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    steer = math.radians(a.steer_deg)
    spin = math.radians(a.spin_deg)
    for o in objs:
        if o.name in ("Wheel0", "Wheel1"):
            o.rotation_mode = "XYZ"
            o.rotation_euler = (spin, 0.0, steer)
        elif o.name in ("Wheel2", "Wheel3"):
            o.rotation_mode = "XYZ"
            o.rotation_euler = (spin, 0.0, 0.0)
    mn = Vector((1e9, 1e9, 1e9)); mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c)
            mn.x, mn.y, mn.z = min(mn.x, p.x), min(mn.y, p.y), min(mn.z, p.z)
            mx.x, mx.y, mx.z = max(mx.x, p.x), max(mx.y, p.y), max(mx.z, p.z)
    center = (mn + mx) * 0.5
    size = mx - mn
    radius = max(size.x, size.y, size.z) * 0.5
    world = bpy.data.worlds.new("W"); bpy.context.scene.world = world; world.use_nodes = True
    bg = world.node_tree.nodes.get("Background"); bg.inputs["Color"].default_value = (0.72, 0.74, 0.78, 1.0); bg.inputs["Strength"].default_value = 0.4
    bpy.ops.mesh.primitive_plane_add(size=radius * 30, location=(center.x, center.y, mn.z - radius * 0.01))
    floor = bpy.context.active_object
    mat = bpy.data.materials.new("Floor"); mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF"); bsdf.inputs["Base Color"].default_value = (0.6, 0.62, 0.65, 1.0); bsdf.inputs["Roughness"].default_value = 0.6
    floor.data.materials.append(mat)

    def light(name, loc, energy, color, size_):
        d = bpy.data.lights.new(name, type="AREA"); d.energy = energy; d.color = color; d.shape = "DISK"; d.size = size_
        ob = bpy.data.objects.new(name, d); bpy.context.collection.objects.link(ob); ob.location = loc; look_at(ob, center)
    k = radius * 3.4
    light("Key", (center.x - k, center.y + k * 0.4, center.z + k * 1.25), 360 * radius * radius, (1.0, 0.97, 0.93), radius * 1.8)
    light("Fill", (center.x + k * 1.15, center.y + k * 0.5, center.z + k * 0.6), 140 * radius * radius, (0.88, 0.93, 1.0), radius * 2.0)
    light("Rim", (center.x + k * 0.35, center.y - k * 1.1, center.z + k * 1.0), 260 * radius * radius, (1.0, 1.0, 1.0), radius * 1.6)
    cd = bpy.data.cameras.new("Cam"); cd.lens = 58; cd.sensor_width = 36
    cam = bpy.data.objects.new("Cam", cd); bpy.context.collection.objects.link(cam); bpy.context.scene.camera = cam
    sc = bpy.context.scene
    sc.render.resolution_x = w; sc.render.resolution_y = h; sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"; sc.render.film_transparent = False
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = a.samples; sc.cycles.use_denoising = True
    try:
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        pass
    fov = 2 * math.atan(cd.sensor_width / (2 * cd.lens))
    vfov = 2 * math.atan(math.tan(fov / 2) * h / w)
    dist = radius / math.sin(vfov / 2) * 0.92
    az = math.radians(a.azimuth); el = math.radians(a.elevation)
    cam.location = center + Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))) * dist
    look_at(cam, center)
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    sc.render.filepath = os.path.abspath(a.out)
    bpy.ops.render.render(write_still=True)
    print("ARTICULATION_OK", a.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
