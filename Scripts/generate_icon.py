#!/usr/bin/env python3
"""ZIPGuru app icon ke saare PNG sizes banata hai.

Sirf Python standard library use hoti hai — koi pip install nahi chahiye.
Repo me binary PNG commit karne ki jagah ye script hai; build se pehle
GitHub Actions aur Build-ZIPGuru.command ise chala dete hain.

Usage: python3 Scripts/generate_icon.py
"""

import struct
import zlib
from pathlib import Path

OUT_DIR = (
    Path(__file__).resolve().parent.parent
    / "ZIPGuru" / "Assets.xcassets" / "AppIcon.appiconset"
)

TOP = (79, 70, 229)       # indigo
BOTTOM = (2, 132, 199)    # blue
WHITE = (255, 255, 255)
ORANGE = (249, 115, 22)

# Zipper ke daant (unit coordinates, 0..1)
TEETH = []
_y = 0.402
_i = 0
while _y < 0.61:
    _x = 0.467 if _i % 2 == 0 else 0.506
    TEETH.append((_x, _y, _x + 0.027, _y + 0.037))
    _y += 0.053
    _i += 1


def in_rounded_rect(u, v, x0, y0, x1, y1, radius):
    if u < x0 or u > x1 or v < y0 or v > y1:
        return False
    cx = min(max(u, x0 + radius), x1 - radius)
    cy = min(max(v, y0 + radius), y1 - radius)
    return (u - cx) ** 2 + (v - cy) ** 2 <= radius ** 2


def pixel(u, v):
    """Ek pixel ka RGBA rang, unit coordinates (0..1) par."""
    # Background: gol kone wala gradient dabba
    if not in_rounded_rect(u, v, 0.0625, 0.0625, 0.9375, 0.9375, 0.195):
        return (0, 0, 0, 0)
    color = tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * v) for i in range(3))

    # Archive box ki safed outline
    in_outer = in_rounded_rect(u, v, 0.266, 0.227, 0.734, 0.773, 0.055)
    in_inner = in_rounded_rect(u, v, 0.309, 0.270, 0.691, 0.730, 0.030)
    if in_outer and not in_inner:
        color = WHITE
    # Box ka dhakkan (lid line)
    elif 0.266 <= u <= 0.734 and 0.346 <= v <= 0.381:
        color = WHITE
    # Zipper ke daant
    elif any(x0 <= u <= x1 and y0 <= v <= y1 for x0, y0, x1, y1 in TEETH):
        color = WHITE

    # Narangi zipper pull
    dist2 = (u - 0.5) ** 2 + (v - 0.668) ** 2
    if dist2 <= 0.051 ** 2:
        color = WHITE if dist2 <= 0.0195 ** 2 else ORANGE

    return (*color, 255)


def render(size):
    rows = []
    for y in range(size):
        v = (y + 0.5) / size
        row = bytearray()
        for x in range(size):
            row.extend(pixel((x + 0.5) / size, v))
        rows.append(bytes(row))
    return rows


def downscale(rows, size):
    """2x2 average karke aadha size banao (smooth kinare ke liye)."""
    half = size // 2
    out = []
    for y in range(half):
        row = bytearray()
        top, bottom = rows[2 * y], rows[2 * y + 1]
        for x in range(half):
            for c in range(4):
                total = (
                    top[8 * x + c] + top[8 * x + 4 + c]
                    + bottom[8 * x + c] + bottom[8 * x + 4 + c]
                )
                row.append(total // 4)
        out.append(bytes(row))
    return out


def write_png(path, rows, size):
    raw = b"".join(b"\x00" + row for row in rows)

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data)) + tag + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )
    path.write_bytes(png)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    size = 1024
    rows = render(size)
    while True:
        write_png(OUT_DIR / f"icon_{size}.png", rows, size)
        print(f"icon_{size}.png")
        if size == 16:
            break
        rows = downscale(rows, size)
        size //= 2


if __name__ == "__main__":
    main()
