#!/usr/bin/env python3
"""Renders the Airly wallpapers at every shipped size, light and dark.

    python3 branding/wallpapers.py [out_dir] [--preview] [--only Name,Name]

Each wallpaper is a pure function of screen position (in units of screen height, centred), so every
size is drawn directly at full resolution instead of being scaled from one master. Rendering runs in
horizontal strips to keep memory small. Output: <out>/usr/share/wallpapers/Airly<Name>/...
Needs numpy and Pillow.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

SIZES = [(5120, 3200), (5120, 2880), (3840, 2400), (3840, 2160), (2560, 1600), (1920, 1080)]
STRIP = 256


def hexrgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], dtype=np.float32)


def mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return a * (1 - t) + b * t


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def gauss(x, s):
    return np.exp(-0.5 * (x / s) ** 2)


def flow(X, Y, seed, scale=1.0, octaves=4):
    """Smooth, organic noise in [-1, 1] built from rotated sine waves (resolution independent)."""
    rng = np.random.default_rng(seed)
    total = np.zeros_like(X)
    amp, freq, norm = 1.0, 1.6 * scale, 0.0
    for _ in range(octaves):
        for _ in range(3):
            a = rng.uniform(0, np.pi)
            p = rng.uniform(0, 2 * np.pi)
            warp = 0.35 * np.sin(freq * 0.7 * (X * np.sin(a) - Y * np.cos(a)) + p * 1.7)
            total += amp * np.sin(freq * (X * np.cos(a) + Y * np.sin(a)) + p + warp)
            norm += amp
        amp *= 0.55
        freq *= 2.03
    return total / norm


# ---------------------------------------------------------------------------------------------------
# Wallpapers. Each returns RGB in [0, 1] for coordinates X (−aspect/2..aspect/2) and Y (−0.5..0.5).


def tide(X, Y, dark):
    """A deep blue sheet of glass sweeping across a misty field, with a lit edge."""
    # The wave: an S-curve from the top towards the left edge.
    curve = -0.04 - 0.62 * X + 0.16 * np.sin(2.4 * X + 0.5)
    slope = -0.62 + 0.16 * 2.4 * np.cos(2.4 * X + 0.5)
    d = (Y - curve) / np.sqrt(1 + slope ** 2)  # signed distance; negative = above the wave

    warp = flow(X, Y, 11, 0.8, 3)
    if dark:
        sheet_a, sheet_b = hexrgb("#0a1a52"), hexrgb("#2457d8")
        mist_a, mist_b, mist_c = hexrgb("#0d1424"), hexrgb("#1d2d4d"), hexrgb("#3a557f")
        rim = hexrgb("#bcd6ff")
    else:
        sheet_a, sheet_b = hexrgb("#1d47c9"), hexrgb("#5d97f8")
        mist_a, mist_b, mist_c = hexrgb("#e6ecef"), hexrgb("#a9c0d6"), hexrgb("#5f86bd")
        rim = hexrgb("#ffffff")

    # Above the wave: silk-like streaks that follow the curve.
    streak = 0.5 + 0.5 * np.sin(d * 26 + 2.2 * warp + 1.3 * np.sin(X * 3.1))
    depth = smooth(0.0, -0.7, d)
    sheet = mix(sheet_b, sheet_a, depth * 0.85 + 0.15 * streak)
    sheet = sheet + (0.06 if not dark else 0.04) * (streak - 0.5)[..., None] * (1 - depth)[..., None]
    # The sheet's thick, glassy edge: brighter just above the rim.
    lens = gauss(d + 0.018, 0.03)
    sheet = mix(sheet, sheet_b * 1.15 + 0.08, lens * 0.6)

    # Below the wave: soft mist that deepens towards the bottom right.
    m = smooth(-0.1, 0.9, d + 0.25 * X + 0.1 * warp)
    mist = mix(mist_a, mist_b, smooth(0.0, 0.45, m))
    mist = mix(mist, mist_c, smooth(0.35, 1.0, m))
    glow = gauss(np.hypot(X + 0.05, Y - 0.12), 0.32)
    mist = mix(mist, mist_a * 1.04, glow * 0.5)

    # A second, smaller wave in the bottom-right corner.
    c2 = 0.58 - 0.9 * (X - 0.55) ** 2 - 0.35 * (X - 0.55)
    d2 = (Y - c2)
    corner = smooth(0.0, 0.05, d2) * smooth(0.2, 0.55, X)
    mist = mix(mist, mix(sheet_b, sheet_a, smooth(0.0, 0.25, d2)), corner)
    mist = mix(mist, rim, gauss(d2, 0.004) * smooth(0.25, 0.6, X) * 0.85)

    img = np.where((d < 0)[..., None], sheet, mist)
    # Lit rim and its shadow make the sheet look raised.
    img = mix(img, rim, gauss(d + 0.0025, 0.0028) * 0.95)
    img = mix(img, rim, gauss(d + 0.004, 0.02) * (0.25 if not dark else 0.18))
    img = img * (1 - 0.18 * gauss(d - 0.012, 0.012))[..., None]
    return img


def bloom(X, Y, dark):
    """Soft warm orbs of light in plum and peach, like a lens slightly out of focus."""
    if dark:
        base_a, base_b, base_c = hexrgb("#2b0f25"), hexrgb("#55203f"), hexrgb("#8e3b58")
        orbs = [("#f2c08f", 0.95), ("#c9643f", 0.85), ("#e8b4a0", 0.5)]
    else:
        base_a, base_b, base_c = hexrgb("#f7e4dc"), hexrgb("#e9b4bd"), hexrgb("#c97b98")
        orbs = [("#ffd7b0", 0.95), ("#f28d6b", 0.8), ("#fff3e8", 0.7)]
    w = flow(X, Y, 23, 0.6, 3)
    t = smooth(-0.7, 0.7, X * 0.55 + Y * 0.9 + 0.25 * w)
    img = mix(base_c, base_b, smooth(0.0, 0.55, t))
    img = mix(img, base_a, smooth(0.45, 1.0, t))
    spots = [(0.56, -0.34, 0.33), (-0.62, 0.42, 0.40), (0.05, 0.12, 0.13)]
    for (cx, cy, r), (col, a) in zip(spots, orbs):
        dist = np.hypot(X - cx, Y - cy)
        body = 1 - smooth(r * 0.35, r * 1.15, dist)          # soft, defocused edge
        shade = smooth(-r, r, (X - cx) * 0.55 + (Y - cy) * 0.85)  # lit from the top left
        c = hexrgb(col)
        img = mix(img, mix(np.minimum(c * 1.1, 1), c * 0.78, shade), body * a)
    return img


def grove(X, Y, dark):
    """Out-of-focus leaves in soft green light."""
    if dark:
        base_a, base_b, light = hexrgb("#06140c"), hexrgb("#163d24"), hexrgb("#a6d88a")
        leaf_near, leaf_far = hexrgb("#0b2615"), hexrgb("#2f6b3d")
    else:
        base_a, base_b, light = hexrgb("#eef5e4"), hexrgb("#9cc58f"), hexrgb("#fbfff2")
        leaf_near, leaf_far = hexrgb("#4f8a55"), hexrgb("#8fbf86")
    w = flow(X, Y, 37, 0.8, 3)
    img = mix(base_b, base_a, smooth(-0.6, 0.7, -Y * 0.9 + X * 0.3 + 0.35 * w))
    # Light leaking through from the top right.
    img = mix(img, light, gauss(np.hypot(X - 0.55, Y + 0.45), 0.35) * 0.55)
    rng = np.random.default_rng(9)
    leaves = []
    for _ in range(16):
        leaves.append((rng.uniform(-0.95, 0.95), rng.uniform(-0.55, 0.6), rng.uniform(0, np.pi),
                       rng.uniform(0.18, 0.42), rng.uniform(0.05, 0.11), rng.uniform(0, 1)))
    for cx, cy, a, length, width, depth in sorted(leaves, key=lambda l: l[5]):
        u = (X - cx) * np.cos(a) + (Y - cy) * np.sin(a)
        v = -(X - cx) * np.sin(a) + (Y - cy) * np.cos(a)
        half = width * np.clip(1 - (u / length) ** 2, 0, 1)   # pointed at both ends
        blur = 0.012 + 0.05 * (1 - depth)                      # far leaves are softer
        inside = 1 - smooth(-blur, blur, np.abs(v) - half)
        inside *= 1 - smooth(length * 0.9, length * 1.05, np.abs(u))
        colour = mix(leaf_far, leaf_near, np.full_like(X, depth))
        vein = gauss(v, 0.003 + 0.004 * (1 - depth)) * inside * (0.25 * depth)
        vein *= 1 - smooth(length * 0.55, length * 0.85, np.abs(u))
        img = mix(img, colour, inside * (0.55 + 0.4 * depth))
        img = mix(img, light, vein)
    # Bokeh.
    for cx, cy, r in zip(rng.uniform(-0.9, 0.9, 12), rng.uniform(-0.5, 0.5, 12), rng.uniform(0.015, 0.05, 12)):
        dist = np.hypot(X - cx, Y - cy)
        img = mix(img, light, (1 - smooth(r * 0.6, r, dist)) * (0.25 if dark else 0.35))
    return img


def aurora(X, Y, dark):
    """A grainy spectrum of colour drifting across the screen."""
    w1 = flow(X, Y, 51, 0.7, 4)
    w2 = flow(X + 0.4 * w1, Y - 0.3 * w1, 52, 0.9, 3)
    t = 0.5 + 0.45 * np.sin(1.4 * (X * 0.9 + Y * 0.5) + 2.2 * w2)
    stops = (["#ff7a3d", "#ff4f8b", "#9b6bff", "#38b6ff", "#4fe3c1", "#f9e45b"] if not dark
             else ["#b0371a", "#9c1d55", "#4a2bb0", "#0f5fa8", "#0f8a74", "#a38b16"])
    cols = np.stack([hexrgb(c) for c in stops])
    pos = t * (len(stops) - 1)
    i = np.clip(np.floor(pos).astype(int), 0, len(stops) - 2)
    f = smooth(0, 1, pos - i)
    img = cols[i] * (1 - f[..., None]) + cols[i + 1] * f[..., None]
    # Wash out towards the bottom right like light through fog.
    fog = smooth(-0.2, 0.9, X * 0.6 + Y * 0.7 + 0.2 * w1)
    paper = hexrgb("#f2eeee") if not dark else hexrgb("#0c0b12")
    img = mix(img, paper, fog * 0.75)
    return img


def ridge(X, seed, scale, amp):
    """A ridgeline's height along X: rolling, with smaller bumps on the larger ones."""
    rng = np.random.default_rng(seed)
    h = np.zeros_like(X)
    f, a = scale, amp
    for _ in range(4):
        h += a * np.sin(f * X + rng.uniform(0, 2 * np.pi))
        f *= 2.1
        a *= 0.42
    return h


def hills(X, Y, dark):
    """Rolling hills fading into haze under a low sun, layer behind layer."""
    if dark:
        sky_top, sky_low, sun = hexrgb("#0b1230"), hexrgb("#3a3d78"), hexrgb("#c9b8ff")
        near, far, haze = hexrgb("#0a1628"), hexrgb("#33406e"), hexrgb("#5a5b96")
    else:
        sky_top, sky_low, sun = hexrgb("#9fc3e8"), hexrgb("#ffd9b8"), hexrgb("#fff4dc")
        near, far, haze = hexrgb("#2f5d50"), hexrgb("#9db8b0"), hexrgb("#f3dcc6")
    sx, sy = 0.32, -0.08
    sky = mix(sky_top, sky_low, smooth(-0.55, 0.15, Y))
    glow = gauss(np.hypot(X - sx, (Y - sy) * 1.3), 0.22)
    img = mix(sky, sun, glow * 0.75)
    img = mix(img, sun * 1.02, gauss(np.hypot(X - sx, Y - sy), 0.035) * (0.85 if not dark else 0.95))
    layers = 6
    for k in range(layers):
        t = k / (layers - 1)  # 0 far, 1 near
        base = -0.02 + 0.5 * t ** 1.3
        line = base + ridge(X, 100 + k, 2.2 + 1.8 * t, 0.035 + 0.03 * t)
        colour = mix(far, near, np.full_like(X, t ** 0.9))
        colour = mix(colour, haze, np.full_like(X, (1 - t) * 0.35))
        # Light catching the tops, a little mist pooling in each valley.
        below = Y - line
        body = mix(colour * (1.08 if not dark else 1.15), colour * 0.9, smooth(0.0, 0.18, below))
        body = mix(body, haze, gauss(below - 0.12 - 0.05 * t, 0.06) * 0.18 * (1 - t))
        inside = smooth(-0.0015, 0.0015, below)
        img = mix(img, body, inside)
        img = mix(img, sun, gauss(below, 0.002) * glow * (0.5 + 0.3 * t) * 0.6)
    return img


def dune(X, Y, dark):
    """Sand dunes towards the horizon: long gentle faces in the light, steep faces in shade, and a
    sharp crest between them."""
    if dark:
        sky_a, sky_b = hexrgb("#121734"), hexrgb("#4b3f72")
        lit, shade, haze = hexrgb("#9a8ac4"), hexrgb("#2a2350"), hexrgb("#5d5288")
    else:
        sky_a, sky_b = hexrgb("#a9cdeb"), hexrgb("#fbe2c6")
        lit, shade, haze = hexrgb("#f6c48e"), hexrgb("#b9613b"), hexrgb("#f7dcc0")
    horizon = -0.12
    img = mix(sky_a, sky_b, smooth(-0.5, horizon, Y))
    below = np.maximum(Y - horizon, 1e-3)
    depth = 1 / below  # far away near the horizon
    w = flow(X, Y, 61, 0.9, 3)
    u = 0.3 * depth + 0.3 * X + 0.55 * w + 0.3 * np.sin(3.1 * X + 0.8) + 0.12 * np.sin(7.3 * X + 2.0)
    t = u - np.floor(u)  # 0..1 across one dune: a long rise to the crest at 0.72, a steep drop
    crest = 0.72
    rise = smooth(0.0, 0.1, t) * (t < crest)
    face = mix(shade * 1.08, mix(lit * 0.9, lit * 1.08, t / crest), rise)
    # Just behind the crest the slip face is darkest; it brightens towards the next trough.
    slip = t >= crest
    face = np.where(slip[..., None], mix(shade * 0.82, shade * 1.05, (t - crest) / (1 - crest)), face)
    # Wind ripples on the sunny faces, finer with distance.
    ripple = np.sin(95 * u + 5 * w + 9 * X)
    face = face * (1 + 0.018 * ripple * (~slip))[..., None]
    # A bright edge along each crest.
    edge = gauss(t - crest, 0.006 * np.clip(depth / 6, 0.4, 3))
    face = mix(face, np.minimum(lit * 1.18, 1), edge * 0.5)
    # Haze towards the horizon.
    face = mix(face, haze, smooth(0.25, 0.0, below) * 0.75)
    return np.where((Y > horizon)[..., None], face, img)


def ribbon(X, Y, dark):
    """Ribbons of liquid glass folding through soft light."""
    if dark:
        bg_a, bg_b = hexrgb("#0b0a1e"), hexrgb("#1e1240")
        bands = ["#5b3bd6", "#1fa7c9", "#c2408f"]
        shine = hexrgb("#d9e6ff")
    else:
        bg_a, bg_b = hexrgb("#f4f1fb"), hexrgb("#dfe6fb")
        bands = ["#7a6cff", "#47c6e8", "#ff86b8"]
        shine = hexrgb("#ffffff")
    w = flow(X, Y, 81, 0.5, 2)
    img = mix(bg_a, bg_b, smooth(-0.6, 0.6, X * 0.4 - Y * 0.8 + 0.2 * w))
    specs = [(0.18, 1.7, 0.2, 0.0, 0.11), (-0.02, 1.3, 0.26, 1.7, 0.09), (-0.2, 2.1, 0.15, 3.1, 0.07)]
    for (base, f, amp, phase, width), col in zip(specs, bands):
        c = hexrgb(col)
        centre = base + amp * np.sin(f * X + phase) + 0.03 * w
        twist = np.cos(1.3 * f * X + phase * 0.7)  # the ribbon turning: wider and narrower
        half = width * (0.55 + 0.45 * np.abs(twist))
        v = (Y - centre) / np.maximum(half, 1e-4)  # -1..1 across the ribbon
        inside = 1 - smooth(0.96, 1.0, np.abs(v))
        # Glass: clear in the middle, deeper colour at the edges, a sheen along one side.
        body = mix(c * 1.12, c * 0.7, np.abs(v) ** 1.6)
        body = mix(body, shine, gauss(v + 0.45 * twist, 0.16) * 0.55)
        body = mix(body, shine, gauss(np.abs(v) - 0.97, 0.025) * 0.8)  # lit rims
        img = mix(img, body, inside * 0.82)
        # A soft shadow below each ribbon.
        img = img * (1 - 0.12 * gauss(v - 1.35, 0.35) * (1 - inside))[..., None]
    return img


def lagoon(X, Y, dark):
    """A lagoon from above: turquoise shallows, a curve of sand and foam, deep water beyond."""
    if dark:
        deep, shallow, sand, foam = hexrgb("#03142b"), hexrgb("#0b5c74"), hexrgb("#2b2a3a"), hexrgb("#7ff0ff")
    else:
        deep, shallow, sand, foam = hexrgb("#0c4f8f"), hexrgb("#43d2d0"), hexrgb("#f3e3c4"), hexrgb("#ffffff")
    w = flow(X, Y, 91, 1.0, 4)
    shore = 0.12 - 0.45 * X + 0.22 * np.sin(2.2 * X + 0.4) + 0.05 * w  # sand to the lower right
    d = Y - shore  # negative: water
    water_depth = smooth(0.0, -0.75, d + 0.05 * w)
    water = mix(shallow, deep, water_depth ** 0.8)
    # Light dancing on the sand under the shallows.
    caustic = np.abs(flow(X * 3, Y * 3, 92, 1.2, 2)) ** 0.35
    water = mix(water, foam, (1 - caustic) * (1 - water_depth) * (0.16 if not dark else 0.12))
    beach = mix(sand, sand * 0.88, smooth(0.0, 0.5, d))
    img = np.where((d < 0)[..., None], water, beach)
    # Wet sand and lines of foam following the shore.
    img = mix(img, sand * 0.8 + shallow * 0.2, gauss(d - 0.006, 0.008) * 0.6)
    for k, (off, width, a) in enumerate(((0.0, 0.004, 0.95), (-0.035, 0.003, 0.55), (-0.075, 0.0025, 0.35))):
        wobble = 0.006 * np.sin(18 * X + 3 * k + 4 * w)
        img = mix(img, foam, gauss(d - off - wobble, width) * a * (1.0 if not dark else 0.9))
    if dark:
        img = mix(img, foam, gauss(d, 0.03) * 0.12)  # the foam's glow at night
    return img


def peaks(X, Y, dark):
    """Snowy peaks against the sky: morning light, or a night full of stars."""
    if dark:
        sky_top, sky_low = hexrgb("#050816"), hexrgb("#1b2450")
        rock_far, rock_near, snow = hexrgb("#222b52"), hexrgb("#0b1022"), hexrgb("#a9bcef")
    else:
        sky_top, sky_low = hexrgb("#5f9fe0"), hexrgb("#f6dcc7")
        rock_far, rock_near, snow = hexrgb("#8193b8"), hexrgb("#3a4766"), hexrgb("#ffffff")
    img = mix(sky_top, sky_low, smooth(-0.5, 0.2, Y))
    if dark:
        # Stars: one in some cells of a fine grid, each at its own place and brightness.
        cell = 0.012
        gx, gy = np.floor(X / cell), np.floor(Y / cell)
        h = np.sin(gx * 127.1 + gy * 311.7) * 43758.5453
        h = h - np.floor(h)
        h2 = np.sin(gx * 269.5 + gy * 183.3) * 43758.5453
        h2 = h2 - np.floor(h2)
        sx = (gx + 0.2 + 0.6 * h) * cell
        sy = (gy + 0.2 + 0.6 * h2) * cell
        star = gauss(np.hypot(X - sx, Y - sy), 0.0007) * (h > 0.7) * (0.4 + 0.6 * h2)
        img = mix(img, hexrgb("#ffffff"), star * smooth(0.25, -0.3, Y))
        img = mix(img, hexrgb("#6f7fd8"), gauss(np.hypot(X + 0.4, Y + 0.25), 0.4) * 0.12)
    for k, (base, scale, amp, seed) in enumerate(((0.06, 2.6, 0.2, 201), (0.24, 3.6, 0.13, 202))):
        rng = np.random.default_rng(seed)
        phases = rng.uniform(0, 6.28, 10)
        # The skyline: ridged, so the tops are sharp.
        line = np.full_like(X, base)
        f, a = scale, amp
        for i in range(5):
            line -= a * (1 - np.abs(np.sin(f * X + phases[i])))
            f *= 2.2
            a *= 0.45
        below = Y - line
        # Spurs running down from the tops, left and right; the light comes from the left, so the
        # faces turned that way are lit and the edge between is sharp.
        slope = np.zeros_like(X)
        f, a = scale * 2.0, 1.0
        for i in range(4):
            lean = 0.7 if i % 2 == 0 else -0.7
            u = f * (X + lean * below) + phases[5 + i]
            slope += a * -np.sign(np.sin(u)) * np.cos(u)
            f *= 2.1
            a *= 0.5
        lit = smooth(0.15, -0.15, slope)
        rock = mix(rock_far, rock_near, np.full_like(X, float(k)))
        face = mix(rock * 0.78, rock * 1.25, lit)
        # Snow on the high slopes: more on the lit faces, thinning lower down.
        high = smooth(0.0, -0.14, line)
        cap = smooth(0.05 + 0.08 * lit, 0.0, below) * high
        face = mix(face, mix(snow * 0.7, snow, lit), np.clip(cap * 1.4, 0, 1))
        face = mix(face, sky_low, np.full_like(X, 0.28 * (1 - k)))
        img = mix(img, face, smooth(-0.0012, 0.0012, below))
    # Mist at the foot of the mountains.
    img = mix(img, sky_low, smooth(0.12, 0.5, Y) * 0.45)
    return img


WALLPAPERS = {
    "Tide": (tide, "A deep blue sheet of glass sweeping across a misty field."),
    "Bloom": (bloom, "Warm orbs of light in plum and peach."),
    "Grove": (grove, "Soft green light through leaves."),
    "Aurora": (aurora, "A grainy spectrum of colour drifting through fog."),
    "Hills": (hills, "Rolling hills fading into haze under a low sun."),
    "Dune": (dune, "Sand dunes with sharp crests, one face lit and one in shade."),
    "Ribbon": (ribbon, "Ribbons of liquid glass folding through soft light."),
    "Lagoon": (lagoon, "A lagoon from above: turquoise shallows, sand and foam."),
    "Peaks": (peaks, "Snowy peaks in morning light, or under a night full of stars."),
}


GRAIN = {"Bloom": 3.5, "Aurora": 5.0, "Dune": 2.4}


def render(fn, w, h, dark, grain=1.4):
    rng = np.random.default_rng(w * 7 + h)
    rows = []
    xs = (np.arange(w, dtype=np.float32) + 0.5 - w / 2) / h
    for y0 in range(0, h, STRIP):
        ys = (np.arange(y0, min(h, y0 + STRIP), dtype=np.float32) + 0.5 - h / 2) / h
        X, Y = np.meshgrid(xs, ys)
        rgb = np.clip(fn(X, Y, dark), 0, 1) * 255
        rgb += rng.normal(0, grain, rgb.shape).astype(np.float32)  # dither: no banding
        rows.append(np.clip(rgb + 0.5, 0, 255).astype(np.uint8))
    return Image.fromarray(np.concatenate(rows))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else "system_files"
    preview = "--preview" in sys.argv
    sizes = [(1600, 1000)] if preview else SIZES
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(WALLPAPERS)
    for name, (fn, description) in WALLPAPERS.items():
        if name not in only:
            continue
        root = os.path.join(out, "usr/share/wallpapers", f"Airly{name}")
        for dark, sub in ((False, "images"), (True, "images_dark")):
            os.makedirs(os.path.join(root, "contents", sub), exist_ok=True)
            for w, h in sizes:
                im = render(fn, w, h, dark, GRAIN.get(name, 1.4) * max(1.0, w / 2560) ** 0.5)
                im.save(os.path.join(root, "contents", sub, f"{w}x{h}.jpg"), quality=90, subsampling=0, optimize=True)
                print(f"{name} {'dark' if dark else 'light'} {w}x{h}", flush=True)
        render(fn, 800, 500, False).resize((400, 250), Image.LANCZOS).save(os.path.join(root, "contents/screenshot.png"))
        with open(os.path.join(root, "metadata.json"), "w") as f:
            json.dump({"KPlugin": {"Authors": [{"Name": "Airly OS"}], "Description": description,
                                   "Id": f"Airly{name}", "License": "CC-BY-SA-4.0", "Name": f"Airly {name}"}},
                      f, indent=4)
            f.write("\n")


if __name__ == "__main__":
    main()
