#!/usr/bin/env python3
"""Flyby Motorsports - fictional trackside branding atlas generator.

Creates assets/textures/branding_atlas.png: 2048x1024, 2 columns x 4 rows of
1024x256 billboard designs (fictional sponsors only, no real brands).
All artwork is original procedural/vector work drawn with Pillow.

Usage: python tools/gen_branding.py
"""
from __future__ import annotations

import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures")
FONTS = os.path.join(ROOT, "assets", "fonts")
os.makedirs(OUT, exist_ok=True)

W, H = 1024, 256


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), size)


def gradient(c_top, c_bottom, w=W, h=H, angle=0.0):
    """Vertical/diagonal gradient RGB float -> PIL Image."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    u = x / max(w - 1, 1)
    v = y / max(h - 1, 1)
    t = v * math.cos(angle) + u * math.sin(angle)
    t = np.clip((t - t.min()) / (t.max() - t.min() + 1e-9), 0, 1)[..., None]
    a = np.array(c_top, dtype=np.float32)[None, None, :]
    b = np.array(c_bottom, dtype=np.float32)[None, None, :]
    arr = a * (1 - t) + b * t
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def gloss(img, y0=18, y1=92, alpha=22):
    """Diagonal glossy highlight band."""
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.polygon([(0, y0), (W, y0 - 30), (W, y1 - 30), (0, y1)], fill=(255, 255, 255, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(5))
    return Image.alpha_composite(img, layer)


def tracked_text(draw, xy, text, fnt, fill, tracking=0, anchor="lm", stroke=0, stroke_fill=None):
    """Draw text with extra letter spacing. anchor: 'lm' or 'mm'."""
    widths = [draw.textlength(ch, font=fnt) for ch in text]
    total = sum(widths) + tracking * (len(text) - 1)
    x, y = xy
    if anchor[0] == "m":
        x -= total / 2
    elif anchor[0] == "r":
        x -= total
    for ch, w in zip(text, widths):
        draw.text((x, y), ch, font=fnt, fill=fill, anchor="l" + anchor[1], stroke_width=stroke, stroke_fill=stroke_fill)
        x += w + tracking
    return total


def chevrons(draw, x, y, n, size, color, gap=None, width=0):
    gap = gap or int(size * 0.55)
    for i in range(n):
        cx = x + i * gap
        draw.polygon([(cx, y - size), (cx + size * 0.55, y - size), (cx + size * 1.05, y),
                      (cx + size * 0.55, y + size), (cx, y + size), (cx + size * 0.5, y)],
                     fill=color)


def checker(draw, x, y, cols, rows, cell, c1, c2):
    for r in range(rows):
        for c in range(cols):
            draw.rectangle([x + c * cell, y + r * cell, x + (c + 1) * cell - 1, y + (r + 1) * cell - 1],
                           fill=c1 if (r + c) % 2 == 0 else c2)


# ---------------------------------------------------------------------------
# panels
# ---------------------------------------------------------------------------
def panel_flyby():
    img = gloss(gradient((10, 16, 30), (22, 32, 52), angle=0.25))
    d = ImageDraw.Draw(img)
    # orange speed slashes left
    for i, a in enumerate([255, 200, 140]):
        d.polygon([(30 + i * 34, 232), (120 + i * 34, 232), (190 + i * 34, 24), (100 + i * 34, 24)],
                  fill=(255, 106, 20, a))
    f1 = font("Rajdhani-Bold.ttf", 138)
    f2 = font("TitilliumWeb-Bold.ttf", 44)
    tracked_text(d, (360, 104), "FLYBY", f1, (245, 247, 252, 255), tracking=6)
    tracked_text(d, (366, 194), "MOTORSPORTS", f2, (255, 132, 44, 255), tracking=13)
    # thin baseline
    d.rectangle([362, 152, 962, 155], fill=(255, 106, 20, 255))
    d.rectangle([0, 246, W, 255], fill=(255, 106, 20, 255))
    return img


def panel_monza():
    img = Image.new("RGBA", (W, H), (8, 46, 30, 255))
    d = ImageDraw.Draw(img)
    # Italian tricolore diagonal band on the left
    for i, c in enumerate([(0, 146, 70), (244, 245, 240), (206, 43, 55)]):
        x0 = i * 62
        d.polygon([(x0 + 80, 0), (x0 + 142, 0), (x0 + 62, H), (x0, H)], fill=c)
    img = gloss(img, alpha=16)
    d = ImageDraw.Draw(img)
    f1 = font("Rajdhani-Bold.ttf", 168)
    tracked_text(d, (300, 100), "MONZA", f1, (250, 248, 240, 255), tracking=10)
    f2 = font("TitilliumWeb-SemiBold.ttf", 30)
    tracked_text(d, (862, 38), "TEMPIO DELLA VELOCITÀ", f2, (240, 205, 120, 255), tracking=5, anchor="rm")
    checker(d, 890, 16, 2, 2, 18, (250, 250, 250, 255), (15, 15, 15, 255))
    d.rectangle([300, 178, 950, 181], fill=(240, 205, 120, 255))
    tracked_text(d, (950, 210), "AUTODROMO NAZIONALE", f2, (228, 236, 228, 255), tracking=8, anchor="rm")
    return img


def panel_apex():
    img = gradient((22, 8, 10), (60, 10, 14), angle=0.2)
    d = ImageDraw.Draw(img)
    # angular red wedge
    d.polygon([(560, 0), (W, 0), (W, H), (700, H)], fill=(214, 24, 36, 255))
    d.polygon([(620, 0), (668, 0), (808, H), (760, H)], fill=(255, 255, 255, 235))
    img = gloss(img, alpha=18)
    d = ImageDraw.Draw(img)
    f1 = font("Rajdhani-Bold.ttf", 154)
    tracked_text(d, (46, 108), "APEX", f1, (250, 250, 252, 255), tracking=8)
    f2 = font("TitilliumWeb-Bold.ttf", 104)
    tracked_text(d, (720, 128), "V10", f2, (255, 255, 255, 255), tracking=4, anchor="mm", stroke=2, stroke_fill=(70, 8, 12, 255))
    f3 = font("TitilliumWeb-SemiBold.ttf", 30)
    tracked_text(d, (54, 204), "PRECISION ENGINEERING", f3, (255, 118, 118, 255), tracking=10)
    checker(d, 24, 22, 2, 2, 18, (255, 255, 255, 255), (30, 30, 34, 255))
    return img


def panel_veloce():
    img = gloss(gradient((2, 56, 78), (0, 154, 166), angle=0.35), alpha=26)
    d = ImageDraw.Draw(img)
    # speed lines
    for i in range(6):
        y = 22 + i * 26
        d.line([(780 - i * 14, y), (1040, y - 22)], fill=(255, 255, 255, 46 + i * 9), width=3)
    f1 = font("Rajdhani-Bold.ttf", 176)
    tracked_text(d, (44, 120), "VELOCE", f1, (245, 255, 255, 255), tracking=6)
    f2 = font("TitilliumWeb-Bold.ttf", 32)
    tracked_text(d, (58, 222), "CORSE  ·  TECNOLOGIA  ·  PASSIONE", f2, (163, 245, 250, 255), tracking=8)
    chevrons(d, 900, 52, 3, 26, (255, 220, 70, 255))
    return img


def panel_nitro():
    img = Image.new("RGBA", (W, H), (12, 12, 14, 255))
    d = ImageDraw.Draw(img)
    # hazard stripes top & bottom
    for band_y in (0, H - 26):
        for k in range(-2, 28):
            x = k * 44
            col = (250, 205, 20, 255) if k % 2 == 0 else (20, 20, 22, 255)
            d.polygon([(x, band_y + 26), (x + 22, band_y + 26), (x + 44, band_y), (x + 22, band_y)], fill=col)
    f1 = font("Rajdhani-Bold.ttf", 176)
    tracked_text(d, (70, 132), "NITRO", f1, (250, 208, 26, 255), tracking=14, stroke=3, stroke_fill=(40, 28, 0, 255))
    # lightning bolt
    bolt = [(800, 38), (742, 132), (796, 132), (760, 218), (880, 108), (818, 108), (856, 38)]
    d.polygon(bolt, fill=(250, 208, 26, 255))
    bolt2 = [(862, 38), (804, 132), (858, 132), (822, 218), (942, 108), (880, 108), (918, 38)]
    d.polygon(bolt2, fill=(255, 255, 255, 230))
    f2 = font("TitilliumWeb-Bold.ttf", 34)
    tracked_text(d, (102, 208), "HIGH OCTANE ENERGY", f2, (245, 245, 245, 255), tracking=8)
    return img


def panel_turbo():
    img = gloss(gradient((56, 10, 92), (180, 24, 128), angle=0.3), alpha=24)
    d = ImageDraw.Draw(img)
    for i in range(5):
        d.arc([690 + i * 8, 20 + i * 4, 960 - i * 8, 236 - i * 4], 200, 340, fill=(255, 160, 240, 90 - i * 12), width=6)
    f1 = font("Rajdhani-Bold.ttf", 170)
    tracked_text(d, (52, 114), "TURBO", f1, (255, 250, 255, 255), tracking=10)
    f2 = font("TitilliumWeb-Bold.ttf", 34)
    tracked_text(d, (64, 214), "BOOST THE MOMENT", f2, (255, 188, 92, 255), tracking=11)
    # turbo impeller
    cx, cy = 850, 128
    for k in range(8):
        a = k * math.pi / 4
        x1 = cx + math.cos(a) * 18
        y1 = cy + math.sin(a) * 18
        x2 = cx + math.cos(a + 0.45) * 82
        y2 = cy + math.sin(a + 0.45) * 82
        d.line([(x1, y1), (x2, y2)], fill=(255, 226, 120, 245), width=11)
    d.ellipse([cx - 24, cy - 24, cx + 24, cy + 24], fill=(255, 250, 255, 255))
    return img


def panel_grid():
    img = Image.new("RGBA", (W, H), (242, 244, 247, 255))
    d = ImageDraw.Draw(img)
    # perspective grid lines on right half
    for i in range(18):
        x = 520 + i * 38
        d.line([(x, 0), (x - 60, H)], fill=(14, 22, 36, 34), width=2)
    for j in range(10):
        y = j * 28
        d.line([(480, y), (W, y)], fill=(255, 106, 20, 42), width=2)
    d.polygon([(0, 0), (468, 0), (388, H), (0, H)], fill=(10, 16, 28, 255))
    f1 = font("Rajdhani-Bold.ttf", 184)
    tracked_text(d, (232, 124), "GRID", f1, (246, 248, 252, 255), tracking=14, anchor="mm")
    d.rectangle([60, 208, 372, 214], fill=(255, 106, 20, 255))
    d.rectangle([560, 38, 992, 220], fill=(242, 244, 247, 240))
    d.rectangle([560, 38, 992, 220], outline=(255, 106, 20, 255), width=4)
    f2 = font("TitilliumWeb-Bold.ttf", 88)
    tracked_text(d, (776, 112), "01", f2, (12, 20, 34, 255), tracking=6, anchor="mm")
    f3 = font("TitilliumWeb-SemiBold.ttf", 28)
    tracked_text(d, (776, 188), "RACE CONTROL SYSTEMS", f3, (52, 62, 80, 255), tracking=6, anchor="mm")
    return img


def panel_live():
    img = gloss(gradient((16, 16, 20), (40, 8, 12), angle=0.25), alpha=18)
    d = ImageDraw.Draw(img)
    # broadcast red lower band
    d.rectangle([0, 196, W, H], fill=(205, 18, 28, 255))
    # live dot with halo
    d.ellipse([62, 64, 186, 188], fill=(255, 60, 60, 80))
    d.ellipse([82, 84, 166, 168], fill=(240, 24, 30, 255))
    f1 = font("Rajdhani-Bold.ttf", 144)
    tracked_text(d, (210, 112), "LIVE", f1, (250, 250, 252, 255), tracking=14)
    f2 = font("TitilliumWeb-Bold.ttf", 36)
    tracked_text(d, (650, 80), "FLYBY TV", f2, (255, 132, 44, 255), tracking=10)
    tracked_text(d, (650, 130), "WORLD FEED", f2, (230, 234, 240, 255), tracking=10)
    f3 = font("TitilliumWeb-Bold.ttf", 34)
    tracked_text(d, (50, 226), "MONZA  ·  ROUND 23  ·  GT PROTOTYPE", f3, (255, 255, 255, 255), tracking=8)
    # signal bars
    for i in range(5):
        d.rectangle([920 + i * 14, 160 - (14 + i * 11), 929 + i * 14, 160], fill=(255, 255, 255, 230))
    return img


PANELS = [panel_flyby, panel_monza, panel_apex, panel_veloce, panel_nitro, panel_turbo, panel_grid, panel_live]
NAMES = ["FLYBY MOTORSPORTS", "MONZA", "APEX V10", "VELOCE", "NITRO", "TURBO", "GRID", "LIVE"]


def main():
    atlas = Image.new("RGB", (W * 2, H * 4), (0, 0, 0))
    for i, fn in enumerate(PANELS):
        img = fn().convert("RGB")
        col = i % 2
        row = i // 2
        atlas.paste(img, (col * W, row * H))
    path = os.path.join(OUT, "branding_atlas.png")
    atlas.save(path, optimize=True)
    print(f"branding_atlas.png {atlas.size[0]}x{atlas.size[1]} {os.path.getsize(path)//1024} KB -> {NAMES}")


if __name__ == "__main__":
    main()
