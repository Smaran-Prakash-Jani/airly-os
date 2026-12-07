"""The Vanguard icon shape: a squircle (superellipse), the smooth rounded square app icons sit in.

    from squircle import squircle_path
    squircle_path(x, y, size)  -> SVG path data
"""
import math


def squircle_path(x: float, y: float, size: float, exponent: float = 5.0, points: int = 96) -> str:
    """SVG path for a superellipse |u|^n + |v|^n = 1 filling the square (x, y, size, size)."""
    half = size / 2
    cx, cy = x + half, y + half
    parts = []
    for i in range(points):
        t = 2 * math.pi * i / points
        c, s = math.cos(t), math.sin(t)
        u = math.copysign(abs(c) ** (2 / exponent), c)
        v = math.copysign(abs(s) ** (2 / exponent), s)
        parts.append(f"{cx + half * u:.2f},{cy + half * v:.2f}")
    return "M" + " L".join(parts) + " Z"


if __name__ == "__main__":
    import sys
    from pathlib import Path

    # Launchpad: a deep blue tile with a three-by-three grid of app tiles.
    shape = squircle_path(10, 10, 108)
    tiles = []
    for row in range(3):
        for col in range(3):
            opacity = 0.95 - 0.12 * ((row + col) % 3)
            tiles.append(
                f'<rect x="{33 + col * 22}" y="{33 + row * 22}" width="18" height="18" rx="5.5" '
                f'fill="#fff" fill-opacity="{opacity:.2f}"/>'
            )
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#5B8CFF"/>
      <stop offset="1" stop-color="#3554E0"/>
    </linearGradient>
    <linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity="0.28"/>
      <stop offset="0.5" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
  </defs>
  <path d="{shape}" fill="url(#bg)"/>
  <path d="{shape}" fill="url(#sheen)"/>
  {chr(10).join("  " + t for t in tiles).strip()}
</svg>
'''
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "vanguard-launchpad.svg")
    out.write_text(svg)
    print(f"wrote {out}")
