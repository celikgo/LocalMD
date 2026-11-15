#!/usr/bin/env python3
"""Generate the synthetic, deterministic local-image renderer fixture."""
from pathlib import Path
import struct
import zlib

WIDTH, HEIGHT = 900, 240
pixels = bytearray([248, 250, 248] * WIDTH * HEIGHT)


def point(x, y, color):
    if 0 <= x < WIDTH and 0 <= y < HEIGHT:
        offset = (y * WIDTH + x) * 3
        pixels[offset:offset + 3] = bytes(color)


def line(x0, y0, x1, y1, color, thickness=1):
    steps = max(abs(x1 - x0), abs(y1 - y0), 1)
    for step in range(steps + 1):
        x = round(x0 + (x1 - x0) * step / steps)
        y = round(y0 + (y1 - y0) * step / steps)
        for dx in range(-(thickness // 2), thickness // 2 + 1):
            for dy in range(-(thickness // 2), thickness // 2 + 1):
                point(x + dx, y + dy, color)


for y in [40, 80, 120, 160, 200]:
    line(35, y, 865, y, (225, 232, 226))
series = [(35, 180), (100, 166), (165, 173), (230, 138), (295, 146),
          (360, 112), (425, 117), (490, 93), (555, 112), (620, 69),
          (685, 79), (750, 55), (815, 65), (865, 40)]
for start, end in zip(series, series[1:]):
    line(*start, *end, (40, 118, 101), thickness=3)
for x, y in series:
    for dx in range(-5, 6):
        for dy in range(-5, 6):
            if dx * dx + dy * dy <= 25:
                point(x + dx, y + dy, (40, 118, 101))


def chunk(kind, data):
    return (struct.pack(">I", len(data)) + kind + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))


scanlines = b"".join(b"\0" + pixels[y * WIDTH * 3:(y + 1) * WIDTH * 3]
                     for y in range(HEIGHT))
png = (b"\x89PNG\r\n\x1a\n"
       + chunk(b"IHDR", struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(scanlines, 9)) + chunk(b"IEND", b""))
destination = Path(__file__).resolve().parent.parent / "examples/assets/throughput.png"
destination.parent.mkdir(parents=True, exist_ok=True)
destination.write_bytes(png)
print(destination)
