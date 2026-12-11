#!/usr/bin/env python3
"""Write a 2x2 PNG filled with one colour.

Usage: solid-png.py <#rrggbb> <output-path>

Standard library only (struct + zlib), so the Nix build needs nothing but
python3. The result is an opaque, truecolour (type 2) PNG; Chromium
content-sniffs the new-tab wallpaper, so it does not care that the profile
names the file `background.jpg`.
"""

import struct
import sys
import zlib


def chunk(kind, data):
    crc = zlib.crc32(kind + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", crc)


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: solid-png.py <#rrggbb> <output-path>")

    colour, output = sys.argv[1:]
    digits = colour.lstrip("#")
    if len(digits) != 6:
        sys.exit(f"expected a 6-digit hex colour, got {colour!r}")

    red, green, blue = (int(digits[i : i + 2], 16) for i in (0, 2, 4))

    width = height = 2
    scanline = b"\x00" + bytes((red, green, blue)) * width
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(scanline * height))
        + chunk(b"IEND", b"")
    )

    with open(output, "wb") as handle:
        handle.write(png)


if __name__ == "__main__":
    main()
