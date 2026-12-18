"""Render a turntable preview of a GLB with Blender in background mode.

Usage:
  blender -b --factory-startup -P kaggle-trellis/tools/render_glb.py -- \
      --glb input.glb --out output.png [--azimuth 35] [--elevation 18] \
      [--res 960x540] [--samples 24] [--all-views]
"""
from __future__ import annotations

import argparse
import math
import os
import sys

import bpy
from mathutils import Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--glb", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--azimuth", type=float, default=35.0)
    ap.add_argument("--elevation", type=float, default=18.0)
    ap.add_argument("--res", default="960x540")
    ap.add_argument("--samples", type=int, default=24)
    ap.add_argument("--all-views", action="store_true")
    ap.add_argument("--engine", default="CYCLES")
    return ap.parse_args(argv)


def scene_bounds(meshes):
    mn = Vector((math.inf, math.inf, math.inf))
    mx = Vector((-math.inf, -math.inf, -math.inf))
    for obj in meshes:
        for corner in obj.bound_box:
            world = obj.matrix_world @ Vector(corner)
            mn.x, mn.y, mn.z = min(mn.x, world.x), min(mn.y, world.y), min(mn.z, world.z)
            mx.x, mx.y, mx.z = max(mx.x, world.x), max(mx.y, world.y), max(mx.z, world.z)
    return mn, mx


def look_at(obj, target: Vector) -> None:
    direction = target - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def main() -> int:
    args = parse_args()
    glb = os.path.abspath(args.glb)
    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    width, height = (int(x) for x in args.res.lower().split("x"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh objects imported from {glb}")
    mn, mx = scene_bounds(meshes)
    center = (mn + mx) * 0.5
    size = mx - mn
    radius = max(size.x, size.y, size.z) * 0.5

    # Neutral bright studio backdrop.
    world = bpy.data.worlds.new("PreviewWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.72, 0.74, 0.78, 1.0)
    bg.inputs["Strength"].default_value = 0.32

    # Seamless floor (no shadow catcher needed).
    bpy.ops.mesh.primitive_plane_add(size=radius * 30, location=(center.x, center.y, mn.z - radius * 0.015))
    floor = bpy.context.active_object
    floor.name = "PreviewFloor"
    mat = bpy.data.materials.new("PreviewFloorMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.58, 0.60, 0.63, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.62
    floor.data.materials.append(mat)

    def area(name, loc, energy, color, size_):
        data = bpy.data.lights.new(name, type="AREA")
        data.energy = energy
        data.color = color
        data.shape = "DISK"
        data.size = size_
        ob = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(ob)
        ob.location = loc
        look_at(ob, center)

    key = radius * 3.4
    area("Key", (center.x - key, center.y - key * 0.75, center.z + key * 1.25), 340 * radius * radius, (1.0, 0.97, 0.93), radius * 1.8)
    area("Fill", (center.x + key * 1.15, center.y - key * 0.25, center.z + key * 0.55), 120 * radius * radius, (0.88, 0.93, 1.0), radius * 2.0)
    area("Rim", (center.x + key * 0.35, center.y + key * 1.1, center.z + key * 1.0), 260 * radius * radius, (1.0, 1.0, 1.0), radius * 1.6)

    cam_data = bpy.data.cameras.new("PreviewCamera")
    cam_data.lens = 58
    cam_data.sensor_width = 36
    cam = bpy.data.objects.new("PreviewCamera", cam_data)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam

    scene = bpy.context.scene
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    if args.engine.upper() == "CYCLES":
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = args.samples
        scene.cycles.use_denoising = True
        try:
            scene.cycles.denoiser = "OPENIMAGEDENOISE"
        except Exception:
            pass
        scene.render.threads_mode = "AUTO"
    else:
        scene.render.engine = "BLENDER_EEVEE_NEXT"

    # Camera distance from bounding sphere and vertical FOV.
    fov = 2 * math.atan(cam_data.sensor_width / (2 * cam_data.lens))
    vfov = 2 * math.atan(math.tan(fov / 2) * height / width)
    dist = radius / math.sin(vfov / 2) * 0.94

    def render_view(azimuth: float, elevation: float, target) -> None:
        az = math.radians(azimuth)
        el = math.radians(elevation)
        offset = Vector(
            (
                math.cos(az) * math.cos(el),
                math.sin(az) * math.cos(el),
                math.sin(el),
            )
        ) * dist
        cam.location = center + offset
        look_at(cam, center)
        scene.render.filepath = target
        bpy.ops.render.render(write_still=True)

    if args.all_views:
        stem, ext = os.path.splitext(out)
        # First view uses requested azimuth; the rest orbit around the model.
        for idx, delta in enumerate((0, 90, 180, 270), start=1):
            render_view(args.azimuth + delta, args.elevation, f"{stem}_{idx}{ext}")
    else:
        render_view(args.azimuth, args.elevation, out)
    print(f"RENDER_OK {out} bounds={tuple(round(v, 4) for v in mn)}..{tuple(round(v, 4) for v in mx)} meshes={len(meshes)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
