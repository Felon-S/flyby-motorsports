"""Quick geometric analysis of a raw TRELLIS.2 vehicle GLB (pure Python, no Blender).

Prints overall size, texture info and the outer-sidewall clusters used by
process_vehicle.py's automatic wheel detection. If auto-detection fails for an
unusual model, use this to pick wheel hubs and write a --wheel-spec JSON:

  [{"index":0,"name":"Wheel0","axle":"front","side":"L",
    "hub":[-0.93,1.20,0.458],"radius":0.43,"cut_radius":0.45,"cut_x_inner":0.67,"width":0.36}, ...]

Usage: python tools/trellis/analyze_wheels.py raw.glb [--length 4.65]
"""
import argparse, sys
import numpy as np
import trimesh


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("glb")
    ap.add_argument("--length", type=float, default=4.65)
    ap.add_argument("--gap", type=float, default=0.06)
    a = ap.parse_args()
    s = trimesh.load(a.glb)
    g = list(s.geometry.values())[0]
    v = g.vertices.astype(np.float64)
    print("raw verts", len(v), "tris", len(g.faces), "bounds", g.bounds.round(4).tolist())
    mat = g.visual.material
    for attr in ("baseColorTexture", "metallicRoughnessTexture", "normalTexture"):
        t = getattr(mat, attr, None)
        if t is not None:
            print("texture", attr, getattr(t, "size", None), getattr(t, "mime_type", None))
    # gltf raw -> final Blender world (front +Y, up +Z, metres): (-x, z, y) * scale + shift
    co = np.stack([-v[:, 0], v[:, 2], v[:, 1]], axis=1)
    ptr = np.stack([-v[:, 0], v[:, 2], v[:, 1]], axis=1)
    size0 = ptr.max(axis=0) - ptr.min(axis=0)
    scale = a.length / float(size0[1])
    co = ptr * scale
    mn = co.min(axis=0); mx = co.max(axis=0)
    co += np.array([-(mn[0] + mx[0]) * 0.5, -(mn[1] + mx[1]) * 0.5, -mn[2]])
    mn = co.min(axis=0); mx = co.max(axis=0); size = mx - mn
    print("final size L,W,H:", size.round(3).tolist(), "scale", round(scale, 5))
    bottom = co[:, 2] < size[2] * 0.47
    bmax = float(np.abs(co[bottom, 0]).max())
    print("bottom max|x|:", round(bmax, 3), "overall max|x|:", round(float(np.abs(co[:, 0]).max()), 3))
    for fac in (0.90, 0.93, 0.95, 0.96, 0.97, 0.985):
        thr = bmax * fac
        print(f"--- factor {fac:.3f} thr {thr:.3f}")
        for side, xs in (("L", -1), ("R", 1)):
            pts = co[(np.sign(co[:, 0]) == xs) & (np.abs(co[:, 0]) >= thr)]
            if len(pts) == 0:
                continue
            order = np.argsort(pts[:, 1]); py = pts[order, 1]
            cuts = np.flatnonzero(np.diff(py) > a.gap * size[1])
            starts = np.r_[0, cuts + 1]; ends = np.r_[cuts + 1, len(py)]
            for s0, s1 in zip(starts, ends):
                q = pts[order[s0:s1]]
                if len(q) < 15:
                    continue
                cy = 0.5 * (float(py[s0]) + float(py[s1 - 1]))
                zlo, zhi = float(q[:, 2].min()), float(q[:, 2].max())
                cz = 0.5 * (zlo + zhi)
                r = 0.5 * (zhi - zlo)
                tire_r = r * 1.012
                width = 0.84 * tire_r
                hubx = xs * (float(np.abs(q[:, 0]).max()) - 0.5 * width)
                print(f"  side {side} n={len(q):5d} y_mid={cy:+.3f} z_mid={cz:.3f} z[{zlo:.3f},{zhi:.3f}] r={r:.3f} xmax={np.abs(q[:,0]).max():.3f} -> hub_x~{hubx:+.3f} cut_r~{tire_r*1.062:.3f} x_inner~{np.abs(q[:,0]).max()-1.22*width:.3f}")


if __name__ == "__main__":
    main()
