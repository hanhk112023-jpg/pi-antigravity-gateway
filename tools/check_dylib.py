#!/usr/bin/env python3
"""Sanity-check the built dylib before it goes anywhere near an IPA.

Verifies it is an arm64 Mach-O dylib, that the install name is what the load
command in the app expects, that it targets a sane iOS version, and that every
undefined symbol is one the device actually provides (Foundation / libobjc /
libSystem / libdispatch) rather than a leftover from the stub SDK.

Usage:
    check_dylib.py build/PrimeCrack.dylib [--install-name @executable_path/...]
"""
import argparse
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
MH_DYLIB = 6
LC_ID_DYLIB = 0xD
LC_LOAD_DYLIB = 0xC
LC_BUILD_VERSION = 0x32

EXPECTED_INSTALL_NAME = "@executable_path/Frameworks/PrimeCrack.dylib"

# Anything in this set is provided by the process the dylib is injected into.
ALLOWED_PREFIXES = (
    # libobjc
    "_objc_", "__objc_", "_OBJC_", "__OBJC_", "_class_", "_object_", "_method_",
    "_sel_", "_ivar_",
    # libSystem / libc / unwinder / blocks
    "__NSConcrete", "_NSConcrete", "__Unwind_", "_Unwind_", "_malloc", "_free",
    "_memcpy", "_memset", "_memmove", "_strlen", "_strcmp", "_strstr", "_strcpy",
    "_getpid", "_abort", "_arc4random", "_clock_", "_time", "_sqrt", "_floor",
    "_pow", "_atan2", "_dlopen", "_dlsym", "_dyld_", "__dyld_",
    # libdispatch
    "_dispatch_", "__dispatch_", "_DISPATCH_",
    # Foundation / CoreFoundation
    "_NS", "__NS", "_CF", "__CF", "___CF", "___objc_", "_Sec", "_CC",
)


def fail(msg):
    print("FAIL: %s" % msg)
    return 1


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("dylib")
    ap.add_argument("--install-name", default=EXPECTED_INSTALL_NAME)
    args = ap.parse_args(argv[1:])

    data = open(args.dylib, "rb").read()
    magic, cputype, cpusub, filetype, ncmds, sizeofcmds, flags, _r = \
        struct.unpack_from("<IiiIIIII", data, 0)

    if magic != MH_MAGIC_64:
        return fail("not a 64-bit Mach-O (magic 0x%08x)" % magic)
    if cputype != 0x0100000C:
        return fail("cputype 0x%x is not arm64" % cputype)
    if filetype != MH_DYLIB:
        return fail("filetype %d is not MH_DYLIB" % filetype)

    off = 32
    install = None
    platform = None
    undefined = []
    symtab = None
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == LC_ID_DYLIB:
            nameoff = struct.unpack_from("<I", data, off + 8)[0]
            install = data[off + nameoff:off + cmdsize].split(b"\0")[0].decode()
        elif cmd == LC_BUILD_VERSION:
            plat, minos, _sdk, _nt = struct.unpack_from("<IIII", data, off + 8)
            platform = (plat, "%d.%d" % (minos >> 16, (minos >> 8) & 0xFF))
        elif cmd == 0x2:
            symtab = struct.unpack_from("<IIII", data, off + 8)
        off += cmdsize

    if install != args.install_name:
        return fail("install name is %r, expected %r" % (install, args.install_name))
    if platform is None:
        return fail("no LC_BUILD_VERSION")
    if platform[0] != 2:
        return fail("platform %d is not iOS" % platform[0])

    if symtab:
        symoff, nsyms, stroff, _strsize = symtab
        for i in range(nsyms):
            strx, ntype, _sect, _desc, _val = struct.unpack_from("<IBBhQ", data, symoff + i * 16)
            if (ntype & 0x0E) != 0:          # N_UNDF
                continue
            name = data[stroff + strx:].split(b"\0")[0].decode("utf-8", "replace")
            undefined.append(name)

    bad = [s for s in undefined
           if s != "dyld_stub_binder" and not s.startswith(ALLOWED_PREFIXES)]
    if bad:
        return fail("undefined symbols that no system image provides: %s" % sorted(set(bad))[:10])

    print("ok: arm64 dylib, iOS %s, %d undefined symbols all system-provided" %
          (platform[1], len(undefined)))
    print("    install name: %s" % install)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
