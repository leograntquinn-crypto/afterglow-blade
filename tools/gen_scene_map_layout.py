#!/usr/bin/env python3
"""Scene-map redesign (2026-12-22): author data/field_v5_layout.json.

Quinn judged the wired-in snowfield ugly and the map not made. Diagnosis of
the old layout: spawn(0,100) -> mob1(-52,48) -> mob2(50,30) -> boss(0,-84)
zigzags across the whole 220m core (legs 73/104/124m), which is why the
demo clear time ballooned to 96.35s. This layout redraws stage 1 as one
readable S-route heading north:

  spawn terrace (entrance torii + campfire)
    -> mob1 snowfield camp (west)
    -> frozen-creek causeway crossing (ice shards, fog)
    -> mob2 creek camp (north bank)
    -> shrine altar terrace (campfire + lantern, rest landmark)
    -> boss-gate torii + lantern
    -> boss altar field (rimmed arena, far snow peaks behind)

Legs shrink to ~48/62/69m straight-line; aggro range 26m (play3d) means
each wave wakes while the player is still on the approach, so effective
dead travel per leg is roughly leg-26m at 4.2m/s run speed.

Prop categories/counts are unchanged (93 instances, occluder group 46) so
existing probes stay meaningful; every position is re-authored against the
new route. Categories that only exist as Tripo masters so far (altar /
dry grass / snow peak, export on hold by Quinn's order) are recorded under
"tripo_pending" with their intended positions and are NOT placed.

Placement rules enforced here (asserted, deterministic seed):
  - scatter props stay >= 3.2m from the path polyline (torii gates sit ON
    the path by design; campfires/lanterns >= 2.2m),
  - no prop inside a wave zone's spawn ring (radius*0.55 capped 9m, +2m),
  - ice shards hug the creek banks, dead trees mostly on the flanks/edges
    (spec C5: core <= 8), stone groups mark zone edges and route bends.
"""
import json
import math
import os
import random

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED = 20261222

ZONES = [
    {"center": [0, 84], "id": "spawn", "kind": "spawn", "radius": 10},
    {"center": [-27, 40], "id": "mob1", "kind": "mob", "radius": 14},
    {"center": [21, 0], "id": "mob2", "kind": "mob", "radius": 13},
    {"center": [-45, -16], "id": "mob3", "kind": "mob", "radius": 14},
    {"center": [38, -38], "id": "elite", "kind": "elite", "radius": 15},
    {"center": [-15, -32], "id": "shrine", "kind": "platform", "radius": 15},
    {"center": [2, -66], "id": "boss", "kind": "boss", "radius": 21},
]

# Main route: spawn -> mob1 -> creek causeway -> mob2 -> shrine -> gate -> boss.
PATH = [[0, 84], [-7, 66], [-27, 40], [-15, 23], [0, 12], [21, 0],
        [7, -17], [-15, -32], [-5, -48], [2, -66]]
PATH_WIDTH_M = 4.0

# Frozen creek crossing the route between mob1 and mob2; causeway at ~(0,14).
CREEK = [[-192, 36], [-125, 27], [-72, 31], [-32, 21], [0, 15],
         [46, 19], [96, 12], [150, 18], [192, 12]]
CREEK_WIDTH_M = 7.0
CREEK_DEPTH_M = 1.5


def dist_seg(px, pz, a, b):
    vx, vz = b[0] - a[0], b[1] - a[1]
    l2 = vx * vx + vz * vz
    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((px - a[0]) * vx + (pz - a[1]) * vz) / l2))
    return math.hypot(px - (a[0] + vx * t), pz - (a[1] + vz * t))


def dist_poly(px, pz, poly):
    return min(dist_seg(px, pz, poly[i], poly[i + 1]) for i in range(len(poly) - 1))


def path_len(poly):
    return sum(math.hypot(poly[i + 1][0] - poly[i][0], poly[i + 1][1] - poly[i][1])
               for i in range(len(poly) - 1))


def clear_of_spawn_rings(x, z, margin=2.0):
    for zn in ZONES:
        if zn["kind"] in ("mob", "boss", "elite"):
            ring = min(zn["radius"] * 0.55, 9.0) + margin
            if math.hypot(x - zn["center"][0], z - zn["center"][1]) < ring:
                return False
    return True


def scatter(rng, count, gen, min_path=3.2, min_gap=4.0, placed=None):
    placed = placed if placed is not None else []
    out = []
    tries = 0
    while len(out) < count and tries < count * 400:
        tries += 1
        x, z = gen(rng)
        if dist_poly(x, z, PATH) < min_path:
            continue
        if not clear_of_spawn_rings(x, z):
            continue
        if any(math.hypot(x - px, z - pz) < min_gap for px, pz in placed + out):
            continue
        out.append((round(x, 1), round(z, 1)))
    assert len(out) == count, f"scatter placed {len(out)}/{count}"
    return out


def main():
    rng = random.Random(SEED)

    # --- hand-authored landmarks (route furniture) ---
    # Torii gates ON the path: entrance gate + boss gate. Yaw faces the
    # approaching player (gate plane perpendicular to local path direction).
    def gate_yaw(at, toward):
        dx, dz = toward[0] - at[0], toward[1] - at[1]
        return round(math.degrees(math.atan2(dx, dz)), 1)

    torii = [
        {"pos": [-4, 74], "sink_m": 0.0, "yaw_deg": gate_yaw([-4, 74], [-27, 40])},
        {"pos": [-3, -50], "sink_m": 0.0, "yaw_deg": gate_yaw([-3, -50], [2, -66])},
    ]
    torii_broken = [
        {"pos": [-40, 60], "sink_m": 0.45, "yaw_deg": 40.0},
        {"pos": [36, 28], "sink_m": 0.35, "yaw_deg": 190.0},
        {"pos": [-32, -46], "sink_m": 0.55, "yaw_deg": 85.0},
        {"pos": [54, -60], "sink_m": 0.4, "yaw_deg": 260.0},
    ]
    campfires = [{"pos": [5, 81]}, {"pos": [-11, -28]}]       # spawn, shrine
    stone_lanterns = [{"pos": [3, -46]}, {"pos": [-20, -36]}]  # boss gate, shrine

    # Stone groups: zone-edge dividers + route-bend markers (14).
    stone_pts = [
        (-38, 47), (-16, 31),          # mob1 west/east edge
        (12, 10), (32, 7),             # mob2 creek-bank / east edge
        (-8, -80), (14, -78), (16, -56),  # boss rim
        (-25, -24), (-6, -40),         # shrine edge
        (-54, -8),                     # mob3 edge
        (47, -31),                     # elite edge
        (-22, 58), (14, 18), (2, -29),  # route bends / creek bank / shrine approach
    ]
    stone_groups = [{"pos": list(p), "variant": "abc"[i % 3]}
                    for i, p in enumerate(stone_pts)]

    placed = [tuple(e["pos"]) for e in torii_broken + campfires + stone_lanterns]
    placed += stone_pts

    # Dead trees (24): 6 in the core as route silhouettes, 18 on flanks/edges.
    def core_tree(r):
        # near the route but off it: pick a path point, offset 9-20m sideways
        i = r.randrange(len(PATH) - 1)
        a, b = PATH[i], PATH[i + 1]
        t = r.random()
        x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        ang = r.uniform(0, math.tau)
        d = r.uniform(9, 20)
        return x + math.cos(ang) * d, z + math.sin(ang) * d

    def edge_tree(r):
        side = r.randrange(4)
        along = r.uniform(-125, 125)
        out = r.uniform(92, 140)
        return [(along, out), (along, -out), (out, along), (-out, along)][side]

    trees_core = scatter(rng, 6, core_tree, min_gap=9.0, placed=placed)
    trees_edge = scatter(rng, 18, edge_tree, min_gap=10.0, placed=placed + trees_core)
    dead_trees = [{"pos": list(p)} for p in trees_core + trees_edge]
    placed += trees_core + trees_edge

    # Ice shards (34): creek banks, denser near the causeway and mob2.
    def creek_bank(r):
        i = r.randrange(len(CREEK) - 1)
        a, b = CREEK[i], CREEK[i + 1]
        t = r.random()
        x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        # bias half the shards into the playable core near the crossing
        if r.random() < 0.55:
            x = r.uniform(-55, 65)
            z = 15 + (x * 0.02) + r.choice([-1, 1]) * r.uniform(2.5, 6.5)
            return x, z
        return x + r.uniform(-3, 3), z + r.choice([-1, 1]) * r.uniform(2.5, 6.5)

    ice = scatter(rng, 34, creek_bank, min_path=2.6, min_gap=3.0, placed=[])
    ice_shards = [{"pos": list(p)} for p in ice]

    # Rubble patches (10): rock zones + broken-torii surroundings.
    rubble_pts = [(-44, 54), (40, 24), (-28, -42), (58, -56), (-52, -24),
                  (44, -44), (28, -14), (-22, 12), (66, 44), (-64, 18)]
    rubble_patches = [{"pos": list(p)} for p in rubble_pts]

    # Fog volumes (8): creek line, behind both torii gates, boss rim low spot.
    fog_points = [[-70, 28], [-30, 19], [2, 13], [46, 17], [96, 10],
                  [-8, 80], [-7, -55], [-12, -80]]
    # Crack decals (6): rock-dominant combat ground.
    crack_points = [[-27, 40], [21, 0], [-45, -16], [38, -38], [-15, -32], [2, -66]]

    # Tripo masters generated, export on hold: intended positions only.
    tripo_pending = {
        "note": "Tripo masters exist (altar/dry-grass/snow-peak); Quinn ordered "
                "generate-first, export later. Positions reserved, not placed.",
        "altar": [{"pos": [-15, -34]}, {"pos": [2, -82]}],
        "dry_grass_clusters": [
            {"pos": list(p)} for p in scatter(
                rng, 40,
                lambda r: (r.uniform(30, 100), r.uniform(-70, 70)) if r.random() < 0.6
                else (r.uniform(-70, 70), r.uniform(-60, 75)),
                min_path=2.4, min_gap=3.5, placed=[])],
        "snow_peak": [{"pos": [0, -310]}, {"pos": [-270, -230]}, {"pos": [280, -200]}],
    }

    layout = {
        "comment": "Stage-1 snowfield layout, scene-map redesign 2026-12-22 "
                   "(tools/gen_scene_map_layout.py). World coords in meters, "
                   "x east, z south, map 384x384 centered at origin, walkable "
                   "core |x|,|z| <= 110. S-route north: spawn -> mob1 -> creek "
                   "causeway -> mob2 -> shrine -> boss gate -> boss. Consumed "
                   "by tools/gen_field_v5.py (height/splat), scripts/field_v5.gd "
                   "(props/fog/decals), scripts/play3d.gd (zones/warm lights). "
                   "Prop y sampled from heightmap at build time; yaw in degrees.",
        "creek": CREEK,
        "creek_depth_m": CREEK_DEPTH_M,
        "creek_width_m": CREEK_WIDTH_M,
        "path": PATH,
        "path_width_m": PATH_WIDTH_M,
        "props": {
            "campfires": campfires,
            "dead_trees": dead_trees,
            "far_mountains": {"note": "silhouette rings, fog-only (scene side "
                                      "sets unshaded material)",
                              "rings_m": [260, 320, 390]},
            "ice_shards": ice_shards,
            "rubble_patches": rubble_patches,
            "stone_groups": stone_groups,
            "stone_lanterns": stone_lanterns,
            "torii": torii,
            "torii_broken": torii_broken,
        },
        "stage": "field_v5",
        "zones": ZONES,
        "fog_points": fog_points,
        "crack_points": crack_points,
        "tripo_pending": tripo_pending,
    }

    # --- validation / report ---
    by_id = {z["id"]: z["center"] for z in ZONES}
    legs = [("spawn", "mob1"), ("mob1", "mob2"), ("mob2", "boss")]
    print(f"path polyline length {path_len(PATH):.0f} m")
    for a, b in legs:
        d = math.hypot(by_id[a][0] - by_id[b][0], by_id[a][1] - by_id[b][1])
        print(f"leg {a}->{b}: {d:.0f} m straight, ~{d / 4.2:.1f}s at run speed, "
              f"~{max(d - 26, 0) / 4.2:.1f}s dead travel before aggro wake")
    total = sum(len(v) for v in layout["props"].values() if isinstance(v, list)) + 1
    print(f"placed prop instances: {total} (far_mountains counts 1)")
    for name, entries in layout["props"].items():
        if isinstance(entries, list):
            print(f"  {name}: {len(entries)}")
    for name in ("stone_groups", "dead_trees", "rubble_patches"):
        for e in layout["props"][name]:
            d = dist_poly(e["pos"][0], e["pos"][1], PATH)
            assert d >= 3.0, f"{name} {e['pos']} only {d:.1f}m from path"
    print("placement rules OK")

    out = os.path.join(ROOT, "data", "field_v5_layout.json")
    with open(out, "w") as f:
        json.dump(layout, f, indent=1, sort_keys=True)
        f.write("\n")
    print(f"wrote {out} ({os.path.getsize(out)} bytes)")


if __name__ == "__main__":
    main()
