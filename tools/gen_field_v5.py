#!/usr/bin/env python3
"""Field v5 (stage-1 snowfield) source-asset authoring tool.

Generates, deterministically (fixed seed):
  - data/field_v5_height.exr : 1537x1537 float32 R channel.
      Decoded by scripts/field_v5.gd as world_h = value * 40.0 - 4.0 (meters).
  - data/splat_v5.png        : 1024x1024 RGBA control map for
      shaders/terrain_v5.gdshader. Channel semantics follow the shader:
      R = snow bias multiplier, G = cracked rock, B = frozen dirt (also the
      shader's wetness source), A = dry grass.

Layout (zones / main path / frozen creek) is read from data/field_v5_layout.json.
Terrain recipe follows docs/GUIZANG_ABSORPTION_SPEC.md part C1:
  walkable core 220x220m with relief <= 6m; combat zones flattened by a
  smooth-min union of circles (k = 3m) with 0.8m noise edges (in-zone relief
  <= 0.8m, slope <= 12 deg); outer foothill ring rises to 18-35m; a trampled
  main path (snow mask pressed to 0.2) links spawn -> 3 mob zones -> elite
  -> shrine -> boss; a shallow frozen creek crosses the southern third.

Requires: numpy, pillow, OpenEXR (pip). Run from the repo root:
  python3 tools/gen_field_v5.py
Outputs are committed once; do not regenerate casually (heights are baked).
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

SEED = 20261112
MAP_M = 384.0
HEIGHT_PX = 1537
SPLAT_PX = 1024
HEIGHT_SCALE = 40.0   # must match scripts/field_v5.gd
HEIGHT_OFFSET = -4.0  # must match scripts/field_v5.gd

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


# ---------------------------------------------------------------- noise utils
def _lattice(ix, iz, seed):
    n = (ix.astype(np.int64) * 374761393 + iz.astype(np.int64) * 668265263
         + np.int64(seed) * 974634211) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return (n & 0xFFFFFFFF) / 4294967295.0


def vnoise(x, z, freq, seed):
    """Tileable-free value noise in [0,1]; x,z in meters."""
    px, pz = x * freq, z * freq
    ix, iz = np.floor(px).astype(np.int64), np.floor(pz).astype(np.int64)
    fx, fz = px - ix, pz - iz
    ux, uz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
    a = _lattice(ix, iz, seed)
    b = _lattice(ix + 1, iz, seed)
    c = _lattice(ix, iz + 1, seed)
    d = _lattice(ix + 1, iz + 1, seed)
    return (a * (1 - ux) + b * ux) * (1 - uz) + (c * (1 - ux) + d * ux) * uz


def fbm(x, z, freq, octaves, seed):
    out = np.zeros_like(x)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += amp * vnoise(x, z, freq * (2 ** o), seed + o * 101)
        tot += amp
        amp *= 0.5
    return out / tot


def sstep(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * h + a * (1 - h) - k * h * (1 - h)


def polyline_dist(px, pz, poly):
    d = np.full(px.shape, 1e9)
    for i in range(len(poly) - 1):
        ax, az = poly[i]
        bx, bz = poly[i + 1]
        vx, vz = bx - ax, bz - az
        L2 = vx * vx + vz * vz
        t = np.clip(((px - ax) * vx + (pz - az) * vz) / L2, 0.0, 1.0)
        qx, qz = ax + vx * t, az + vz * t
        d = np.minimum(d, np.hypot(px - qx, pz - qz))
    return d


def polyline_len(poly):
    return sum(math.hypot(poly[i + 1][0] - poly[i][0], poly[i + 1][1] - poly[i][1])
               for i in range(len(poly) - 1))


def blur3x(img, passes=6):
    """Cheap gaussian-ish blur via repeated 3-tap box passes (edge clamped)."""
    out = img
    for _ in range(passes):
        p = np.pad(out, 1, mode="edge")
        out = (p[:-2, 1:-1] + p[1:-1, 1:-1] + p[2:, 1:-1]) / 3.0
        p = np.pad(out, 1, mode="edge")
        out = (p[1:-1, :-2] + p[1:-1, 1:-1] + p[1:-1, 2:]) / 3.0
    return out


# ------------------------------------------------------------------- height
def build_height(layout):
    n = HEIGHT_PX
    step = MAP_M / (n - 1)
    xs = -MAP_M / 2 + np.arange(n) * step
    X, Z = np.meshgrid(xs, xs)  # rows = z, cols = x

    # Base rolling snowfield + gentle east rise (grass slope side).
    H = (fbm(X, Z, 0.012, 4, SEED) - 0.5) * 4.0
    H += (fbm(X, Z, 0.045, 3, SEED + 7) - 0.5) * 0.8
    H += sstep(-110.0, 110.0, X) * 1.8 - 0.9

    # Foothill ring: square distance beyond the walkable core.
    d_sq = np.maximum(np.abs(X), np.abs(Z))
    s = sstep(106.0, 156.0, d_sq)
    ridge = 26.0 + (fbm(X, Z, 0.008, 3, SEED + 31) - 0.5) * 14.0 \
        + (fbm(X, Z, 0.03, 3, SEED + 47) - 0.5) * 10.0 \
        + (fbm(X, Z, 0.06, 2, SEED + 59) - 0.5) * 6.0
    ridge = np.clip(ridge, 18.0, 35.0)
    H = H * (1 - s) + ridge * s

    # Combat-zone flattening: smooth-min union field (k=3m) drives a shared
    # edge; each zone blends toward its own center height + micro relief.
    zones = layout["zones"]
    edge_noise = (fbm(X, Z, 0.06, 3, SEED + 71) - 0.5) * 2.0 * 0.8
    field = None
    for zn in zones:
        cx, cz = zn["center"]
        di = np.hypot(X - cx, Z - cz) - zn["radius"]
        field = di if field is None else smin(field, di, 3.0)
    micro = (fbm(X, Z, 0.22, 2, SEED + 83) - 0.5) * 0.14
    for zn in zones:
        cx, cz = zn["center"]
        di = np.hypot(X - cx, Z - cz) - zn["radius"]
        w = 1.0 - sstep(-1.5, 1.5, di + edge_noise)
        zi = int(round((cz + MAP_M / 2) / step))
        xi = int(round((cx + MAP_M / 2) / step))
        target = H[zi, xi] + micro
        H = H * (1 - w) + target * w

    # Main path: even out (blend toward a heavily smoothed copy of itself).
    d_path = polyline_dist(X, Z, layout["path"])
    Hsmooth = blur3x(H, passes=10)
    w_path = (1.0 - sstep(2.0, 6.0, d_path)) * 0.55
    H = H * (1 - w_path) + Hsmooth * w_path

    # Frozen creek: shallow carve.
    d_creek = polyline_dist(X, Z, layout["creek"])
    carve = layout["creek_depth_m"] * (1.0 - sstep(2.0, 8.5, d_creek))
    H = H - carve
    return H, X, Z, step


def validate_height(H, layout, step):
    n = HEIGHT_PX
    xs = -MAP_M / 2 + np.arange(n) * step
    X, Z = np.meshgrid(xs, xs)
    ok = True

    def check(name, cond, detail):
        nonlocal ok
        print(("  PASS " if cond else "  FAIL ") + name + " : " + detail)
        ok = ok and cond

    core = (np.abs(X) <= 110) & (np.abs(Z) <= 110)
    relief = float(H[core].max() - H[core].min())
    check("core relief <= 6m", relief <= 6.0, f"{relief:.2f} m")
    gy, gx = np.gradient(H, step)
    slope_deg = np.degrees(np.arctan(np.hypot(gx, gy)))
    for zn in layout["zones"]:
        cx, cz = zn["center"]
        m = np.hypot(X - cx, Z - cz) <= zn["radius"] * 0.9
        r = float(H[m].max() - H[m].min())
        sl = float(slope_deg[m].max())
        check(f"zone {zn['id']} relief <= 0.8m", r <= 0.8, f"{r:.2f} m")
        check(f"zone {zn['id']} slope <= 12deg", sl <= 12.0, f"{sl:.1f} deg")
    d_sq = np.maximum(np.abs(X), np.abs(Z))
    ring = d_sq >= 185
    lo, hi = float(H[ring].min()), float(H[ring].max())
    check("foothill ring within 18-35m", lo >= 17.5 and hi <= 35.5,
          f"min {lo:.1f} max {hi:.1f}")
    pl = polyline_len(layout["path"])
    check("main path >= 180m", pl >= 180.0, f"{pl:.0f} m")
    return ok


def write_exr(H, path):
    import OpenEXR
    import Imath
    v = ((H - HEIGHT_OFFSET) / HEIGHT_SCALE).astype(np.float32)
    header = OpenEXR.Header(v.shape[1], v.shape[0])
    header["channels"] = {"R": Imath.Channel(Imath.PixelType(Imath.PixelType.FLOAT))}
    header["compression"] = Imath.Compression(Imath.Compression.ZIP_COMPRESSION)
    out = OpenEXR.OutputFile(path, header)
    out.writePixels({"R": v.tobytes()})
    out.close()
    print(f"wrote {path} ({os.path.getsize(path)} bytes), value range "
          f"{v.min():.3f}..{v.max():.3f}")


# -------------------------------------------------------------------- splat
def build_splat(layout, H):
    n = SPLAT_PX
    step = MAP_M / n
    xs = -MAP_M / 2 + (np.arange(n) + 0.5) * step
    X, Z = np.meshgrid(xs, xs)
    wob = (fbm(X, Z, 0.05, 3, SEED + 113) - 0.5) * 2.0 * 4.0  # +-4m edge wobble

    R = 0.92 + (fbm(X, Z, 0.02, 3, SEED + 131) - 0.5) * 0.16
    G = np.full_like(X, 0.05)
    B = np.full_like(X, 0.08)
    A = np.full_like(X, 0.04)

    # Dry-grass slope sector (east; painted first, rock/path override it).
    d = np.hypot(X - 100, Z - 0) + wob
    w = 1.0 - sstep(78, 100, d)
    A = A * (1 - w) + 0.88 * w
    R = R * (1 - w * 0.8) + 0.35 * (w * 0.8)
    # Grass noise patches elsewhere in the core.
    gp = sstep(0.62, 0.75, fbm(X, Z, 0.02, 3, SEED + 149)) \
        * sstep(120.0, 90.0, np.maximum(np.abs(X), np.abs(Z)))
    A = A * (1 - gp * 0.5) + 0.40 * (gp * 0.5)
    # Rocky ground: stone zone discs (mob3 / elite / shrine aprons, boss ring).
    for cx, cz, r in [(-52, -30, 30), (58, -30, 30), (30, -60, 26), (0, -84, 27)]:
        d = np.hypot(X - cx, Z - cz) + wob
        w = 1.0 - sstep(r - 6, r + 2, d)
        G = G * (1 - w) + 0.90 * w
        R = R * (1 - w * 0.85) + 0.30 * (w * 0.85)
        B = B * (1 - w * 0.5) + 0.25 * (w * 0.5)
    # Frozen creek bed: frozen dirt, wet -> no snow.
    d_creek = polyline_dist(X, Z, layout["creek"]) + wob * 0.5
    w = 1.0 - sstep(3.5, 9.0, d_creek)
    B = B * (1 - w) + 0.95 * w
    R = R * (1 - w) + 0.08 * w
    A = A * (1 - w) + 0.02 * w
    # Main path: trampled snow -> frozen dirt, snow bias pressed to 0.2.
    d_path = polyline_dist(X, Z, layout["path"]) + wob * 0.5
    w = 1.0 - sstep(2.2, 5.5, d_path)
    B = B * (1 - w) + 0.85 * w
    R = R * (1 - w) + 0.20 * w
    G = G * (1 - w * 0.5) + 0.12 * (w * 0.5)
    A = A * (1 - w) + 0.03 * w
    # Slope / altitude rules from the heightfield (resampled to splat grid).
    Hs = np.asarray(Image.fromarray(H.astype(np.float32)).resize((n, n),
                                                                 Image.BILINEAR))
    gy, gx = np.gradient(Hs, MAP_M / n)
    slope_deg = np.degrees(np.arctan(np.hypot(gx, gy)))
    w = sstep(22.0, 32.0, slope_deg)
    G = G * (1 - w * 0.6) + 0.85 * (w * 0.6)
    R = R * (1 - sstep(32.0, 40.0, slope_deg) * 0.6)
    peak = sstep(20.0, 26.0, Hs) * (1.0 - sstep(25.0, 33.0, slope_deg))
    R = R * (1 - peak * 0.5) + 0.97 * (peak * 0.5)
    # Normalize the G/B/A triplet, clamp everything.
    tot = G + B + A
    over = tot > 1.0
    for arr in (G, B, A):
        arr[over] /= tot[over]
    img = np.stack([np.clip(R, 0, 1), np.clip(G, 0, 1),
                    np.clip(B, 0, 1), np.clip(A, 0, 1)], axis=-1)
    # Stats: dominance share of the G/B/A triplet.
    mx = np.maximum(np.maximum(G, B), A)
    for name, arr in [("rock(G)", G), ("dirt(B)", B), ("grass(A)", A)]:
        share = float(((arr == mx) & (arr > 0.5)).mean() * 100)
        print(f"  splat dominant {name}: {share:.1f}% of map")
    print(f"  splat R (snow bias): mean {R.mean():.2f}; on path "
          f"{R[d_path < 2.0].mean():.2f}; in creek {R[d_creek < 3.0].mean():.2f}")
    return (img * 255).astype(np.uint8)


def main():
    layout = json.load(open(os.path.join(ROOT, "data", "field_v5_layout.json")))
    print("== height ==")
    H, X, Z, step = build_height(layout)
    if not validate_height(H, layout, step):
        print("HEIGHT VALIDATION FAILED - not writing outputs")
        sys.exit(1)
    write_exr(H, os.path.join(ROOT, "data", "field_v5_height.exr"))
    print("== splat ==")
    splat = build_splat(layout, H)
    out = os.path.join(ROOT, "data", "splat_v5.png")
    Image.fromarray(splat, "RGBA").save(out)
    print(f"wrote {out} ({os.path.getsize(out)} bytes)")


if __name__ == "__main__":
    main()
