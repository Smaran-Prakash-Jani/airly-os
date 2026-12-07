#!/usr/bin/env python3
"""Renders the Vanguard wallpapers at every shipped size, light and dark.

    python3 branding/wallpapers.py [out_dir] [--preview]

Each wallpaper is a pure function of screen position (in units of screen height, centred), so every
size is drawn directly at full resolution instead of being scaled from one master. Rendering runs in
horizontal strips to keep memory small. Output: <out>/usr/share/wallpapers/Vanguard<Name>/...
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


WALLPAPERS = {
    "Tide": (tide, "A deep blue sheet of glass sweeping across a misty field."),
    "Bloom": (bloom, "Warm orbs of light in plum and peach."),
    "Grove": (grove, "Soft green light through leaves."),
    "Aurora": (aurora, "A grainy spectrum of colour drifting through fog."),
}


GRAIN = {"Bloom": 3.5, "Aurora": 5.0}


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
    for name, (fn, description) in WALLPAPERS.items():
        root = os.path.join(out, "usr/share/wallpapers", f"Vanguard{name}")
        for dark, sub in ((False, "images"), (True, "images_dark")):
            os.makedirs(os.path.join(root, "contents", sub), exist_ok=True)
            for w, h in sizes:
                im = render(fn, w, h, dark, GRAIN.get(name, 1.4) * max(1.0, w / 2560) ** 0.5)
                im.save(os.path.join(root, "contents", sub, f"{w}x{h}.jpg"), quality=90, subsampling=0, optimize=True)
                print(f"{name} {'dark' if dark else 'light'} {w}x{h}", flush=True)
        render(fn, 800, 500, False).resize((400, 250), Image.LANCZOS).save(os.path.join(root, "contents/screenshot.png"))
        with open(os.path.join(root, "metadata.json"), "w") as f:
            json.dump({"KPlugin": {"Authors": [{"Name": "Vanguard OS"}], "Description": description,
                                   "Id": f"Vanguard{name}", "License": "CC-BY-SA-4.0", "Name": f"Vanguard {name}"}},
                      f, indent=4)
            f.write("\n")


if __name__ == "__main__":
    main()
