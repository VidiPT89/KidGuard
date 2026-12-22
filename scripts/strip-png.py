#!/usr/bin/env python3
"""Keeps only the chunks a PNG needs to be drawn, so no metadata travels with the icons."""
import struct, sys

KEEP = {b"IHDR", b"PLTE", b"IDAT", b"IEND", b"sRGB", b"gAMA", b"cHRM", b"tRNS"}

for path in sys.argv[1:]:
    data = open(path, "rb").read()
    out, i = bytearray(data[:8]), 8
    while i < len(data):
        length, = struct.unpack(">I", data[i:i + 4])
        if data[i + 4:i + 8] in KEEP:
            out += data[i:i + 12 + length]
        i += 12 + length
    open(path, "wb").write(out)
