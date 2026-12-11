#!/usr/bin/env python3
"""Pull the human-readable content out of aovnet.framework/aovnet.

Everything the menu shows is a NUL-terminated C string in __TEXT,__cstring —
including three Lua scripts that get handed to the game's Lua VM. The rest of
that section is 10.2 MB of base64 PNG/WAV assets for the menu icons.

Emits:
    dump/strings_vi.txt   Vietnamese labels (the menu proper)
    dump/strings_en.txt   English labels + non-localised identifiers
    dump/lua/*.lua        embedded Lua sources

Usage:
    dump_strings.py Payload/kgvn.app/Frameworks/aovnet.framework/aovnet
"""
import argparse
import os
import re
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19

NOISE = re.compile(
    r"(\.cc$|\.h$|\.c$|/Users/|__Z|::|^[A-Za-z_]+\(|"
    r"%[-0-9.]*[sdfxul@]|^[0-9a-fx, .-]+$|"
    r"ggml|gguf|llama|boringssl|ssl_|x509|asn1|imgui|ImGui|zlib|inflate|deflate|"
    r"metal_|MTL|CFNetwork|NSURL|_OBJC|objc_|omnivoice\.|hubert|acoustic_|semantic_|"
    r"encoder_|decoder|conv\d|snake|res_unit|layer_norm|q_proj|k_proj|v_proj|o_proj|"
    r"mlp\.|fc2|fc\.|codebook|RVQ|DAC|Qwen|Audio-Resample|Load\]|Pipeline|TTS|"
    r"^v\d+@|^B\d+@|^\.|^-|prompt-|lm-|ref-|cpp_|voices\.json|\.rvq|\.txt|\.raw|"
    r"SSZip|^/|^r\+b$|^TB,|^iso$|^yes$|^Thu$|^CPU$|weight|bias|\.ne\[|FATAL|OOM)",
    re.I,
)
VI = re.compile(r"[àáảãạăâđêôơưÀÁẢÃẠĂÂĐÊÔƠƯ]")
THAI = re.compile(r"[\u0e00-\u0e7f]")
CJK = re.compile(r"[\u4e00-\u9fff]")
BASE64 = re.compile(rb"[A-Za-z0-9+/=\s]+")


class MachOError(Exception):
    pass


def cstring_section(data, segname, sectname):
    magic, _cpu, _sub, _ft, ncmds, sizeofcmds, _fl, _r = struct.unpack_from("<IiiIIIII", data, 0)
    if magic != MH_MAGIC_64:
        raise MachOError("not a 64-bit Mach-O")
    off = 32
    end = 32 + sizeofcmds
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == LC_SEGMENT_64:
            seg = data[off + 8:off + 24].rstrip(b"\0").decode()
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            for i in range(nsects):
                s = off + 72 + i * 80
                sn = data[s:s + 16].rstrip(b"\0").decode()
                if seg == segname and sn == sectname:
                    size = struct.unpack_from("<Q", data, s + 40)[0]
                    foff = struct.unpack_from("<I", data, s + 48)[0]
                    return data[foff:foff + size]
        off += cmdsize
    raise MachOError("section %s,%s not found" % (segname, sectname))


def classify(raw):
    blobs, text = [], []
    for s in raw:
        if len(s) > 2000 and BASE64.fullmatch(s):
            blobs.append(s)
        elif s:
            text.append(s)
    return blobs, text


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("binary")
    ap.add_argument("--out", default=os.path.join(os.path.dirname(os.path.dirname(
        os.path.abspath(__file__))), "dump"))
    args = ap.parse_args(argv[1:])

    data = open(args.binary, "rb").read()
    raw = cstring_section(data, "__TEXT", "__cstring").split(b"\0")
    blobs, text = classify(raw)

    vi, en, th, zh, lua = [], [], [], [], []
    for b in text:
        try:
            s = b.decode("utf-8")
        except UnicodeDecodeError:
            continue
        if len(b) > 8000:
            lua.append(s)
            continue
        if THAI.search(s):
            th.append(s)
        elif CJK.search(s):
            zh.append(s)
        elif VI.search(s):
            vi.append(s)
        else:
            s = s.strip()
            if 3 <= len(s) <= 70 and not NOISE.search(s):
                en.append(s)

    os.makedirs(args.out, exist_ok=True)
    for name, rows in (("strings_vi.txt", vi), ("strings_en.txt", en)):
        with open(os.path.join(args.out, name), "w", encoding="utf-8") as fh:
            fh.write("\n".join(dict.fromkeys(rows)) + "\n")

    luadir = os.path.join(args.out, "lua")
    os.makedirs(luadir, exist_ok=True)
    for i, src in enumerate(lua):
        # Name the script after the runtime table it defines; the three blobs are
        # the match scout, the complaint monitor and the complaint driver.
        tokens = re.findall(r"([A-Z][A-Za-z]+Runtime)", src)
        if tokens:
            base = max(set(tokens), key=tokens.count)
            base = re.sub(r"Runtime$", "", base)
            name = re.sub(r"(?<!^)(?=[A-Z])", "_", base).lower()
        else:
            name = "script%d" % i
        if os.path.exists(os.path.join(luadir, name + ".lua")):
            name += "_%d" % i
        with open(os.path.join(luadir, name + ".lua"), "w", encoding="utf-8") as fh:
            fh.write(src)

    print("__cstring        %7.2f MB" % (len(b"".join(raw)) / 1e6))
    print("base64 assets    %7d blobs  %.2f MB (png/wav/jpeg)" % (len(blobs), sum(map(len, blobs)) / 1e6))
    print("text strings     %7d        %.1f KB" % (len(text), sum(map(len, text)) / 1e3))
    print("  vietnamese     %7d" % len(dict.fromkeys(vi)))
    print("  english        %7d" % len(dict.fromkeys(en)))
    print("  thai           %7d" % len(dict.fromkeys(th)))
    print("  chinese        %7d" % len(dict.fromkeys(zh)))
    print("  lua scripts    %7d        %.1f KB" % (len(lua), sum(len(s) for s in lua) / 1e3))
    print("written to %s" % args.out)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main(sys.argv))
    except MachOError as exc:
        print("error: %s" % exc, file=sys.stderr)
        raise SystemExit(1)
