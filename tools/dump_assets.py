#!/usr/bin/env python3
"""Decode the base64 blobs embedded in aovnet's __cstring into real files.

The menu's icons and sounds are not in Data/ — they are base64 PNG/WAV/JPEG
strings sitting in the binary's string section. 10.2 MB of the 10.5 MB
__cstring is these blobs; decoding them is what turns the opaque binary into
the actual menu assets.

Usage:
    dump_assets.py Payload/kgvn.app/Frameworks/aovnet.framework/aovnet [--out dump/assets]
"""
import argparse
import base64
import os
import re
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19
BASE64 = re.compile(rb"[A-Za-z0-9+/=\s]+")


def cstring_section(data):
    magic, _c, _s, _f, ncmds, sizeofcmds, _fl, _r = struct.unpack_from("<IiiIIIII", data, 0)
    if magic != MH_MAGIC_64:
        raise SystemExit("error: not a 64-bit Mach-O")
    off = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == LC_SEGMENT_64:
            seg = data[off + 8:off + 24].rstrip(b"\0").decode()
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            for i in range(nsects):
                s = off + 72 + i * 80
                if seg == "__TEXT" and data[s:s + 16].rstrip(b"\0") == b"__cstring":
                    size = struct.unpack_from("<Q", data, s + 40)[0]
                    foff = struct.unpack_from("<I", data, s + 48)[0]
                    return data[foff:foff + size]
        off += cmdsize
    raise SystemExit("error: __cstring not found")


def sniff(data):
    if data[:4] == b"\x89PNG":
        return "png"
    if data[:4] == b"RIFF" and data[8:12] == b"WAVE":
        return "wav"
    if data[:3] == b"\xff\xd8\xff":
        return "jpg"
    return "bin"


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("binary")
    ap.add_argument("--out", default="dump/assets")
    args = ap.parse_args(argv[1:])

    raw = cstring_section(open(args.binary, "rb").read()).split(b"\0")
    os.makedirs(args.out, exist_ok=True)

    counts, total = {}, 0
    for blob in raw:
        if len(blob) < 2000 or not BASE64.fullmatch(blob):
            continue
        try:
            data = base64.b64decode(blob, validate=False)
        except Exception:
            continue
        ext = sniff(data)
        counts[ext] = counts.get(ext, 0) + 1
        total += len(data)
        name = "asset_%03d.%s" % (sum(counts.values()), ext)
        with open(os.path.join(args.out, name), "wb") as fh:
            fh.write(data)

    print("decoded %d assets: %s" % (sum(counts.values()), counts))
    print("%.2f MB written to %s" % (total / 1e6, args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
