#!/usr/bin/env python3
"""Inject PrimeCrack.dylib into an iOS .ipa.

Adds one LC_LOAD_DYLIB to the app's main executable, drops the dylib into
Payload/<App>.app/Frameworks/, and repacks. The load command is written into the
existing header slack, so nothing in the binary moves — no segment or code
signature offsets are disturbed.

The output is unsigned on purpose: ESign / Sideloadly re-sign on install, and a
signature generated here would be invalid anyway after the header edit.

Usage:
    inject.py --ipa base.ipa --dylib PrimeCrack.dylib --out PrimeCrack.ipa
"""
import argparse
import os
import struct
import sys
import zipfile

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0xC
LC_CODE_SIGNATURE = 0x1D
DYLIB_LOAD_PATH = "@executable_path/Frameworks/PrimeCrack.dylib"


class MachOError(Exception):
    pass


def parse_header(data):
    if len(data) < 32:
        raise MachOError("truncated Mach-O header")
    magic, cputype, cpusub, filetype, ncmds, sizeofcmds, flags, _res = \
        struct.unpack_from("<IiiIIIII", data, 0)
    if magic != MH_MAGIC_64:
        raise MachOError("not a 64-bit Mach-O (magic 0x%08x)" % magic)
    return dict(ncmds=ncmds, sizeofcmds=sizeofcmds, filetype=filetype)


def iter_commands(data, ncmds, sizeofcmds):
    off = 32
    end = 32 + sizeofcmds
    for _ in range(ncmds):
        if off + 8 > end:
            raise MachOError("load command table overruns sizeofcmds")
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmdsize < 8:
            raise MachOError("bad cmdsize %d at 0x%x" % (cmdsize, off))
        yield off, cmd, cmdsize
        off += cmdsize


def existing_dylibs(data, hdr):
    out = []
    for off, cmd, cmdsize in iter_commands(data, hdr["ncmds"], hdr["sizeofcmds"]):
        if cmd != LC_LOAD_DYLIB:
            continue
        nameoff = struct.unpack_from("<I", data, off + 8)[0]
        name = data[off + nameoff:off + cmdsize].split(b"\0")[0].decode("utf-8", "replace")
        out.append(name)
    return out


def text_section_start(data, hdr):
    """Lowest file offset of any section inside __TEXT — the hard ceiling for the header."""
    lowest = None
    for off, cmd, cmdsize in iter_commands(data, hdr["ncmds"], hdr["sizeofcmds"]):
        if cmd != LC_SEGMENT_64:
            continue
        segname = data[off + 8:off + 24].rstrip(b"\0").decode("ascii", "replace")
        if segname != "__TEXT":
            continue
        nsects = struct.unpack_from("<I", data, off + 64)[0]
        sects = off + 72
        for i in range(nsects):
            s = sects + i * 80
            fileoff = struct.unpack_from("<I", data, s + 48)[0]
            if fileoff and (lowest is None or fileoff < lowest):
                lowest = fileoff
    return lowest


def build_load_command(path):
    raw = path.encode("utf-8") + b"\0"
    cmdsize = 24 + len(raw)
    cmdsize = (cmdsize + 7) & ~7
    body = bytearray(cmdsize)
    struct.pack_into("<IIIIII", body, 0,
                     LC_LOAD_DYLIB, cmdsize, 24, 2, 0x00010000, 0x00010000)
    body[24:24 + len(raw)] = raw
    return bytes(body)


def inject(binary, load_path=DYLIB_LOAD_PATH):
    hdr = parse_header(binary)
    if load_path in existing_dylibs(binary, hdr):
        return binary, False

    lc = build_load_command(load_path)
    insert_at = 32 + hdr["sizeofcmds"]
    new_end = insert_at + len(lc)

    ceiling = text_section_start(binary, hdr)
    if ceiling is None:
        raise MachOError("no __TEXT sections found — refusing to guess header slack")
    if new_end > ceiling:
        raise MachOError(
            "header slack exhausted: need %d bytes, have %d"
            % (len(lc), ceiling - insert_at))

    out = bytearray(binary)
    out[insert_at:insert_at] = lc
    struct.pack_into("<I", out, 16, hdr["ncmds"] + 1)
    struct.pack_into("<I", out, 20, hdr["sizeofcmds"] + len(lc))
    return bytes(out), True


def verify(binary, load_path):
    hdr = parse_header(binary)
    libs = existing_dylibs(binary, hdr)
    if load_path not in libs:
        raise MachOError("verification failed: %s not present after injection" % load_path)
    ceiling = text_section_start(binary, hdr)
    if 32 + hdr["sizeofcmds"] > ceiling:
        raise MachOError("verification failed: header overruns __TEXT")
    return hdr, libs


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--ipa", help="source .ipa")
    ap.add_argument("--appdir", help="extracted tree containing Payload/<App>.app (alternative to --ipa)")
    ap.add_argument("--dylib", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--load-path", default=DYLIB_LOAD_PATH)
    args = ap.parse_args(argv[1:])

    if bool(args.ipa) == bool(args.appdir):
        raise MachOError("give exactly one of --ipa or --appdir")

    dylib_bytes = open(args.dylib, "rb").read()
    if dylib_bytes[:4] != struct.pack("<I", MH_MAGIC_64):
        raise MachOError("%s is not an arm64 Mach-O dylib" % args.dylib)

    if args.appdir:
        return pack_from_dir(args, dylib_bytes)

    with zipfile.ZipFile(args.ipa) as zin:
        names = zin.namelist()
        apps = {n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") >= 2}
        if len(apps) != 1:
            raise MachOError("expected exactly one .app in Payload/, found %s" % sorted(apps))
        app = apps.pop()
        appdir = "Payload/" + app

        info = _read_plist(zin.read(appdir + "/Info.plist"))
        exe = info.get("CFBundleExecutable")
        if not exe:
            raise MachOError("Info.plist has no CFBundleExecutable")
        exe_path = "%s/%s" % (appdir, exe)

        if exe_path not in names:
            raise MachOError("%s missing from archive" % exe_path)

        binary = zin.read(exe_path)
        patched, changed = inject(binary, args.load_path)
        hdr, libs = verify(patched, args.load_path)

        dylib_dest = "%s/Frameworks/PrimeCrack.dylib" % appdir

        with zipfile.ZipFile(args.out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zout:
            for item in zin.infolist():
                if item.filename in (exe_path, dylib_dest):
                    continue
                if item.filename.startswith(appdir + "/_CodeSignature/"):
                    continue
                zout.writestr(item, zin.read(item.filename))

            zi = zipfile.ZipInfo(exe_path, date_time=(1980, 1, 1, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = 0o755 << 16
            zout.writestr(zi, patched)

            zi = zipfile.ZipInfo(dylib_dest, date_time=(1980, 1, 1, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = 0o755 << 16
            zout.writestr(zi, dylib_bytes)

    print("app        : %s" % app)
    print("executable : %s" % exe)
    print("load cmds  : %d -> %d (%+d bytes)" % (hdr["ncmds"] - (1 if changed else 0),
                                                 hdr["ncmds"], len(build_load_command(args.load_path))))
    print("dylib      : %s (%d bytes)" % (dylib_dest, len(dylib_bytes)))
    print("injected   : %s" % args.load_path)
    print("output     : %s (%d bytes)" % (args.out, os.path.getsize(args.out)))
    return 0


def pack_from_dir(args, dylib_bytes):
    """Build the IPA from an already-extracted Payload tree, injecting in one pass.

    Skips the intermediate .ipa entirely, which matters when the source app is
    ~700 MB and disk is tight.
    """
    payload = os.path.join(args.appdir, "Payload")
    if not os.path.isdir(payload):
        raise MachOError("%s has no Payload/ directory" % args.appdir)
    apps = [d for d in os.listdir(payload) if d.endswith(".app")]
    if len(apps) != 1:
        raise MachOError("expected exactly one .app, found %s" % apps)
    app = apps[0]
    appdir = os.path.join(payload, app)

    info = _read_plist(open(os.path.join(appdir, "Info.plist"), "rb").read())
    exe = info.get("CFBundleExecutable")
    if not exe:
        raise MachOError("Info.plist has no CFBundleExecutable")

    exe_rel = "Payload/%s/%s" % (app, exe)
    binary = open(os.path.join(appdir, exe), "rb").read()
    patched, _changed = inject(binary, args.load_path)
    hdr, _libs = verify(patched, args.load_path)

    dylib_rel = "Payload/%s/Frameworks/PrimeCrack.dylib" % app
    count = 0
    with zipfile.ZipFile(args.out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zout:
        for root, _dirs, files in os.walk(args.appdir):
            for name in files:
                full = os.path.join(root, name)
                rel = os.path.relpath(full, args.appdir).replace(os.sep, "/")
                if "/_CodeSignature/" in "/" + rel or rel == exe_rel:
                    continue
                zout.write(full, rel)
                count += 1
        zi = zipfile.ZipInfo(exe_rel, date_time=(1980, 1, 1, 0, 0, 0))
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = 0o755 << 16
        zout.writestr(zi, patched)
        zi = zipfile.ZipInfo(dylib_rel, date_time=(1980, 1, 1, 0, 0, 0))
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = 0o755 << 16
        zout.writestr(zi, dylib_bytes)

    print("app        : %s" % app)
    print("executable : %s (load cmds -> %d)" % (exe, hdr["ncmds"]))
    print("dylib      : %s (%d bytes)" % (dylib_rel, len(dylib_bytes)))
    print("entries    : %d + executable + dylib" % count)
    print("output     : %s (%d bytes)" % (args.out, os.path.getsize(args.out)))
    return 0


def _read_plist(raw):
    import plistlib
    return plistlib.loads(raw)


if __name__ == "__main__":
    try:
        raise SystemExit(main(sys.argv))
    except MachOError as exc:
        print("error: %s" % exc, file=sys.stderr)
        raise SystemExit(1)
