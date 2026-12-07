#!/usr/bin/python3
"""Draws the running cat of the menu bar's Runner widget: five symbolic frames of a gallop.

Our own drawing (a silhouette built from simple shapes), in the text colour of the theme so it
reads on light and dark menu bars. Writes runner-0.svg ... runner-4.svg into the given folder.

    runner_frames.py components/runner/package/contents/images
"""
import math
import sys
from pathlib import Path

W, H = 28, 18
STYLE = '<style id="current-color-scheme" type="text/css">.ColorScheme-Text { color: #232629; }</style>'

# One stride: (front upper, front lower, hind upper, hind lower) leg angles in degrees from straight
# down (positive points forward), how far the body rises, and the tail's swing.
FRAMES = [
    (38, 62, -38, -62, 0.0, 0.0),    # stretched out
    (12, 30, -14, -2, -0.7, 0.6),
    (-24, -6, 26, 44, -1.1, 1.0),    # legs gathered under the body
    (-6, 12, 8, 26, -0.6, 0.4),
    (26, 48, -26, -40, -0.2, -0.4),
]


def leg(x: float, y: float, upper: float, lower: float, length: float = 3.4) -> str:
    """Two-part leg from the hip or shoulder at (x, y), as a stroked path."""
    a, b = math.radians(upper), math.radians(lower)
    kx, ky = x + length * math.sin(a), y + length * math.cos(a)
    fx, fy = kx + length * math.sin(b), ky + length * math.cos(b)
    return f'M{x:.2f} {y:.2f} L{kx:.2f} {ky:.2f} L{fx:.2f} {fy:.2f}'


def frame(i: int) -> str:
    front_upper, front_lower, hind_upper, hind_lower, rise, swing = FRAMES[i]
    # The far legs are one step behind the near ones, as in a gallop.
    far = FRAMES[(i - 1) % len(FRAMES)]
    y = 9.2 + rise
    pitch = (front_upper - hind_upper) / 76 * -4   # the body tips as the legs reach and gather
    far_legs = " ".join([leg(18.9, y + 1.4, far[0], far[1]), leg(8.6, y + 1.4, far[2], far[3])])
    near_legs = " ".join([leg(18.2, y + 1.6, front_upper, front_lower), leg(7.8, y + 1.6, hind_upper, hind_lower)])
    head_y = y - 2.4
    body = (
        f'<ellipse cx="13" cy="{y:.2f}" rx="7.2" ry="3.1" transform="rotate({pitch:.2f} 13 {y:.2f})" />'
        f'<circle cx="21.4" cy="{head_y:.2f}" r="3.0" />'
        f'<path d="M19.3 {head_y - 1.6:.2f} L19.9 {head_y - 4.4:.2f} L21.6 {head_y - 2.4:.2f} Z" />'
        f'<path d="M22.0 {head_y - 2.5:.2f} L23.7 {head_y - 4.5:.2f} L24.0 {head_y - 1.4:.2f} Z" />'
    )
    tail = (f'<path d="M6.2 {y - 0.8:.2f} C3.6 {y - 0.4 + swing:.2f} 2.0 {y - 2.6 + swing:.2f} '
            f'2.4 {y - 5.8 + swing * 1.6:.2f}" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" />')
    stroke = 'fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round"'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">\n'
            f'  {STYLE}\n'
            f'  <g class="ColorScheme-Text">{tail}<path d="{far_legs}" {stroke} stroke-width="1.5" />'
            f'<path d="{near_legs}" {stroke} stroke-width="1.7" /></g>\n'
            f'  <g class="ColorScheme-Text" fill="currentColor">{body}</g>\n'
            '</svg>\n')


def main(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    for i in range(len(FRAMES)):
        (out / f"runner-{i}.svg").write_text(frame(i))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
