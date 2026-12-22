#!/usr/bin/env python3
"""Render the annotated top-down scene map for Quinn's design review.

Rebuilds height+splat deterministically via tools/gen_field_v5.py functions
(same seed/layout as the shipped EXR/PNG), hillshades the terrain, tints by
splat layer, and overlays route / creek / zones / landmarks with labels.
Output: captures_scene_map/map_topdown.png (1600x1600, north up).
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import gen_field_v5 as gen  # noqa: E402

SIZE = 1600
FONT_PATH = "/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc"

ZONE_LABELS = {
    "spawn": ("出生台地", (255, 220, 150)),
    "mob1": ("雪原营地 mob1", (255, 170, 120)),
    "mob2": ("冻溪营地 mob2", (255, 170, 120)),
    "mob3": ("西侧石地 mob3", (200, 200, 210)),
    "elite": ("精英区 elite", (200, 200, 210)),
    "shrine": ("祭坛台地 shrine", (255, 220, 150)),
    "boss": ("祭坛 Boss 场", (255, 120, 120)),
}


def w2p(x, z):
    """World meters -> map pixels (384m span, north = -z up)."""
    return ((x + 192.0) / 384.0 * SIZE, (z + 192.0) / 384.0 * SIZE)


def main():
    layout = json.load(open(os.path.join(ROOT, "data", "field_v5_layout.json")))
    H, X, Z, step = gen.build_height(layout)
    splat = gen.build_splat(layout, H).astype(np.float32) / 255.0

    # Base: splat-tinted ground colors matching the terrain shader palette.
    n = splat.shape[0]
    snow_c = np.array([0.78, 0.82, 0.92])
    rock_c = np.array([0.34, 0.36, 0.42])
    dirt_c = np.array([0.42, 0.36, 0.28])
    grass_c = np.array([0.48, 0.46, 0.30])
    ice_c = np.array([0.55, 0.68, 0.85])
    R, G, B, A = splat[..., 0], splat[..., 1], splat[..., 2], splat[..., 3]
    wet = np.clip((B - 0.88) / 0.09, 0, 1)
    snow_w = np.clip(R * 1.08, 0, 1) * (1 - wet)
    tot = np.maximum(G + B + A, 0.25)
    base = (rock_c * (G / tot)[..., None] + dirt_c * (B / tot)[..., None]
            + grass_c * (A / tot)[..., None])
    base = base * (1 - snow_w[..., None]) + snow_c * snow_w[..., None]
    base = base * (1 - wet[..., None]) + ice_c * wet[..., None]

    # Hillshade from the heightfield (NW light), resampled to splat grid.
    Hs = np.asarray(Image.fromarray(H.astype(np.float32)).resize((n, n), Image.BILINEAR))
    gy, gx = np.gradient(Hs, 384.0 / n)
    shade = np.clip(0.72 - gx * 1.6 - gy * 1.1, 0.35, 1.25)
    # Altitude lift so foothills read brighter/cooler.
    alt = np.clip(Hs / 30.0, 0, 1)
    img = base * shade[..., None]
    img = img * (1 - alt[..., None] * 0.35) + np.array([0.82, 0.86, 0.95]) * (alt[..., None] * 0.35)
    out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB")
    out = out.resize((SIZE, SIZE), Image.LANCZOS)
    d = ImageDraw.Draw(out, "RGBA")
    font = ImageFont.truetype(FONT_PATH, 30)
    font_small = ImageFont.truetype(FONT_PATH, 23)
    font_title = ImageFont.truetype(FONT_PATH, 44)

    # Walkable core boundary.
    x0, y0 = w2p(-110, -110)
    x1, y1 = w2p(110, 110)
    d.rectangle([x0, y0, x1, y1], outline=(255, 255, 255, 110), width=2)

    # Creek + route.
    d.line([w2p(x, z) for x, z in layout["creek"]], fill=(120, 190, 255, 220), width=9)
    d.line([w2p(x, z) for x, z in layout["path"]], fill=(255, 205, 110, 255), width=7)
    for x, z in layout["path"]:
        px, py = w2p(x, z)
        d.ellipse([px - 5, py - 5, px + 5, py + 5], fill=(255, 230, 170, 255))

    # Zones.
    for zn in layout["zones"]:
        cx, cz = zn["center"]
        px, py = w2p(cx, cz)
        r = zn["radius"] / 384.0 * SIZE
        label, color = ZONE_LABELS[zn["id"]]
        d.ellipse([px - r, py - r, px + r, py + r], outline=color + (255,), width=3)
        d.ellipse([px - 4, py - 4, px + 4, py + 4], fill=color + (255,))
        tw = d.textlength(label, font=font)
        side = {"boss": (0, -r - 48), "mob2": (r + 14, -16), "shrine": (-r - tw - 14, -16),
                "elite": (r + 14, -16), "mob3": (-r - tw - 14, -16)}.get(zn["id"], (0, r + 4))
        lx = px + side[0] - (tw / 2 if side[0] == 0 else 0)
        ly = py + side[1]
        d.rectangle([lx - 6, ly, lx + tw + 6, ly + 40], fill=(10, 12, 24, 190))
        d.text((lx, ly + 4), label, font=font, fill=color + (255,))

    # Landmark props.
    marks = [("torii", "鸟居门", (255, 110, 90)), ("campfires", "篝火", (255, 160, 70)),
             ("stone_lanterns", "石灯笼", (255, 200, 110)),
             ("torii_broken", "残鸟居", (220, 150, 130))]
    for cat, label, color in marks:
        for e in layout["props"][cat]:
            px, py = w2p(*e["pos"])
            d.ellipse([px - 7, py - 7, px + 7, py + 7], fill=color + (255,),
                      outline=(20, 20, 30, 255), width=2)
            d.text((px + 10, py - 12), label, font=font_small, fill=color + (255,))
    for cat, color in [("stone_groups", (190, 195, 210)), ("dead_trees", (120, 105, 90)),
                       ("ice_shards", (150, 210, 255)), ("rubble_patches", (160, 150, 140))]:
        for e in layout["props"][cat]:
            px, py = w2p(*e["pos"])
            d.ellipse([px - 3, py - 3, px + 3, py + 3], fill=color + (200,))

    # Creek / causeway / peak annotations.
    for text, (x, z), color in [
            ("冻溪（冰面）", (-52, 8), (150, 210, 255)),
            ("过溪堤道", (-16, 30), (255, 230, 170)),
            ("雪峰远景（Tripo 待导出）", (2, -108), (200, 215, 240)),
            ("祭坛（Tripo 待导出）", (-38, -38), (255, 220, 150))]:
        px, py = w2p(x, z)
        tw = d.textlength(text, font=font_small)
        d.rectangle([px - tw / 2 - 5, py - 4, px + tw / 2 + 5, py + 30],
                    fill=(10, 12, 24, 170))
        d.text((px - tw / 2, py), text, font=font_small, fill=color + (255,))

    # Title + legend + north arrow + scale.
    d.rectangle([24, 20, 760, 92], fill=(10, 12, 24, 205))
    d.text((40, 32), "残光之刃 · 第一关雪原地图（重做）", font=font_title, fill=(240, 242, 250, 255))
    legend = "黄线=主路线  蓝线=冻溪  白框=可走核心 220m  圆=战斗区  点=道具"
    d.rectangle([24, SIZE - 64, 24 + d.textlength(legend, font=font_small) + 28, SIZE - 22],
                fill=(10, 12, 24, 205))
    d.text((38, SIZE - 56), legend, font=font_small, fill=(225, 230, 245, 255))
    nx, ny = SIZE - 70, 90
    d.polygon([(nx, ny - 44), (nx - 14, ny + 10), (nx + 14, ny + 10)], fill=(240, 242, 250, 255))
    d.text((nx - 16, ny + 16), "北", font=font, fill=(240, 242, 250, 255))
    sx, sy = SIZE - 260, SIZE - 48
    d.line([(sx, sy), (sx + 50 / 384 * SIZE, sy)], fill=(240, 242, 250, 255), width=4)
    d.text((sx + 30, sy - 36), "50m", font=font_small, fill=(240, 242, 250, 255))

    out_dir = os.path.join(ROOT, "captures_scene_map")
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, "map_topdown.png")
    out.save(path)
    print(f"wrote {path} ({os.path.getsize(path)} bytes)")


if __name__ == "__main__":
    main()
