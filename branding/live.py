#!/usr/bin/env python3
"""Renders the Airly Live wallpapers: the Airly wallpapers moving, as seamless video loops.

    python3 branding/live.py <out_dir> [--preview] [--only Name,Name]

Every motion is periodic in the loop's length (coordinates drift around a circle, phases advance
by whole turns), so the last frame flows into the first. Frames are drawn with the same functions
of screen position as wallpapers.py and piped to ffmpeg as VP9 WebM (which Fedora's ffmpeg-free
decodes), with a JPEG of the first frame for while the video loads. Needs numpy, Pillow, ffmpeg.
"""
import os
import subprocess
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wallpapers import flow, gauss, hexrgb, mix, smooth, tide, aurora, ribbon, lagoon, peaks  # noqa: E402

W, H = 1920, 1080
FPS = 24
SECONDS = 16
TAU = 2 * np.pi


def drift(X, Y, t, r):
    """The coordinates moved around a small circle once per loop."""
    return X + r * np.cos(TAU * t), Y + r * np.sin(TAU * t)


def live_tide(X, Y, dark, t):
    # The sheet's silk streaks flow along it; light runs along its rim.
    Xd, Yd = drift(X, Y, t, 0.03)
    img = tide(Xd * 0.98 + 0.02 * X, Yd * 0.98 + 0.02 * Y, dark)
    curve = -0.04 - 0.62 * X + 0.16 * np.sin(2.4 * X + 0.5)
    slope = -0.62 + 0.16 * 2.4 * np.cos(2.4 * X + 0.5)
    d = (Y - curve) / np.sqrt(1 + slope ** 2)
    streak = 0.5 + 0.5 * np.sin(d * 26 - TAU * t * 2 + 1.3 * np.sin(X * 3.1 + TAU * t))
    img = img * (1 + 0.05 * (streak - 0.5) * smooth(0.0, -0.5, d))[..., None]
    glint_x = -1.4 + 2.8 * t  # off screen at both ends of the loop
    rim = hexrgb("#ffffff") if not dark else hexrgb("#d6e6ff")
    img = mix(img, rim, gauss(d + 0.003, 0.004) * gauss(X - glint_x, 0.18) * 0.8)
    return img


def live_aurora(X, Y, dark, t):
    Xd, Yd = drift(X, Y, t, 0.12)
    w1 = flow(Xd, Yd, 51, 0.7, 4)
    w2 = flow(X + 0.4 * w1, Y - 0.3 * w1, 52, 0.9, 3)
    phase = 0.5 + 0.45 * np.sin(1.4 * (X * 0.9 + Y * 0.5) + 2.2 * w2 + TAU * t)
    stops = (["#ff7a3d", "#ff4f8b", "#9b6bff", "#38b6ff", "#4fe3c1", "#f9e45b"] if not dark
             else ["#b0371a", "#9c1d55", "#4a2bb0", "#0f5fa8", "#0f8a74", "#a38b16"])
    cols = np.stack([hexrgb(c) for c in stops])
    pos = phase * (len(stops) - 1)
    i = np.clip(np.floor(pos).astype(int), 0, len(stops) - 2)
    f = smooth(0, 1, pos - i)
    img = cols[i] * (1 - f[..., None]) + cols[i + 1] * f[..., None]
    fog = smooth(-0.2, 0.9, X * 0.6 + Y * 0.7 + 0.2 * w1)
    paper = hexrgb("#f2eeee") if not dark else hexrgb("#0c0b12")
    return mix(img, paper, fog * 0.75)


def live_ribbon(X, Y, dark, t):
    # The ribbons sway: the picture's x is shifted along a wave that turns once per loop.
    shift = 0.08 * np.sin(TAU * t + 1.7 * Y)
    return ribbon(X + shift, Y + 0.02 * np.sin(TAU * t + 2.1 * X), dark)


def live_lagoon(X, Y, dark, t):
    # The water washes up the sand and back; light dances in the shallows.
    wash = 0.012 * np.sin(TAU * t)
    return lagoon(X, Y - wash + 0.004 * np.sin(TAU * 2 * t + 9 * X), dark)


def live_peaks(X, Y, dark, t):
    img = peaks(X, Y, dark)
    if dark:
        # Stars twinkle, each at its own pace (whole turns per loop).
        cell = 0.012
        gx, gy = np.floor(X / cell), np.floor(Y / cell)
        h = np.sin(gx * 127.1 + gy * 311.7) * 43758.5453
        h = h - np.floor(h)
        h2 = np.sin(gx * 269.5 + gy * 183.3) * 43758.5453
        h2 = h2 - np.floor(h2)
        sx = (gx + 0.2 + 0.6 * h) * cell
        sy = (gy + 0.2 + 0.6 * h2) * cell
        twinkle = 0.5 + 0.5 * np.sin(TAU * (np.floor(h2 * 3) + 1) * t + h * 40)
        star = gauss(np.hypot(X - sx, Y - sy), 0.0007) * (h > 0.7) * (0.4 + 0.6 * h2)
        img = img * (1 - (star * (1 - twinkle) * smooth(0.25, -0.3, Y) * 0.7))[..., None]
    # Mist drifting along the foot of the mountains.
    Xd, _ = drift(X, Y, t, 0.25)
    mist = 0.5 + 0.5 * flow(Xd * 1.5, Y * 4, 301, 1.0, 2)
    tone = hexrgb("#1b2450") if dark else hexrgb("#f6dcc7")
    return mix(img, tone, smooth(0.05, 0.4, Y) * mist * 0.35)


SCENES = {
    # name: (function, dark, description)
    "Tide": (live_tide, False, "The Tide wallpaper, its glass flowing."),
    "TideDark": (live_tide, True, "The Tide wallpaper at night, its glass flowing."),
    "Aurora": (live_aurora, False, "Colour drifting through fog."),
    "Ribbon": (live_ribbon, True, "Ribbons of liquid glass swaying."),
    "Lagoon": (live_lagoon, False, "Water washing up a lagoon's shore."),
    "Peaks": (live_peaks, True, "Snowy peaks under twinkling stars, with mist drifting."),
}


def frame(fn, dark, t, w, h, rng):
    xs = (np.arange(w, dtype=np.float32) + 0.5 - w / 2) / h
    rows = []
    for y0 in range(0, h, 270):
        ys = (np.arange(y0, min(h, y0 + 270), dtype=np.float32) + 0.5 - h / 2) / h
        X, Y = np.meshgrid(xs, ys)
        rgb = np.clip(fn(X, Y, dark, t), 0, 1) * 255
        rgb += rng.normal(0, 1.1, rgb.shape).astype(np.float32)
        rows.append(np.clip(rgb + 0.5, 0, 255).astype(np.uint8))
    return np.concatenate(rows)


def main():
    out = sys.argv[1]
    preview = "--preview" in sys.argv
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(SCENES)
    w, h = (640, 360) if preview else (W, H)
    frames = FPS * (2 if preview else SECONDS)
    os.makedirs(out, exist_ok=True)
    for name in only:
        fn, dark, _ = SCENES[name]
        rng = np.random.default_rng(7)
        video = os.path.join(out, f"{name}.webm")
        encoder = subprocess.Popen(
            ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
             "-s", f"{w}x{h}", "-r", str(FPS), "-i", "-", "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "30",
             "-row-mt", "1", "-deadline", "good", "-cpu-used", "2", "-pix_fmt", "yuv420p", "-an", video],
            stdin=subprocess.PIPE)
        for i in range(frames):
            pixels = frame(fn, dark, i / frames, w, h, rng)
            if i == 0:
                from PIL import Image
                Image.fromarray(pixels).save(os.path.join(out, f"{name}.jpg"), quality=90)
            encoder.stdin.write(pixels.tobytes())
            if i % FPS == 0:
                print(f"{name} {i}/{frames}", flush=True)
        encoder.stdin.close()
        if encoder.wait() != 0:
            raise SystemExit(f"ffmpeg failed for {name}")
        print(f"{name} done: {os.path.getsize(video) // 1024} KiB", flush=True)


if __name__ == "__main__":
    main()
