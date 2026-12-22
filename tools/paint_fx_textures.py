#!/usr/bin/env python3
"""FX v1 贴图手绘脚本（Item 14：完成品美术，禁止程序化占位）。

每张贴图都是分层绘制：主体剖面 + 拉伸噪声条纹 + 噪声侵蚀 + 细节丝线，
不是纯色/线性渐变。输出 art/fx/*.png，固定随机种子可复现。
用法：python3 tools/paint_fx_textures.py
"""
import os
import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(__file__), "..", "art", "fx")
os.makedirs(ROOT, exist_ok=True)
rng = np.random.default_rng(20261222)


def fbm(w, h, octaves=5, base=4, tile=False, seed=0):
    """值噪声 fbm。tile=True 时格点环绕，真无缝平铺。"""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w), dtype=np.float64)
    amp, total = 1.0, 0.0
    cells = base
    for _ in range(octaves):
        if tile:
            g = r.random((cells, cells))
            xs = np.linspace(0, cells, w, endpoint=False)
            ys = np.linspace(0, cells, h, endpoint=False)
            x0 = np.floor(xs).astype(int) % cells
            y0 = np.floor(ys).astype(int) % cells
            x1 = (x0 + 1) % cells
            y1 = (y0 + 1) % cells
            fx = xs - np.floor(xs)
            fy = ys - np.floor(ys)
            fx = fx * fx * (3 - 2 * fx)
            fy = fy * fy * (3 - 2 * fy)
            top = g[np.ix_(y0, x0)] * (1 - fx) + g[np.ix_(y0, x1)] * fx
            bot = g[np.ix_(y1, x0)] * (1 - fx) + g[np.ix_(y1, x1)] * fx
            layer = top * (1 - fy[:, None]) + bot * fy[:, None]
        else:
            small = Image.fromarray((r.random((cells + 1, cells + 1)) * 255).astype(np.uint8))
            layer = np.asarray(small.resize((w, h), Image.BICUBIC), dtype=np.float64) / 255.0
        out += layer * amp
        total += amp
        amp *= 0.55
        cells *= 2
    return out / total


def save(name, rgba):
    img = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")
    img.save(os.path.join(ROOT, name))
    print("painted", name, img.size)


def grid(w, h):
    xs = np.linspace(0, 1, w)[None, :].repeat(h, 0)
    ys = np.linspace(0, 1, h)[:, None].repeat(w, 1)
    return xs, ys


# ---------------------------------------------------------------- 斩击弧
# UV.x = 弧长 0..1（挥砍方向），UV.y = 半径 0(内)..1(外)；
# 贴图行 0 = 外缘，shader 里以 vec2(uv.x, 1-uv.y) 采样。
def slash_arc():
    w, h = 1024, 256
    x, v = grid(w, h)
    r = 1.0 - v  # 半径坐标：顶行 r=1 外缘
    # 径向剖面：外缘亮芯 + 向内长尾衰减 + 外侧羽化
    core = np.exp(-((r - 0.78) / 0.165) ** 2)
    tail = np.exp(-np.maximum(0.78 - r, 0) / 0.30) * (r < 0.78)
    outer = np.clip((1.0 - r) / 0.10, 0, 1) ** 1.5
    profile = np.maximum(core, tail * 0.85) * np.where(r > 0.90, outer, 1.0)
    # 弧长收尖（两端）+ 头部略强
    taper = np.sin(np.pi * np.clip(x, 0, 1)) ** 0.65
    head_boost = 0.75 + 0.45 * x
    # 沿弧拉伸的条纹噪声（x 低频、r 高频）
    streak = fbm(w, h, octaves=4, base=3, seed=11)
    streak = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).resize((w, h)).filter(ImageFilter.GaussianBlur(1)), float) / 255
    streak2 = fbm(w // 2, h * 2, octaves=3, base=2, seed=12)
    streak2 = np.asarray(Image.fromarray((streak2 * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float) / 255
    streaks = 0.45 + 0.85 * (0.55 * streak + 0.45 * streak2)
    # 三条亮丝线（半径随弧长波浪偏移）
    filaments = np.zeros_like(r)
    for i, (rc, amp, ph) in enumerate([(0.63, 0.50, 0.0), (0.72, 0.65, 2.1), (0.88, 0.55, 4.4)]):
        wob = 0.018 * np.sin(x * 9.0 + ph) + 0.010 * np.sin(x * 23.0 + ph * 2)
        filaments += amp * np.exp(-((r - rc - wob) / 0.012) ** 2)
    # 噪声侵蚀：内侧与尾端更碎
    ero_n = fbm(w, h, octaves=5, base=6, seed=13)
    ero_thresh = 0.18 + 0.38 * (1 - r) + 0.30 * np.clip(x - 0.65, 0, 1) / 0.35
    erode = np.clip((ero_n - ero_thresh + 0.22) / 0.22, 0, 1)
    alpha = profile * taper * head_boost * streaks
    alpha = np.clip(alpha + filaments * taper * 0.8, 0, 1.25) * (0.25 + 0.75 * erode)
    # 颜色：亮芯近白，内尾淡青蓝（shader 再乘 tint）
    cr = 0.72 + 0.28 * core
    cg = 0.86 + 0.14 * core
    cb = np.full_like(cr, 1.0)
    rgba = np.dstack([cr * 255, cg * 255, cb * 255, np.clip(alpha, 0, 1) * 255])
    save("slash_arc.png", rgba)


# ---------------------------------------------------------------- 平铺噪声（侵蚀/滚动）
def noise_tile():
    n = fbm(512, 512, octaves=6, base=4, tile=True, seed=21)
    n2 = fbm(512, 512, octaves=5, base=8, tile=True, seed=22)
    rgba = np.dstack([n * 255, n2 * 255, (1 - n) * 255, np.full_like(n, 255)])
    save("fx_noise.png", rgba)


# ---------------------------------------------------------------- 火花条纹（竖版，头在上）
def spark():
    w, h = 64, 256
    x, y = grid(w, h)  # y=0 顶（头部）
    cx = np.abs(x - 0.5) * 2
    width = 0.16 + 0.55 * y  # 头窄尾宽？实际头亮尾细：宽度随 y 收
    width = 0.85 * (1 - y) ** 0.7 + 0.08
    body = np.clip(1 - cx / np.maximum(width, 0.01), 0, 1) ** 1.6
    fade = (1 - y) ** 1.35
    n = fbm(w, h, octaves=3, base=4, seed=31)
    alpha = body * fade * (0.65 + 0.5 * n)
    core = np.exp(-(cx / 0.10) ** 2) * (1 - y) ** 2
    cr = np.full_like(alpha, 1.0)
    cg = 0.55 + 0.45 * core
    cb = 0.18 + 0.82 * core
    rgba = np.dstack([cr * 255, cg * 255, cb * 255, np.clip(alpha + core, 0, 1) * 255])
    save("spark.png", rgba)


# ---------------------------------------------------------------- 冲击环
def ring():
    s = 256
    x, y = grid(s, s)
    d = np.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2) * 2  # 0..1 到边缘
    ang = np.arctan2(y - 0.5, x - 0.5)
    wob = 0.03 * np.sin(ang * 7 + 1.3) + 0.02 * np.sin(ang * 13)
    band = np.exp(-((d - 0.76 - wob) / 0.075) ** 2)
    inner = np.clip(1 - d / 0.76, 0, 1) ** 2 * 0.30
    n = fbm(s, s, octaves=4, base=5, seed=41)
    breaks = np.clip((n - 0.28) / 0.3, 0.15, 1)
    alpha = (band * breaks + inner) * np.clip((1 - d) / 0.08, 0, 1)
    rgba = np.dstack([np.full_like(d, 255), np.full_like(d, 240), np.full_like(d, 225),
                      np.clip(alpha, 0, 1) * 255])
    save("impact_ring.png", rgba)


# ---------------------------------------------------------------- 魂火缕（头在下、尾向上飘）
def soul_wisp():
    w, h = 128, 256
    x, y = grid(w, h)  # y=0 顶（尾尖），y=1 底（头部）
    warp = (fbm(w, h, octaves=4, base=3, seed=51) - 0.5) * 0.35 * (1 - y)
    cx = np.abs(x - 0.5 + warp) * 2
    width = 0.18 + 0.62 * np.sin(np.pi * np.clip(0.15 + 0.85 * y, 0, 1)) ** 1.2
    body = np.clip(1 - cx / width, 0, 1) ** 1.8
    vert = np.clip(y / 0.25, 0, 1) * (0.35 + 0.65 * y)
    n = fbm(w, h, octaves=5, base=5, seed=52)
    erode = np.clip((n - 0.30 * (1 - y) + 0.18) / 0.25, 0, 1)
    alpha = body * vert * (0.3 + 0.7 * erode)
    core = np.exp(-(cx / 0.22) ** 2) * np.exp(-((y - 0.82) / 0.16) ** 2)
    cr = 0.55 + 0.45 * core
    cg = 0.85 + 0.15 * core
    cb = np.full_like(cr, 1.0)
    rgba = np.dstack([cr * 255, cg * 255, cb * 255, np.clip(alpha + core * 0.9, 0, 1) * 255])
    save("soul_wisp.png", rgba)


# ---------------------------------------------------------------- 灰烬片
def ash():
    s = 64
    x, y = grid(s, s)
    d = np.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2) * 2
    n = fbm(s, s, octaves=4, base=4, seed=61)
    edge = 0.95 - 0.45 * n
    alpha = np.clip((edge - d) / 0.25, 0, 1) * (0.55 + 0.45 * n)
    grey = 0.32 + 0.30 * n
    rgba = np.dstack([grey * 255, grey * 0.97 * 255, grey * 1.05 * 255, alpha * 255])
    save("ash.png", rgba)


# ---------------------------------------------------------------- 雪尘团
def snow_puff():
    s = 128
    x, y = grid(s, s)
    d = np.sqrt(((x - 0.5) * 1.15) ** 2 + ((y - 0.55) * 1.5) ** 2) * 2
    n = fbm(s, s, octaves=5, base=4, seed=71)
    edge = 1.0 - 0.38 * n
    alpha = np.clip((edge - d) / 0.45, 0, 1) ** 1.4 * (0.5 + 0.5 * n)
    shade = 0.82 + 0.18 * n
    rgba = np.dstack([shade * 0.92 * 255, shade * 0.96 * 255, shade * 255, alpha * 0.85 * 255])
    save("snow_puff.png", rgba)


# ---------------------------------------------------------------- 火焰（篝火面片）
def flame():
    w, h = 256, 512
    x, y = grid(w, h)  # y=0 顶（焰尖），y=1 底（焰根）
    t = 1 - y  # 0 根 -> 1 尖
    warp = (fbm(w, h, octaves=4, base=3, seed=81) - 0.5) * 0.55 * t ** 1.5
    cx = np.abs(x - 0.5 + warp) * 2
    width = 0.92 * np.sin(np.pi * np.clip(0.08 + 0.92 * (1 - t), 0, 1)) ** 0.85
    width = np.maximum(width, 0.02)
    body = np.clip(1 - cx / width, 0, 1)
    n = fbm(w, h, octaves=5, base=5, seed=82)
    erode = np.clip((n - 0.42 * t + 0.15) / 0.28, 0, 1)
    outer = body ** 1.5 * erode
    mid = np.clip(1 - cx / (width * 0.62), 0, 1) ** 1.6 * np.clip(1 - t * 1.15, 0, 1)
    inner = np.clip(1 - cx / (width * 0.34), 0, 1) ** 1.8 * np.clip(1 - t * 1.7, 0, 1)
    base_blue = np.exp(-(cx / 0.4) ** 2) * np.exp(-(t / 0.07) ** 2)
    cr = 0.85 * outer + 1.0 * mid + 1.0 * inner + 0.25 * base_blue
    cg = 0.22 * outer + 0.52 * mid + 0.88 * inner + 0.45 * base_blue
    cb = 0.03 * outer + 0.10 * mid + 0.55 * inner + 1.0 * base_blue
    alpha = np.clip(outer * 0.95 + mid * 0.7 + inner, 0, 1)
    rgba = np.dstack([np.clip(cr, 0, 1) * 255, np.clip(cg, 0, 1) * 255,
                      np.clip(cb, 0, 1) * 255, alpha * 255])
    save("flame.png", rgba)


# ---------------------------------------------------------------- 光晕 / 余烬
def glow_halo():
    s = 256
    x, y = grid(s, s)
    d = np.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2) * 2
    n = fbm(s, s, octaves=3, base=3, seed=91)
    alpha = np.clip(1 - d, 0, 1) ** 2.6 * (0.88 + 0.12 * n)
    core = np.exp(-(d / 0.16) ** 2)
    cr = np.full_like(d, 1.0)
    cg = 0.72 + 0.28 * core
    cb = 0.42 + 0.58 * core
    rgba = np.dstack([cr * 255, cg * 255, cb * 255, np.clip(alpha + core * 0.6, 0, 1) * 255])
    save("glow_halo.png", rgba)


def ember():
    s = 64
    x, y = grid(s, s)
    d = np.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2) * 2
    alpha = np.clip(1 - d, 0, 1) ** 2.2
    core = np.exp(-(d / 0.28) ** 2)
    rgba = np.dstack([np.full_like(d, 255), (0.45 + 0.55 * core) * 255,
                      (0.12 + 0.75 * core) * 255, np.clip(alpha + core, 0, 1) * 255])
    save("ember.png", rgba)


if __name__ == "__main__":
    slash_arc()
    noise_tile()
    spark()
    ring()
    soul_wisp()
    ash()
    snow_puff()
    flame()
    glow_halo()
    ember()
    print("done ->", os.path.abspath(ROOT))
