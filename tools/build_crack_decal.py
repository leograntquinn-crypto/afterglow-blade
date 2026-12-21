#!/usr/bin/env python3
"""Build the ground-crack Decal albedo (with derived alpha) from a CC0 source.

Source: Poly Haven `mud_cracked_dry_riverbed_002` diffuse 1k (CC0,
https://polyhaven.com/license), shipped unmodified next to this output as
art/terrain/decals/crack_diff_1k.jpg.

Derivation (documented, reproducible): the source is an opaque ground photo
with a narrow luminance range (p5..p90 = 0.42..0.52), so absolute luminance
cannot isolate the crack network. Instead alpha is derived from LOCAL
contrast: alpha = smoothstep(0.012, 0.05, local_mean(luminance) - luminance)
with a 12px Gaussian local mean — only pixels notably darker than their
neighbourhood (the crack lines) project; plate faces become transparent.
RGB is the source color darkened by a grey-brown tint (0.72, 0.68, 0.64) so
the cracks read as cold stone/soil fissures on the snowfield rock zones
instead of warm mud.

Output: art/terrain/decals/crack_decal_albedo.png (RGBA).
"""
import os

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "art", "terrain", "decals", "crack_diff_1k.jpg")
OUT = os.path.join(HERE, "..", "art", "terrain", "decals", "crack_decal_albedo.png")


def smoothstep(hi: float, lo: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((hi - x) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def main() -> None:
    img = Image.open(SRC).convert("RGB")
    rgb = np.asarray(img).astype(np.float32) / 255.0
    lum = 0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]
    local_mean = np.asarray(
        Image.fromarray((lum * 255.0).astype(np.uint8)).filter(
            ImageFilter.GaussianBlur(12))
    ).astype(np.float32) / 255.0
    alpha = 1.0 - smoothstep(0.05, 0.012, local_mean - lum)
    tint = np.array([0.72, 0.68, 0.64], dtype=np.float32)
    out_rgb = np.clip(rgb * tint * 1.15, 0.0, 1.0)
    rgba = np.dstack([out_rgb, alpha])
    Image.fromarray((rgba * 255.0).astype(np.uint8), "RGBA").save(OUT)
    cov = float((alpha > 0.5).mean())
    print(f"wrote {OUT} size={img.size} crack_coverage(alpha>0.5)={cov:.3f}")


if __name__ == "__main__":
    main()
