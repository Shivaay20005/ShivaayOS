#!/usr/bin/env python3
"""Generate the fallback ShivaayOS Plymouth emblem (logo.png).

Pure standard library (struct + zlib). Renders a 256x256 RGBA image:
a deep-navy rounded tile with a glowing cyan trident mark and a thin
saffron base line. The real golden branding/logo/shivaay-logo.png is
installed by customize-chroot.sh when present; this generator is the
offline fallback for stripped-down root filesystems.

Usage: make_plymouth_logo.py [output.png]
"""

import struct
import sys
import zlib

SIZE = 256


def clamp(value):
    if value < 0.0:
        return 0.0
    if value > 1.0:
        return 1.0
    return value


def dist_to_segment(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    length_sq = vx * vx + vy * vy
    if length_sq == 0.0:
        return ((px - ax) ** 2 + (py - ay) ** 2) ** 0.5
    t = max(0.0, min(1.0, (wx * vx + wy * vy) / length_sq))
    cx, cy = ax + t * vx, ay + t * vy
    return ((px - cx) ** 2 + (py - cy) ** 2) ** 0.5


def rounded_rect_sdf(px, py, half_w, half_h, radius):
    qx = abs(px) - half_w + radius
    qy = abs(py) - half_h + radius
    outside = (max(qx, 0.0) ** 2 + max(qy, 0.0) ** 2) ** 0.5
    inside = min(max(qx, qy), 0.0)
    return outside + inside - radius


# Trident geometry in normalized tile coordinates (-1..1).
TRIDENT_SEGMENTS = [
    # central shaft
    (-0.50, 0.50, 0.50, 0.50),
    # central prong with spear tip
    (0.0, 0.50, 0.0, -0.62),
    (0.0, -0.62, -0.14, -0.40),
    (0.0, -0.62, 0.14, -0.40),
    # left prong
    (-0.52, -0.10, -0.52, -0.34),
    (-0.52, -0.34, -0.64, -0.16),
    (-0.52, -0.34, -0.40, -0.16),
    (-0.52, -0.34, -0.52, 0.10),
    (-0.52, 0.10, -0.30, 0.32),
    # right prong
    (0.52, -0.10, 0.52, -0.34),
    (0.52, -0.34, 0.40, -0.16),
    (0.52, -0.34, 0.64, -0.16),
    (0.52, -0.34, 0.52, 0.10),
    (0.52, 0.10, 0.30, 0.32),
]

CYAN = (34.0, 211.0, 238.0)
SAFFRON = (255.0, 153.0, 51.0)
NAVY_TOP = (9.0, 14.0, 28.0)
NAVY_BOTTOM = (4.0, 7.0, 15.0)


def sample(px, py):
    """Return RGBA tuple for a pixel in 0..SIZE coordinates."""
    # Normalize to -1..1 with aspect correction.
    nx = (px + 0.5) / SIZE * 2.0 - 1.0
    ny = (py + 0.5) / SIZE * 2.0 - 1.0

    # Background gradient.
    t = (py + 0.5) / SIZE
    bg_r = NAVY_TOP[0] + (NAVY_BOTTOM[0] - NAVY_TOP[0]) * t
    bg_g = NAVY_TOP[1] + (NAVY_BOTTOM[1] - NAVY_TOP[1]) * t
    bg_b = NAVY_TOP[2] + (NAVY_BOTTOM[2] - NAVY_TOP[2]) * t

    # Alpha of the rounded tile.
    sdf = rounded_rect_sdf(nx, ny, 0.92, 0.92, 0.36)
    if sdf > 0.02:
        return (0.0, 0.0, 0.0, 0.0)
    tile_alpha = clamp((0.02 - sdf) / 0.04)

    r, g, b = bg_r, bg_g, bg_b

    # Cyan glow halo behind the trident.
    glow = 0.0
    for ax, ay, bx, by in TRIDENT_SEGMENTS:
        d = dist_to_segment(nx, ny, ax, ay, bx, by)
        if d < 0.42:
            glow += max(0.0, 1.0 - d / 0.42) ** 2
    glow = min(glow, 1.4)
    r += CYAN[0] * glow * 0.20
    g += CYAN[1] * glow * 0.20
    b += CYAN[2] * glow * 0.20

    # Solid trident strokes with soft antialiased edge.
    stroke_cov = 0.0
    for ax, ay, bx, by in TRIDENT_SEGMENTS:
        d = dist_to_segment(nx, ny, ax, ay, bx, by)
        cov = clamp((0.052 - d) / 0.018)
        if cov > stroke_cov:
            stroke_cov = cov
    if stroke_cov > 0.0:
        # Vertical cyan-to-teal gradient along the mark.
        grad = clamp((ny + 0.7) / 1.3)
        sr = CYAN[0] * (1.0 - grad * 0.25)
        sg = CYAN[1] * (1.0 - grad * 0.10)
        sb = CYAN[2]
        r = r * (1.0 - stroke_cov) + sr * stroke_cov
        g = g * (1.0 - stroke_cov) + sg * stroke_cov
        b = b * (1.0 - stroke_cov) + sb * stroke_cov

    # Saffron accent bar near the bottom.
    if 0.60 < ny < 0.70:
        edge = min(ny - 0.60, 0.70 - ny)
        bar_alpha = clamp(edge / 0.015)
        if abs(nx) < 0.30:
            cap = clamp((0.30 - abs(nx)) / 0.02)
            bar_alpha *= cap
            r = r * (1.0 - bar_alpha) + SAFFRON[0] * bar_alpha
            g = g * (1.0 - bar_alpha) + SAFFRON[1] * bar_alpha
            b = b * (1.0 - bar_alpha) + SAFFRON[2] * bar_alpha

    return (clamp(r / 255.0) * 255.0, clamp(g / 255.0) * 255.0, clamp(b / 255.0) * 255.0, tile_alpha * 255.0)


def encode_png(width, height, rows):
    def chunk(tag, data):
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = b"".join(b"\x00" + bytes(row) for row in rows)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else "logo.png"
    rows = []
    for y in range(SIZE):
        row = bytearray()
        for x in range(SIZE):
            r, g, b, a = sample(x, y)
            row.extend((int(round(r)), int(round(g)), int(round(b)), int(round(a))))
        rows.append(row)
    png = encode_png(SIZE, SIZE, rows)
    with open(out_path, "wb") as handle:
        handle.write(png)
    print(f"Wrote {out_path} ({len(png)} bytes, {SIZE}x{SIZE})")


if __name__ == "__main__":
    main()
