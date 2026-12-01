#!/usr/bin/env python3
"""Generate Toolbox AppIcon PNGs with only the Python standard library.

The icons are build artifacts, not committed (see .gitignore). The CI
workflow runs this script before xcodebuild; local builds run it once.

Design (original): dark indigo-to-violet gradient square with a bold white
play triangle in the centre.
"""
import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "Toolbox", "Assets.xcassets", "AppIcon.appiconset")

SIZES = [1024, 180, 120, 87, 80, 60, 58, 40]

TOP = (78, 82, 226)      # indigo
BOTTOM = (35, 35, 61)     # deep navy
WHITE = (255, 255, 255)


def _png_chunk(kind: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + kind + data + struct.pack(
        ">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def write_png(path: str, w: int, h: int, rgb: bytes) -> None:
    raw = b"".join(b"\x00" + rgb[y * w * 3:(y + 1) * w * 3] for y in range(h))
    png = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + _png_chunk(b"IDAT", zlib.compress(raw, 6))
        + _png_chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png)


def _dist_point_segment(px, py, x1, y1, x2, y2) -> float:
    dx, dy = x2 - x1, y2 - y1
    if dx == 0 and dy == 0:
        return math.hypot(px - x1, py - y1)
    t = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))


def _inside_triangle(px, py, tri) -> bool:
    def sign(x1, y1, x2, y2, x3, y3):
        return (x1 - x3) * (y2 - y3) - (x2 - x3) * (y1 - y3)
    d1 = sign(px, py, tri[0][0], tri[0][1], tri[1][0], tri[1][1])
    d2 = sign(px, py, tri[1][0], tri[1][1], tri[2][0], tri[2][1])
    d3 = sign(px, py, tri[2][0], tri[2][1], tri[0][0], tri[0][1])
    neg = (d1 < 0) or (d2 < 0) or (d3 < 0)
    pos = (d1 > 0) or (d2 > 0) or (d3 > 0)
    return not (neg and pos)


def render(size: int) -> bytes:
    w = h = size
    # Play triangle, pointing right, centred.
    tri = [
        (0.38 * w, 0.28 * h),
        (0.38 * w, 0.72 * h),
        (0.74 * w, 0.50 * h),
    ]
    edges = [(tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])]
    buf = bytearray(w * h * 3)
    for y in range(h):
        t = y / max(1, h - 1)
        br = TOP[0] + (BOTTOM[0] - TOP[0]) * t
        bg = TOP[1] + (BOTTOM[1] - TOP[1]) * t
        bb = TOP[2] + (BOTTOM[2] - TOP[2]) * t
        for x in range(w):
            px, py = x + 0.5, y + 0.5
            inside = _inside_triangle(px, py, tri)
            d = min(_dist_point_segment(px, py, a[0], a[1], b[0], b[1]) for a, b in edges)
            # Signed distance (negative inside); smooth edge ~3 px wide.
            sd = -d if inside else d
            alpha = max(0.0, min(1.0, 0.5 - sd / 1.5))
            i = (y * w + x) * 3
            buf[i] = int(br + (WHITE[0] - br) * alpha)
            buf[i + 1] = int(bg + (WHITE[1] - bg) * alpha)
            buf[i + 2] = int(bb + (WHITE[2] - bb) * alpha)
    return bytes(buf)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    for size in SIZES:
        path = os.path.join(OUT_DIR, "icon-%d.png" % size)
        write_png(path, size, size, render(size))
        print("wrote", path)


if __name__ == "__main__":
    main()
