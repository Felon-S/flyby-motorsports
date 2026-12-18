"""Flyby Motorsports — TRELLIS.2 vehicle GLB processing pipeline (Blender 4.5 headless).

Takes a single-mesh TRELLIS.2 output GLB (normalized ~1 unit, raw front = +Z glTF,
single fused body+wheels surface, 2048² WebP PBR textures) and produces a game-ready
multi-part GLB:

    Body, Wheel0 (front-left), Wheel1 (front-right),
          Wheel2 (rear-left),  Wheel3 (rear-right)

* Coordinate system (Blender world = Z-up; exported glTF Y-up):
    +X = vehicle right, +Y (Blender) = forward -> glTF -Z forward, +Z (Blender) up -> glTF +Y up.
* Real-world scale: overall length `--length` metres (default 4.65), ground plane at 0.
* Wheels are cut out of the fused surface as cylinders around detected hubs, recentred
  on their hub and exported as separate nodes so the game's wheel rigs can spin/steer them.
* Body + wheels are decimated (Blender Decimate / Collapse, UV preserving) to a mobile
  triangle budget; base colour / metallic-roughness textures and UVs are kept.

Run:
  blender -b --factory-startup -P tools/trellis/process_vehicle.py -- \
      --input raw.glb --out-dir assets/models/trellis/<id> --id <id> \
      --length 4.65 --body-tris 60000 --wheel-tris 4000

Optional:
  --wheel-spec spec.json   explicit wheel params (auto-detected otherwise)
  --wheel-mode auto|none   "none" keeps the fused mesh as Body only (no wheel rigs)
  --texture-format AUTO|WEBP|PNG  export image format for Blender glTF exporter
  --clean                 also remove intermediate .blend/debug files
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys
import time

import bpy
import numpy as np
from mathutils import Vector


def log(*a):
    print("[trellis]", *a, flush=True)


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--id", required=True)
    ap.add_argument("--length", type=float, default=4.65)
    ap.add_argument("--body-tris", type=int, default=60000)
    ap.add_argument("--wheel-tris", type=int, default=4000)
    ap.add_argument("--wheel-mode", default="auto", choices=["auto", "none"])
    ap.add_argument("--wheel-spec", default="")
    ap.add_argument("--raw-front", default="+Z", choices=["+Z", "-Z"],
                    help="which glTF axis the raw TRELLIS mesh faces. +Z (default, like APEX/Vortex/Aurora) is yawed 180 deg; -Z (e.g. FLYBY LMH v2) is already in game orientation and is used as-is")
    ap.add_argument("--min-wheel-radius", type=float, default=0.32)
    ap.add_argument("--max-wheel-radius", type=float, default=0.56)
    ap.add_argument("--cut-radius-scale", type=float, default=1.062,
                    help="wheel cut cylinder radius = detected sidewall radius * this (larger = removes the whole tread, smaller = leaves ring fragments on the body)")
    ap.add_argument("--assign-mode", default="centroid", choices=["centroid", "any"],
                    help="centroid: faces whose centroid is inside the wheel cylinder; any: faces touching the cylinder (cleaner hole boundary)")
    ap.add_argument("--trim-wheel-boundary", dest="trim_wheel", action="store_true", default=True,
                    help="return fender-lip triangles that cross the cut cylinder back to the body so wheels only contain tyre/rim geometry")
    ap.add_argument("--no-trim-wheel-boundary", dest="trim_wheel", action="store_false")
    ap.add_argument("--texture-format", default="AUTO")
    ap.add_argument("--image-quality", type=int, default=88)
    ap.add_argument("--no-export", action="store_true")
    ap.add_argument("--save-blend", action="store_true")
    return ap.parse_args(argv)


def look_at_rotation(obj, target):
    d = target - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def main():
    args = parse_args()
    t_start = time.time()
    inp = os.path.abspath(args.input)
    out_dir = os.path.abspath(args.out_dir)
    os.makedirs(out_dir, exist_ok=True)
    out_glb = os.path.join(out_dir, f"{args.id}.glb")
    log("id", args.id, "input", inp, "out", out_glb)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=inp)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if len(meshes) != 1:
        raise RuntimeError(f"expected single fused mesh, found {len(meshes)} meshes")
    obj0 = meshes[0]
    me0 = obj0.data
    # Work in Blender world coordinates.
    mw = np.array(obj0.matrix_world, dtype=np.float64)
    nv0 = len(me0.vertices)
    co = np.empty(nv0 * 3, dtype=np.float32)
    me0.vertices.foreach_get("co", co)
    co = co.reshape(nv0, 3).astype(np.float64)
    co = co @ mw[:3, :3].T + mw[:3, 3]

    npolys = len(me0.polygons)
    loop_total = np.empty(npolys, dtype=np.int32)
    me0.polygons.foreach_get("loop_total", loop_total)
    if not np.all(loop_total == 3):
        raise RuntimeError("non-triangle polygons present; expected triangulated glTF")
    loops_v = np.empty(len(me0.loops), dtype=np.int32)
    me0.loops.foreach_get("vertex_index", loops_v)
    faces = loops_v.reshape(npolys, 3).astype(np.int64)
    uv_layer = me0.uv_layers.active
    uv_flat = np.empty(len(me0.loops) * 2, dtype=np.float32)
    uv_layer.data.foreach_get("uv", uv_flat)
    uv = uv_flat.reshape(npolys, 3, 2)
    material = me0.materials[0] if len(me0.materials) else None
    log("raw verts", nv0, "tris", npolys, "material", material.name if material else None)

    # --- 1) orientation ---
    # Default raw front = +Z glTF, which is -Y in Blender world. We want front = +Y
    # Blender (= -Z glTF), so rotate 180 deg about Z: (x, y) -> (-x, -y).
    # Some TRELLIS outputs (e.g. FLYBY LMH v2) are already facing -Z glTF (= +Y Blender):
    # --raw-front -Z keeps them as-is.
    if args.raw_front == "+Z":
        co[:, 0] *= -1.0
        co[:, 1] *= -1.0
    # --- 2) real-world scale, centring, ground at z=0 ---
    mn = co.min(axis=0)
    mx = co.max(axis=0)
    raw_size = mx - mn
    scale = args.length / float(raw_size[1])
    # centre x/y on the bounding box, put lowest point on z=0 (scale first, then shift)
    co = co * scale
    mn = co.min(axis=0)
    mx = co.max(axis=0)
    shift = np.array([-(mn[0] + mx[0]) * 0.5, -(mn[1] + mx[1]) * 0.5, -mn[2]])
    co += shift
    mn = co.min(axis=0)
    mx = co.max(axis=0)
    size = mx - mn
    log("scale", round(scale, 5), "final size (L,W,H) m:", round(size[1], 3), round(size[0], 3), round(size[2], 3))

    # --- 3) detect wheel hubs (final Blender coords) ---
    wheels = []  # each: dict(index,name,hub:[x,y,z],radius,cut_radius,cut_x_inner,width,side,axle)
    if args.wheel_mode == "auto":
        if args.wheel_spec:
            spec = json.load(open(args.wheel_spec, encoding="utf-8-sig"))
            wheels = spec["wheels"]
            log("loaded wheel spec", args.wheel_spec)
        else:
            # Generic detection from the outermost sidewall sliver.
            # 1) The widest points in the lower 47% of the car are the outer faces of
            #    the tyres (elsewhere: sills stay slightly narrower).
            # 2) That sliver is split along the driving axis (y) into connected clusters;
            #    each axle gives a large circular cluster (the wheel) plus possibly a small
            #    fender bulge cluster which is discarded.
            bottom_zone = co[:, 2] < size[2] * 0.47
            bottom_max_x = float(np.abs(co[bottom_zone, 0]).max())
            max_abs_x = float(np.abs(co[:, 0]).max())
            thr = bottom_max_x * 0.96
            log("wheel detect: max|x|", round(max_abs_x, 3), "bottom max|x|", round(bottom_max_x, 3), "outer thr", round(float(thr), 3))
            detected = {}
            for side, xsign in (("L", -1.0), ("R", 1.0)):
                sel = (np.sign(co[:, 0]) == xsign) & (np.abs(co[:, 0]) >= thr)
                pts = co[sel]
                order_y = np.argsort(pts[:, 1])
                py = pts[order_y, 1]
                cuts = np.flatnonzero(np.diff(py) > 0.06 * size[1])
                starts = np.r_[0, cuts + 1]
                ends = np.r_[cuts + 1, len(py)]
                clusters = []
                for a, b in zip(starts, ends):
                    q = pts[order_y[a:b]]
                    if len(q) < 40:
                        continue
                    clusters.append(dict(n=int(len(q)), ymin=float(py[a]), ymax=float(py[b - 1]),
                                         zmin=float(q[:, 2].min()), zmax=float(q[:, 2].max()),
                                         xmax=float(np.abs(q[:, 0]).max()), zmid=float(0.5 * (q[:, 2].min() + q[:, 2].max()))))
                if not clusters:
                    continue
                biggest = max(c["n"] for c in clusters)
                for c in clusters:
                    # wheels are the dominant clusters whose centre sits in the lower half
                    if c["n"] < 0.35 * biggest or c["zmid"] > size[2] * 0.62:
                        continue
                    axle = "front" if 0.5 * (c["ymin"] + c["ymax"]) > 0 else "rear"
                    cy = 0.5 * (c["ymin"] + c["ymax"])
                    zlo, zhi = c["zmin"], c["zmax"]
                    cz = 0.5 * (zlo + zhi)
                    r_outer = 0.5 * (zhi - zlo)
                    tire_r = r_outer * 1.012
                    width = 0.84 * tire_r
                    hub_x = xsign * (c["xmax"] - 0.5 * width)
                    cut_r = tire_r * args.cut_radius_scale
                    cut_x_inner = c["xmax"] - 1.22 * width
                    log("detect", axle, side, "n", c["n"], "y", round(cy, 3), "z", round(cz, 3), "r_outer", round(r_outer, 3), "tire_r", round(tire_r, 3), "xmax", round(c["xmax"], 3), "width_est", round(width, 3), "cut_r", round(cut_r, 3))
                    detected[(axle, side)] = dict(cy=cy, cz=cz, r_outer=r_outer, tire_r=tire_r, x_outer=c["xmax"], width=width, hub_x=hub_x, cut_r=cut_r, cut_x_inner=cut_x_inner, n=c["n"])
            for key in (("front", "L"), ("front", "R"), ("rear", "L"), ("rear", "R")):
                if key not in detected:
                    raise RuntimeError(f"could not detect wheel {key}; supply --wheel-spec")
            order = [("front", "L", 0, "Wheel0"), ("front", "R", 1, "Wheel1"), ("rear", "L", 2, "Wheel2"), ("rear", "R", 3, "Wheel3")]
            for axle, side, idx, name in order:
                d = detected[(axle, side)]
                if not (args.min_wheel_radius <= d["cut_r"] <= args.max_wheel_radius):
                    raise RuntimeError(f"detected wheel radius {d['cut_r']:.3f} outside [{args.min_wheel_radius}, {args.max_wheel_radius}] for {axle} {side}")
                # make radii symmetric per axle (left/right mean) so both wheels share size
                wheels.append(dict(index=idx, name=name, axle=axle, side=side,
                                   hub=[d["hub_x"], d["cy"], d["cz"]], radius=d["tire_r"],
                                   cut_radius=d["cut_r"], cut_x_inner=d["cut_x_inner"], width=d["width"],
                                   x_outer_max=d["x_outer"]))
            # symmetrise hub y/z/radius across sides per axle
            for axle in ("front", "rear"):
                ws = [w for w in wheels if w["axle"] == axle]
                if len(ws) == 2:
                    cy = 0.5 * (ws[0]["hub"][1] + ws[1]["hub"][1])
                    rr = 0.5 * (ws[0]["radius"] + ws[1]["radius"])
                    cr = 0.5 * (ws[0]["cut_radius"] + ws[1]["cut_radius"])
                    xi = 0.5 * (ws[0]["cut_x_inner"] + ws[1]["cut_x_inner"])
                    hx_abs = 0.5 * (abs(ws[0]["hub"][0]) + abs(ws[1]["hub"][0]))
                    for w in ws:
                        w["hub"][1] = cy
                        w["radius"] = rr
                        w["cut_radius"] = cr
                        w["cut_x_inner"] = xi
                        w["hub"][0] = hx_abs if w["hub"][0] > 0 else -hx_abs
            for w in wheels:
                log("wheel", w["index"], w["name"], "hub", [round(float(v), 4) for v in w["hub"]], "radius", round(w["radius"], 4), "cut_r", round(w["cut_radius"], 4), "x_inner", round(w["cut_x_inner"], 4))

    # --- 4) assign faces to body / wheels ---
    cent = co[faces].mean(axis=1)  # (F,3)
    part_of_face = np.zeros(npolys, dtype=np.int8)  # 0 = body, 1..4 = wheel index+1
    if wheels and args.wheel_mode == "auto":
        for w in wheels:
            hx, hy, hz = w["hub"]
            side_sign = -1.0 if hx < 0 else 1.0
            rad = np.sqrt((cent[:, 1] - hy) ** 2 + (cent[:, 2] - hz) ** 2)
            sel = (np.sign(cent[:, 0]) == side_sign) & (np.abs(cent[:, 0]) > w["cut_x_inner"]) & (rad < w["cut_radius"])
            if args.assign_mode == "any":
                vrad = np.sqrt((co[:, 1] - hy) ** 2 + (co[:, 2] - hz) ** 2)
                v_inside = (side_sign * co[:, 0] > w["cut_x_inner"]) & (vrad < w["cut_radius"])
                sel = sel | (v_inside[faces].any(axis=1) & (np.sign(cent[:, 0]) == side_sign))
            part_of_face[sel] = w["index"] + 1
            # remove overlap from other wheels (should not happen)
    counts = {k: int((part_of_face == k).sum()) for k in range(len(wheels) + 1)}
    log("face assignment body/wheels:", counts)
    if wheels and args.wheel_mode == "auto" and args.trim_wheel:
        # Fender-lip triangles that merely cross the cut cylinder were assigned to the
        # wheel by the centroid test; when the wheel spins/steers they would rotate out
        # of the arch as jagged fragments. Return any wheel face with a vertex outside
        # the cut radius (or outside the measured wheel outer face) to the body.
        returned = 0
        for w in wheels:
            k = w["index"] + 1
            hx, hy, hz = w["hub"]
            side_sign = -1.0 if hx < 0 else 1.0
            fids = np.flatnonzero(part_of_face == k)
            if len(fids) == 0:
                continue
            fv = faces[fids]
            vrad = np.sqrt((co[:, 1] - hy) ** 2 + (co[:, 2] - hz) ** 2)
            bad_r = (vrad[fv] > w["cut_radius"] * 0.997).any(axis=1)
            bad_x = (side_sign * co[fv, 0] > w.get("x_outer_max", 1e9) * 1.004 + 0.001).any(axis=1)
            bad = bad_r | bad_x
            part_of_face[fids[bad]] = 0
            returned += int(bad.sum())
        log("trim wheel boundary: returned faces to body:", returned, "counts now:", {k: int((part_of_face == k).sum()) for k in range(len(wheels) + 1)})

    # --- 5) create Blender objects with copied UVs & material ---
    scene_col = bpy.context.scene.collection
    created = []

    def make_part(name, face_ids, recenter, location=(0.0, 0.0, 0.0)):
        fv = faces[face_ids]  # (n,3)
        used, inv = np.unique(fv.reshape(-1), return_inverse=True)
        fnew = inv.reshape(-1, 3).astype(np.int32)
        vpos = co[used].astype(np.float32)
        if recenter is not None:
            vpos = vpos - np.asarray(recenter, dtype=np.float32)
        me = bpy.data.meshes.new(name)
        me.vertices.add(len(vpos))
        me.vertices.foreach_set("co", vpos.reshape(-1))
        me.loops.add(len(fnew) * 3)
        me.loops.foreach_set("vertex_index", fnew.reshape(-1))
        me.polygons.add(len(fnew))
        loop_start = np.arange(len(fnew), dtype=np.int32) * 3
        me.polygons.foreach_set("loop_start", loop_start)
        me.polygons.foreach_set("loop_total", np.full(len(fnew), 3, dtype=np.int32))
        me.update(calc_edges=True)
        uv_layer_new = me.uv_layers.new(name="UVMap")
        # UVs: faces were selected in ascending order; each face's original corner UVs in loop order
        uv_new = uv[face_ids]  # (n,3,2)
        uv_layer_new.data.foreach_set("uv", uv_new.reshape(-1).astype(np.float32))
        me.update()
        if material is not None:
            me.materials.append(material)
        smooth = np.ones(len(fnew), dtype=bool)
        me.polygons.foreach_set("use_smooth", smooth)
        me.update()
        ob = bpy.data.objects.new(name, me)
        ob.location = Vector(location)
        scene_col.objects.link(ob)
        created.append(ob)
        return ob

    def decimate(ob, target_tris):
        cur = len(ob.data.polygons)
        if target_tris <= 0 or cur <= target_tris:
            log("decimate", ob.name, "skip", cur, "<= target", target_tris)
            return cur
        ratio = float(target_tris) / float(cur)
        mod = ob.modifiers.new(name="Decimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        # keep UV boundaries reasonably intact
        mod.use_symmetry = False
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.scene.objects:
            o.select_set(False)
        ob.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        new_count = len(ob.data.polygons)
        log("decimate", ob.name, cur, "->", new_count, "target", target_tris, "ratio", round(ratio, 4))
        return new_count

    body_faces = np.flatnonzero(part_of_face == 0)
    body = make_part("Body", body_faces, None, location=(0, 0, 0))
    nd = decimate(body, args.body_tris)

    # remove the original imported object from the scene so it is not exported
    obj0.hide_set(True)
    obj0.hide_render = True
    bpy.data.objects.remove(obj0, do_unlink=True)

    tri_report = {"Body": len(body.data.polygons)}
    if wheels and args.wheel_mode == "auto":
        for w in wheels:
            idx = w["index"]
            fids = np.flatnonzero(part_of_face == idx + 1)
            hub = w["hub"]
            ob = make_part(w["name"], fids, recenter=hub, location=(hub[0], hub[1], hub[2]))
            # make sure mesh object's local transform is just a translation to the hub
            ob.rotation_euler = (0.0, 0.0, 0.0)
            ob.scale = (1.0, 1.0, 1.0)
            # update wheel hub/radius from actual cut mesh (max radial distance in local YZ)
            me = ob.data
            if len(me.vertices):
                vloc = np.empty(len(me.vertices) * 3, dtype=np.float32)
                me.vertices.foreach_get("co", vloc)
                vloc = vloc.reshape(-1, 3)
                rr = np.sqrt(vloc[:, 1] ** 2 + vloc[:, 2] ** 2)
                w["mesh_radius"] = float(np.percentile(rr, 99.9))
                # Vertical / longitudinal radii from the actual extracted mesh:
                # the vertical radius is what puts the tyre on the road (physics radius).
                w["vert_radius"] = float(-vloc[:, 2].min())
                w["long_radius"] = float(max(vloc[:, 1].max(), -vloc[:, 1].min()))
                w["mesh_x_min"] = float(vloc[:, 0].min())
                w["mesh_x_max"] = float(vloc[:, 0].max())
                log("wheel mesh", w["name"], "verts", len(vloc), "max_r", round(float(rr.max()), 4), "p99.9", round(w["mesh_radius"], 4), "vert_r", round(w["vert_radius"], 4), "long_r", round(w["long_radius"], 4), "x range", round(w["mesh_x_min"], 4), round(w["mesh_x_max"], 4))
            decimate(ob, args.wheel_tris)
            tri_report[w["name"]] = len(ob.data.polygons)

    total_tris = sum(tri_report.values())
    log("final triangles", tri_report, "total", total_tris)
    t_mesh = time.time()

    # --- 6) export GLB ---
    if not args.no_export:
        for o in bpy.context.scene.objects:
            o.select_set(False)
        for ob in created:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = created[0]
        bpy.ops.export_scene.gltf(
            filepath=out_glb,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=False,
            export_texcoords=True,
            export_normals=True,
            export_tangents=False,
            export_materials="EXPORT",
            export_image_format=args.texture_format,
            export_image_quality=args.image_quality,
            export_animations=False,
            export_skins=False,
            export_morph=False,
            export_cameras=False,
            export_lights=False,
            export_extras=False,
        )
        log("exported", out_glb, os.path.getsize(out_glb), "bytes")

    # --- 7) metadata ---
    def rnd(v, n=4):
        return [round(float(x), n) for x in v]

    meta = {
        "id": args.id,
        "source_glb": os.path.basename(inp),
        "pipeline": "tools/trellis/process_vehicle.py (Blender 4.5.17 headless)",
        "coordinate_system": {"up": "+Y", "forward": "-Z", "right": "+X", "units": "metres", "ground_y": 0.0},
        "model": {
            "length_m": round(float(size[1]), 4),
            "width_m": round(float(size[0]), 4),
            "height_m": round(float(size[2]), 4),
            "raw_length": round(float(raw_size[1]), 5),
            "scale": round(float(scale), 5),
        },
        "source_triangles": int(npolys),
        "source_vertices": int(nv0),
        "final_triangles": tri_report,
        "final_total_triangles": int(total_tris),
        "budget": {"body_tris": args.body_tris, "wheel_tris": args.wheel_tris},
        "wheels": [],
        "export": {"texture_format": args.texture_format, "image_quality": args.image_quality,
                   "glb_bytes": os.path.getsize(out_glb) if os.path.exists(out_glb) else 0},
        "timing_s": {"total": round(time.time() - t_start, 2)},
    }
    if wheels and args.wheel_mode == "auto":
        wb = [w["hub"][1] for w in wheels]
        wt = [abs(w["hub"][0]) for w in wheels]
        wf = [w for w in wheels if w["axle"] == "front"]
        wr = [w for w in wheels if w["axle"] == "rear"]
        meta["chassis"] = {
            "wheelbase_m": round(float(abs(np.mean(wb[:2]) - np.mean(wb[2:]))), 4),
            "track_width_m": round(float(np.mean([w["hub"][0] for w in wheels if w["side"] == "R"]) - np.mean([w["hub"][0] for w in wheels if w["side"] == "L"])), 4),
            "front_radius_m": round(float(np.mean([w.get("vert_radius", w["mesh_radius"]) for w in wf])), 4),
            "rear_radius_m": round(float(np.mean([w.get("vert_radius", w["mesh_radius"]) for w in wr])), 4),
            "front_mesh_radius_m": round(float(np.mean([w.get("mesh_radius", w["radius"]) for w in wf])), 4),
            "rear_mesh_radius_m": round(float(np.mean([w.get("mesh_radius", w["radius"]) for w in wr])), 4),
            "front_hub_height_m": round(float(np.mean([w["hub"][2] for w in wf])), 4),
            "rear_hub_height_m": round(float(np.mean([w["hub"][2] for w in wr])), 4),
        }
        for w in wheels:
            meta["wheels"].append({
                "index": w["index"], "name": w["name"], "axle": w["axle"], "side": w["side"],
                "hub_gltf": rnd([w["hub"][0], w["hub"][2], -w["hub"][1]]),  # Blender -> glTF (x, z, -y)
                "hub_blender": rnd(w["hub"]),
                "radius_m": round(float(w["mesh_radius"] if "mesh_radius" in w else w["radius"]), 4),
                "vertical_radius_m": round(float(w.get("vert_radius", w["radius"])), 4),
                "longitudinal_radius_m": round(float(w.get("long_radius", w["radius"])), 4),
                "cut_radius_m": round(float(w["cut_radius"]), 4),
                "width_m": round(float(w["mesh_x_max"] - w["mesh_x_min"]) if "mesh_x_max" in w else float(w["width"]), 4),
                "triangles": tri_report.get(w["name"], 0),
            })
    with open(os.path.join(out_dir, f"{args.id}.meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2, ensure_ascii=False)

    # --- 8) optional quick beauty render (Blender Cycles CPU) ---
    if args.save_blend:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, f"{args.id}.blend"))
    log("DONE", json.dumps({"tris": total_tris, "meta": meta.get("chassis", {})}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    try:
        rc = main()
    except Exception as e:
        import traceback
        traceback.print_exc()
        print("[trellis] FAILED", type(e).__name__, e, flush=True)
        rc = 1
    sys.exit(rc)
