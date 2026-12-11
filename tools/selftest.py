#!/usr/bin/env python3
"""End-to-end check of the injector on a synthetic IPA built from scratch.

Compiles a throwaway iOS arm64 executable, wraps it in a minimal .ipa, injects
the dylib, then confirms with otool that the load command landed and that no
section moved. Runs on a macOS runner; on any other host it exits 0 with a note
so a Linux build does not fail on a missing SDK.
"""
import argparse
import os
import plistlib
import shutil
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
WORK = os.path.join(ROOT, "build", "selftest")
APP = "Payload/SelfTest.app"


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, text=True, **kw).stdout


def sdk_path():
    try:
        return run(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"]).strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def section_offsets(binary):
    out = run(["otool", "-l", binary])
    offsets = []
    keep = False
    for line in out.splitlines():
        line = line.strip()
        if line.startswith("sectname"):
            keep = True
        elif line.startswith("offset") and keep:
            offsets.append(int(line.split()[1], 0))
            keep = False
    return offsets


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--dylib", required=True)
    args = ap.parse_args(argv[1:])

    sdk = sdk_path()
    if not sdk:
        print("skip: no iphoneos SDK on this host (run on macOS)")
        return 0

    shutil.rmtree(WORK, ignore_errors=True)
    appdir = os.path.join(WORK, APP)
    os.makedirs(os.path.join(appdir, "Frameworks"))

    src = os.path.join(WORK, "main.m")
    with open(src, "w") as fh:
        fh.write('#import <Foundation/Foundation.h>\n'
                 'int main(void) { return 0; }\n')

    exe = os.path.join(appdir, "SelfTest")
    run(["xcrun", "--sdk", "iphoneos", "clang",
         "-arch", "arm64", "-miphoneos-version-min=13.0", "-isysroot", sdk,
         "-framework", "Foundation", "-o", exe, src])

    with open(os.path.join(appdir, "Info.plist"), "wb") as fh:
        plistlib.dump({
            "CFBundleExecutable": "SelfTest",
            "CFBundleIdentifier": "com.primecrack.selftest",
            "CFBundleName": "SelfTest",
            "CFBundlePackageType": "APPL",
        }, fh)

    base_ipa = os.path.join(WORK, "base.ipa")
    with zipfile.ZipFile(base_ipa, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(exe, APP + "/SelfTest")
        z.write(os.path.join(appdir, "Info.plist"), APP + "/Info.plist")

    before = section_offsets(exe)

    out_ipa = os.path.join(WORK, "out.ipa")
    run([sys.executable, os.path.join(HERE, "inject.py"),
         "--ipa", base_ipa, "--dylib", args.dylib, "--out", out_ipa])

    patched = os.path.join(WORK, "patched")
    with zipfile.ZipFile(out_ipa) as z:
        data = z.read(APP + "/SelfTest")
    with open(patched, "wb") as fh:
        fh.write(data)

    libs = run(["otool", "-L", patched])
    if "@executable_path/Frameworks/PrimeCrack.dylib" not in libs:
        print("FAIL: injected dylib not in load commands")
        return 1

    after = section_offsets(patched)
    if before != after:
        print("FAIL: section offsets moved\n  before=%s\n  after=%s" % (before, after))
        return 1

    with zipfile.ZipFile(out_ipa) as z:
        if APP + "/Frameworks/PrimeCrack.dylib" not in z.namelist():
            print("FAIL: dylib missing from archive")
            return 1

    print("ok: load command present, %d sections unmoved" % len(after))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
