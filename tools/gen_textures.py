#!/usr/bin/env python3
"""Flyby Motorsports - procedural PBR texture generator (Tur 3 / gorsel).

All textures are generated offline with numpy + Pillow, are license-free
(original procedural work) and tile seamlessly in both axes (periodic FFT
noise + wrapped kernels). Output: assets/textures/*.png

Usage:  python tools/gen_textures.py
"""
from __future__ import annotations

import math
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures")
os.makedirs(OUT, exist_ok=True)


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
def spectral_noise(size, rng, sigma_x, sigma_y=None, seed_wrap=True):
    """Periodic (tileable) Gaussian-filtered noise, zero mean / unit std."""
    if sigma_y is None:
        sigma_y = sigma_x
    white = rng.standard_normal((size, size))
    spec = np.fft.rfft2(white)
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.rfftfreq(size)[None, :]
    filt = np.exp(-2.0 * (math.pi ** 2) * ((fx * sigma_x) ** 2 + (fy * sigma_y) ** 2))
    out = np.fft.irfft2(spec * filt, s=(size, size))
    out -= out.mean()
    out /= out.std() + 1e-9
    return out


def norm01(a, lo=None, hi=None):
    lo = a.min() if lo is None else lo
    hi = a.max() if hi is None else hi
    return np.clip((a - lo) / (hi - lo + 1e-9), 0.0, 1.0)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0 + 1e-9), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def add_blobs(height, rng, count, r_min, r_max, amp_min, amp_max, squash=1.0):
    """Add wrapped gaussian bumps (stones / pebbles) to a height field."""
    size = height.shape[0]
    for _ in range(count):
        cx = rng.integers(0, size)
        cy = rng.integers(0, size)
        r = rng.uniform(r_min, r_max)
        amp = rng.uniform(amp_min, amp_max)
        rad = int(max(2, math.ceil(r * 2.2)))
        ys = np.arange(cy - rad, cy + rad + 1)
        xs = np.arange(cx - rad, cx + rad + 1)
        gy = (ys - cy)[:, None]
        gx = (xs - cx)[None, :]
        g = np.exp(-0.5 * ((gx / r) ** 2 + (gy / (r * squash)) ** 2))
        iy = np.ix_(ys % size, xs % size)
        height[iy] = np.maximum(height[iy], height[iy] * 0.0 + amp * g)
    return height


def normal_map(height, strength=4.0):
    """Tileable tangent-space normal map from a height field (0..1)."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = dy * strength  # image rows go down, OpenGL green points up
    nz = np.ones_like(height)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / ln, ny / ln, nz / ln], axis=-1)
    return ((n * 0.5 + 0.5) * 255.0 + 0.5).clip(0, 255).astype(np.uint8)


def save_rgb(name, arr):
    a = np.clip(arr, 0.0, 1.0)
    img = Image.fromarray((a * 255.0 + 0.5).astype(np.uint8), "RGB")
    path = os.path.join(OUT, name)
    img.save(path, optimize=True)
    print(f"  {name:28s} {img.size[0]}x{img.size[1]}  {os.path.getsize(path) // 1024} KB")


def save_rgba(name, arr):
    a = np.clip(arr, 0.0, 1.0)
    img = Image.fromarray((a * 255.0 + 0.5).astype(np.uint8), "RGBA")
    path = os.path.join(OUT, name)
    img.save(path, optimize=True)
    print(f"  {name:28s} {img.size[0]}x{img.size[1]}  {os.path.getsize(path) // 1024} KB")


def save_normal(name, height, strength):
    save_rgb(name, normal_map(height, strength).astype(np.float32) / 255.0)


def pack_orm(ao, rough, metal):
    shape = np.broadcast_shapes(np.shape(ao), np.shape(rough), np.shape(metal))
    chans = [np.clip(np.broadcast_to(np.asarray(v, dtype=np.float32), shape), 0, 1)
             for v in (ao, rough, metal)]
    return np.stack(chans, axis=-1)


def blur(arr, radius):
    """Periodic gaussian blur using FFT (radius in pixels)."""
    size = arr.shape[0]
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.rfftfreq(size)[None, :]
    filt = np.exp(-2.0 * (math.pi ** 2) * (radius ** 2) * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(arr) * filt, s=(size, size))


# ---------------------------------------------------------------------------
# 1. asphalt (1024): aggregate + wear + tyre rubber lanes, seamless
# ---------------------------------------------------------------------------
def gen_asphalt():
    S = 1024
    rng = np.random.default_rng(424242)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    u = x / S
    v = y / S

    coarse = spectral_noise(S, rng, 46, 90)
    medium = spectral_noise(S, rng, 9, 14)
    fine = spectral_noise(S, rng, 1.1, 1.3)
    grain = rng.standard_normal((S, S)).astype(np.float32)
    micro = spectral_noise(S, rng, 0.55, 0.8)

    # Stones: multi-size aggregate bumps (wrapped).
    stones = np.zeros((S, S), dtype=np.float32)
    add_blobs(stones, rng, 5200, 0.9, 2.2, 0.35, 1.0)
    add_blobs(stones, rng, 1400, 2.2, 4.6, 0.5, 1.0)
    stones += np.clip(fine, 0, 2.5) * 0.16
    stone_mask = smoothstep(0.28, 0.75, stones)

    # Tyre rubber lanes (two racing-line bands running along V).
    def lane(cx, w):
        d = np.abs(((u - cx + 0.5) % 1.0) - 0.5)
        return np.exp(-0.5 * (d / w) ** 2)
    streak = 0.62 + 0.38 * norm01(spectral_noise(S, rng, 4, 70))
    lanes = (lane(0.31, 0.060) * 0.95 + lane(0.69, 0.070) * 0.85 + lane(0.50, 0.035) * 0.35)
    lanes = np.clip(lanes * streak, 0.0, 1.0)
    wear = smoothstep(0.1, 1.1, spectral_noise(S, rng, 42, 80)) * 0.5

    lum = (0.92 + 0.13 * coarse + 0.055 * medium + 0.050 * grain
           + 0.040 * micro + 0.22 * stone_mask - 0.20 * lanes - 0.05 * wear)
    lum = np.clip(lum, 0.45, 1.5)

    warm = spectral_noise(S, rng, 7, 9) * 0.014
    base = np.array([0.255, 0.265, 0.292], dtype=np.float32)
    alb = np.zeros((S, S, 3), dtype=np.float32)
    alb[..., 0] = lum * (base[0] + warm + 0.020 * stone_mask)
    alb[..., 1] = lum * (base[1] + 0.006 * warm + 0.019 * stone_mask)
    alb[..., 2] = lum * (base[2] - 0.010 * warm + 0.016 * stone_mask)
    # rubber darkens and cools the lanes slightly
    rub = np.array([0.72, 0.70, 0.74], dtype=np.float32)
    for c in range(3):
        alb[..., c] *= (1.0 - lanes * (1.0 - rub[c])) * (1.0 - 0.10 * wear)
    # faint oil / repair patches
    patch = smoothstep(0.55, 1.3, coarse) * 0.10
    alb *= (1.0 - patch[..., None])
    save_rgb("asphalt_albedo.png", alb)

    height = np.clip(0.42 * stones + 0.20 * norm01(medium) + 0.10 * norm01(macro_noise(S, rng))
                     + 0.06 * norm01(fine), 0.0, 1.0)
    save_normal("asphalt_normal.png", height, 3.8)

    rough = 0.90 - 0.055 * stone_mask + 0.035 * medium - 0.26 * lanes - 0.10 * wear
    rough = np.clip(rough, 0.34, 0.99)
    ao = 1.0 - 0.26 * smoothstep(0.22, 0.0, stones) * 0.5 - 0.10 * (1.0 - norm01(height))
    ao = np.clip(ao, 0.62, 1.0)
    save_rgb("asphalt_orm.png", pack_orm(ao, rough, 0.0))

    # Wet variant: puddles (very low roughness) + damp sheen.
    puddle_n = spectral_noise(S, rng, 38, 95)
    puddle = smoothstep(0.15, 0.95, puddle_n + 0.15 * lanes)
    damp = 0.26 + 0.07 * medium + 0.10 * stone_mask
    rough_w = damp * (1.0 - puddle) + 0.045 * puddle - 0.045 * lanes * (1.0 - puddle)
    rough_w = np.clip(rough_w, 0.03, 0.62)
    metal_w = 0.06 + 0.16 * puddle
    ao_w = np.clip(ao * (0.94 - 0.06 * puddle), 0.55, 1.0)
    save_rgb("asphalt_wet_orm.png", pack_orm(ao_w, rough_w, metal_w))
    return puddle


def macro_noise(S, rng):
    return spectral_noise(S, rng, 120, 150)


# ---------------------------------------------------------------------------
# 2. grass (1024): mown stripes + blade noise + dry patches
# ---------------------------------------------------------------------------
def gen_grass():
    S = 1024
    rng = np.random.default_rng(9001)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    u = x / S
    v = y / S

    clump = spectral_noise(S, rng, 14, 14)
    macro = spectral_noise(S, rng, 110, 110)
    blade = spectral_noise(S, rng, 0.75, 5.5)   # elongated along V
    blade2 = spectral_noise(S, rng, 2.4, 12)
    grain = rng.standard_normal((S, S)).astype(np.float32)
    dry_n = spectral_noise(S, rng, 70, 70)

    # 6 mowing stripes across U, soft edges so they read at distance without moire.
    stripe_phase = np.sin(2.0 * math.pi * 6.0 * u)
    stripes = norm01(stripe_phase)
    stripes = smoothstep(0.30, 0.70, stripes) * 2.0 - 1.0  # -1..1 with soft transitions
    # alternate stripes get a little brightness & yellow-green lift
    t = 0.50 + 0.14 * clump + 0.18 * norm01(blade) - 0.10 + 0.105 * stripes + 0.16 * macro
    t = np.clip(t, 0.0, 1.0)

    deep = np.array([0.060, 0.150, 0.050], dtype=np.float32)
    mid = np.array([0.118, 0.235, 0.075], dtype=np.float32)
    light = np.array([0.215, 0.335, 0.112], dtype=np.float32)
    dryc = np.array([0.320, 0.310, 0.150], dtype=np.float32)

    a = np.clip(t * 2.0, 0.0, 1.0)
    b = np.clip(t * 2.0 - 1.0, 0.0, 1.0)
    alb = (deep[None, None, :] * (1 - a[..., None]) + mid[None, None, :] * a[..., None])
    alb = alb * (1 - b[..., None]) + light[None, None, :] * b[..., None]

    # blade highlights & fine grain
    hl = smoothstep(1.35, 2.4, blade) * (0.24 + 0.18 * stripes)
    alb += hl[..., None] * np.array([0.19, 0.21, 0.08], dtype=np.float32)
    alb += (grain * 0.009 + blade2 * 0.011)[..., None] * np.array([0.85, 1.0, 0.55], dtype=np.float32)

    # dry/straw patches
    dry = smoothstep(0.65, 1.7, dry_n) * 0.42 + 0.10 * smoothstep(0.7, 1.2, clump)
    dry = np.clip(dry, 0.0, 0.62)
    alb = alb * (1 - dry[..., None]) + dryc[None, None, :] * (dry * 0.70)[..., None] + alb * dry[..., None] * 0.30

    # Macro tint drift (cool / warm greens) to avoid a flat colour across 20 m tiles.
    drift = spectral_noise(S, rng, 130, 150)
    alb[..., 0] *= 1.0 + 0.08 * drift
    alb[..., 1] *= 1.0 + 0.04 * drift
    alb[..., 2] *= 1.0 - 0.06 * drift
    save_rgb("grass_albedo.png", alb)

    height = np.clip(0.48 * norm01(clump) + 0.32 * norm01(blade) + 0.12 * norm01(blade2) + 0.08 * stripes, 0, 1)
    save_normal("grass_normal.png", height, 3.2)

    rough = 0.93 - 0.08 * norm01(stripes) + 0.04 * clump - 0.06 * dry
    ao = np.clip(0.72 + 0.28 * norm01(blade2 + 0.5 * clump), 0.55, 1.0)
    save_rgb("grass_orm.png", pack_orm(ao, np.clip(rough, 0.78, 0.99), 0.0))


# ---------------------------------------------------------------------------
# 3. concrete / pit (512): mottled slabs with expansion joints & stains
# ---------------------------------------------------------------------------
def gen_concrete():
    S = 512
    rng = np.random.default_rng(31337)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    coarse = spectral_noise(S, rng, 48, 48)
    medium = spectral_noise(S, rng, 8, 8)
    fine = spectral_noise(S, rng, 1.0, 1.0)
    grain = rng.standard_normal((S, S)).astype(np.float32)
    stain = smoothstep(0.35, 1.4, spectral_noise(S, rng, 26, 30))
    pores = spectral_noise(S, rng, 0.9, 1.4)

    lum = 0.60 + 0.055 * coarse + 0.04 * medium + 0.035 * fine + 0.02 * grain - 0.13 * stain
    alb = np.zeros((S, S, 3), dtype=np.float32)
    alb[..., 0] = lum * 0.985
    alb[..., 1] = lum * 0.995
    alb[..., 2] = lum * 1.00
    # expansion joints: every 256 px both axes (tile edges + middle)
    jx = np.minimum(x % 256, 256 - x % 256) if False else np.minimum(np.abs(((x + 128) % 256) - 128), 2.0)
    jy = np.minimum(np.abs(((y + 128) % 256) - 128), 2.0)
    joint = np.maximum(smoothstep(2.2, 0.2, jx), smoothstep(2.2, 0.2, jy))
    alb *= (1.0 - 0.45 * joint[..., None])
    # subtle stained oil spots
    oil = smoothstep(0.6, 1.2, spectral_noise(S, rng, 12, 12))
    alb *= (1.0 - 0.16 * oil[..., None])
    # faint warm/cool cast
    alb[..., 0] *= 1.0 + 0.015 * medium
    alb[..., 2] *= 1.0 - 0.015 * medium
    save_rgb("concrete_albedo.png", alb)

    height = np.clip(0.5 * norm01(pores) + 0.3 * norm01(medium) - 0.6 * joint + 0.2 * norm01(coarse), 0, 1)
    save_normal("concrete_normal.png", height, 2.4)
    rough = 0.80 + 0.05 * medium + 0.07 * stain - 0.10 * oil
    ao = np.clip(1.0 - 0.35 * joint - 0.08 * (1 - norm01(pores)), 0.5, 1.0)
    save_rgb("concrete_orm.png", pack_orm(ao, np.clip(rough, 0.6, 0.98), 0.0))


# ---------------------------------------------------------------------------
# 4. kerb paint (512): neutral worn white paint (tinted by vertex colour)
# ---------------------------------------------------------------------------
def gen_kerb():
    S = 512
    rng = np.random.default_rng(1357)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    medium = spectral_noise(S, rng, 9, 9)
    coarse = spectral_noise(S, rng, 40, 40)
    fine = spectral_noise(S, rng, 0.9, 1.4)
    grain = rng.standard_normal((S, S)).astype(np.float32)
    scuff = spectral_noise(S, rng, 2.5, 22)
    scuff_mask = smoothstep(0.6, 1.8, scuff)

    lum = 0.84 + 0.035 * coarse + 0.03 * medium + 0.035 * fine + 0.015 * grain - 0.25 * scuff_mask
    # chipped paint revealing dark rubber/asphalt underneath
    chip_n = spectral_noise(S, rng, 1.6, 2.2)
    chips = smoothstep(1.55, 2.05, chip_n + 0.3 * medium)
    lum = lum * (1.0 - chips) + 0.32 * chips
    alb = np.zeros((S, S, 3), dtype=np.float32)
    alb[..., 0] = lum * 1.0
    alb[..., 1] = lum * 0.985
    alb[..., 2] = lum * 0.96
    # rubber streaks
    rub = smoothstep(1.0, 2.2, scuff) * 0.45
    alb *= (1.0 - rub[..., None])
    save_rgb("kerb_albedo.png", alb)

    height = np.clip(0.45 * norm01(medium) + 0.25 * norm01(fine) + 0.25 * norm01(coarse) - 0.55 * chips, 0, 1)
    save_normal("kerb_normal.png", height, 2.6)
    rough = 0.62 + 0.10 * medium + 0.16 * scuff_mask + 0.2 * chips
    ao = np.clip(1.0 - 0.30 * chips - 0.06 * (1 - norm01(fine)), 0.5, 1.0)
    save_rgb("kerb_orm.png", pack_orm(ao, np.clip(rough, 0.45, 0.97), 0.0))


# ---------------------------------------------------------------------------
# 5. gravel (512): rounded pebbles with crevices
# ---------------------------------------------------------------------------
def gen_gravel():
    S = 512
    rng = np.random.default_rng(7712)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    stones = np.zeros((S, S), dtype=np.float32)
    add_blobs(stones, rng, 1900, 2.4, 5.0, 0.45, 1.0)
    add_blobs(stones, rng, 700, 4.5, 9.0, 0.55, 1.0)
    fine = spectral_noise(S, rng, 0.8, 0.9)
    hue = spectral_noise(S, rng, 10, 10)
    coarse = spectral_noise(S, rng, 60, 60)
    grain = rng.standard_normal((S, S)).astype(np.float32)
    stones = np.clip(stones + 0.06 * fine, 0, 1)
    crev = smoothstep(0.24, 0.02, stones)
    tone = 0.42 + 0.38 * smoothstep(0.15, 0.9, stones) + 0.08 * hue + 0.05 * coarse
    warm = norm01(hue)
    alb = np.zeros((S, S, 3), dtype=np.float32)
    alb[..., 0] = tone * (0.74 + 0.12 * warm)
    alb[..., 1] = tone * (0.68 + 0.04 * warm)
    alb[..., 2] = tone * (0.53 - 0.06 * warm)
    alb *= (1.0 - 0.58 * crev[..., None])
    alb += (grain * 0.018 + fine * 0.02)[..., None]
    save_rgb("gravel_albedo.png", alb)

    height = np.clip(stones + 0.05 * norm01(fine), 0, 1)
    save_normal("gravel_normal.png", height, 7.5)
    rough = np.clip(0.97 - 0.07 * smoothstep(0.6, 1.0, stones), 0.82, 0.99)
    ao = np.clip(1.0 - 0.62 * crev, 0.3, 1.0)
    save_rgb("gravel_orm.png", pack_orm(ao, rough, 0.0))


# ---------------------------------------------------------------------------
# 6. carbon fibre (512): 2x2 twill weave
# ---------------------------------------------------------------------------
def gen_carbon():
    S = 512
    rng = np.random.default_rng(2023)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    cells = 16
    cw = S / cells
    u = x / cw
    v = y / cw
    iu = np.floor(u).astype(np.int32)
    iv = np.floor(v).astype(np.int32)
    warp = ((iu + iv) % 4) < 2
    cu = u - iu - 0.5
    cv = v - iv - 0.5
    # rounded tow cross-section
    tow_v = np.sqrt(np.clip(1.0 - (2.0 * cu) ** 2, 0.0, 1.0))  # horizontal fibre profile
    tow_h = np.sqrt(np.clip(1.0 - (2.0 * cv) ** 2, 0.0, 1.0))
    fibre_h = spectral_noise(S, rng, 22, 0.6)   # streaks along X
    fibre_v = spectral_noise(S, rng, 0.6, 22)   # streaks along Y
    tone = np.where(warp, 0.25 + 0.75 * tow_v * (1.0 + 0.14 * fibre_h),
                    0.18 + 0.58 * tow_h * (1.0 + 0.14 * fibre_v))
    tone = np.clip(tone, 0.0, 1.25)
    alb = np.zeros((S, S, 3), dtype=np.float32)
    alb[..., 0] = 0.075 * tone + 0.010
    alb[..., 1] = 0.082 * tone + 0.011
    alb[..., 2] = 0.105 * tone + 0.016
    # subtle resin sheen variance
    alb += (0.012 * spectral_noise(S, rng, 40, 40))[..., None]
    save_rgb("carbon_albedo.png", alb)

    height = np.clip(tone * 0.72, 0, 1)
    save_normal("carbon_normal.png", height, 5.0)
    rough = np.clip(0.30 + 0.10 * (1 - tone) + 0.025 * spectral_noise(S, rng, 18, 18), 0.16, 0.55)
    ao = np.clip(0.60 + 0.40 * norm01(tone), 0.4, 1.0)
    save_rgb("carbon_orm.png", pack_orm(ao, rough, 0.22))


# ---------------------------------------------------------------------------
# 7. metal / wheel alloy (512): brushed aluminium
# ---------------------------------------------------------------------------
def gen_metal():
    S = 512
    rng = np.random.default_rng(8080)
    brush = spectral_noise(S, rng, 30, 0.6)
    brush2 = spectral_noise(S, rng, 90, 1.3)
    mott = spectral_noise(S, rng, 36, 36)
    grain = rng.standard_normal((S, S)).astype(np.float32)
    lum = 0.70 + 0.075 * brush + 0.04 * brush2 + 0.035 * mott + 0.012 * grain
    alb = np.stack([lum * 0.96, lum * 0.975, lum * 1.0], axis=-1)
    save_rgb("metal_albedo.png", alb)
    height = np.clip(0.55 * norm01(brush) + 0.3 * norm01(brush2) + 0.15 * norm01(mott), 0, 1)
    save_normal("metal_normal.png", height, 1.8)
    rough = np.clip(0.34 + 0.07 * brush + 0.05 * mott + 0.05 * brush2, 0.18, 0.58)
    save_rgb("metal_orm.png", pack_orm(np.clip(0.9 + 0.08 * brush, 0.7, 1.0), rough, 0.92))


# ---------------------------------------------------------------------------
# 8. tyre rubber (512): slick tread with wear band and fine grain
# ---------------------------------------------------------------------------
def gen_tire():
    S = 512
    rng = np.random.default_rng(1907)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    grain = rng.standard_normal((S, S)).astype(np.float32)
    fine = spectral_noise(S, rng, 0.8, 0.8)
    macro = spectral_noise(S, rng, 42, 42)
    # circumferential grooves along X (v is around the tyre circumference when mapped on a torus)
    groove = np.exp(-0.5 * (((y - 128) / 5.0) ** 2)) + np.exp(-0.5 * (((y - 384) / 5.0) ** 2))
    shoulder = np.exp(-0.5 * (((y - 0) / 12.0) ** 2)) + np.exp(-0.5 * (((y - 512) / 12.0) ** 2))
    tread_wear = smoothstep(0.15, 1.0, spectral_noise(S, rng, 55, 22))
    lum = 0.095 + 0.012 * macro + 0.012 * fine + 0.006 * grain + 0.022 * tread_wear - 0.045 * groove + 0.02 * shoulder
    alb = np.stack([lum * 0.96, lum * 0.97, lum * 1.03], axis=-1)
    save_rgb("tire_albedo.png", alb)
    height = np.clip(0.45 * norm01(fine) + 0.25 * norm01(macro) + 0.3 * (1 - groove * 0.8), 0, 1)
    save_normal("tire_normal.png", height, 3.4)
    rough = np.clip(0.88 - 0.11 * tread_wear + 0.05 * groove + 0.03 * fine, 0.6, 0.99)
    ao = np.clip(1.0 - 0.30 * groove, 0.6, 1.0)
    save_rgb("tire_orm.png", pack_orm(ao, rough, 0.0))


# ---------------------------------------------------------------------------
# 9. FX sprites (RGBA): smoke puff, radial glow
# ---------------------------------------------------------------------------
def gen_fx():
    S = 128
    rng = np.random.default_rng(5150)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    cx = (x - (S - 1) * 0.5) / (S * 0.5)
    cy = (y - (S - 1) * 0.5) / (S * 0.5)
    r = np.sqrt(cx * cx + cy * cy)
    ang = np.arctan2(cy, cx)
    # soft cloud: radial falloff perturbed by low-frequency noise in polar-ish coords
    n1 = spectral_noise(S, rng, 9, 9)
    n2 = spectral_noise(S, rng, 4, 4)
    edge = 0.62 + 0.16 * n1 + 0.07 * n2
    alpha = smoothstep(edge + 0.30, edge - 0.18, r) * (0.72 + 0.28 * norm01(n2))
    alpha *= smoothstep(1.0, 0.82, r)
    shade = 0.78 + 0.22 * smoothstep(-0.6, 0.7, -cy * 0.8 + 0.4 * n1)
    smoke = np.zeros((S, S, 4), dtype=np.float32)
    smoke[..., 0] = shade
    smoke[..., 1] = shade
    smoke[..., 2] = shade * 1.03
    smoke[..., 3] = np.clip(alpha, 0.0, 1.0)
    save_rgba("fx_smoke.png", smoke)

    # soft additive glow (used for tail/brake/head lights, flames, brake discs)
    a = np.exp(-(r / 0.34) ** 2) * 0.85 + np.exp(-(r / 0.12) ** 2) * 0.6
    a *= smoothstep(1.0, 0.72, r)
    glow = np.zeros((S, S, 4), dtype=np.float32)
    glow[..., :3] = 1.0
    glow[..., 3] = np.clip(a, 0.0, 1.0)
    save_rgba("fx_glow.png", glow)

    # rain streak / spark soft line
    streak = np.zeros((64, 16, 4), dtype=np.float32)
    yy, xx = np.mgrid[0:64, 0:16].astype(np.float32)
    sx = (xx - 7.5) / 2.0
    sy = (yy - 31.5) / 31.0
    sa = np.exp(-0.5 * sx * sx) * np.clip(1.0 - sy * sy, 0.0, 1.0) ** 0.7
    streak[..., :3] = 1.0
    streak[..., 3] = np.clip(sa, 0.0, 1.0)
    save_rgba("fx_streak.png", streak)


def main():
    only = set(sys.argv[1:])
    jobs = [
        ("asphalt", gen_asphalt),
        ("grass", gen_grass),
        ("concrete", gen_concrete),
        ("kerb", gen_kerb),
        ("gravel", gen_gravel),
        ("carbon", gen_carbon),
        ("metal", gen_metal),
        ("tire", gen_tire),
        ("fx", gen_fx),
    ]
    print(f"Flyby texture generator -> {OUT}")
    for name, fn in jobs:
        if only and name not in only:
            continue
        print(f"[{name}]")
        fn()
    print("done.")


if __name__ == "__main__":
    main()
