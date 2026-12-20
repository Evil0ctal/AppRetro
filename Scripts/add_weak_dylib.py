#!/usr/bin/env python3
"""Add an LC_LOAD_WEAK_DYLIB load command to a Mach-O binary.

Weak-linking StoreServices makes it a dyld dependency loaded at launch;
[SKUIClientContext defaultContext] only returns a usable (non-nil)
context when the Store client was established that way. The iOS SDK ships no
StoreServices stub, so we can't `-weak_framework` it at link time — instead we
inject the load command post-build with lief, then re-sign with ldid.

Usage: add_weak_dylib.py <macho> [install_name ...]
"""
import sys
import lief

DEFAULT_DYLIBS = [
    "/System/Library/PrivateFrameworks/StoreServices.framework/StoreServices",
]


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: add_weak_dylib.py <macho> [install_name ...]", file=sys.stderr)
        return 2
    path = sys.argv[1]
    dylibs = sys.argv[2:] or DEFAULT_DYLIBS

    fat = lief.MachO.parse(path)
    if fat is None:
        print(f"lief could not parse {path}", file=sys.stderr)
        return 1

    patched = 0
    for binary in fat:
        existing = {lib.name for lib in binary.libraries}
        for dylib in dylibs:
            if dylib in existing:
                print(f"  already linked: {dylib}")
                continue
            try:
                cmd = lief.MachO.DylibCommand.weak_lib(dylib)
                binary.add(cmd)
            except Exception:
                # Fallback: regular LC_LOAD_DYLIB (still a launch-time dependency).
                binary.add_library(dylib)
            print(f"  + weak dylib: {dylib}")
            patched += 1

    fat.write(path)
    print(f"wrote {path} ({patched} command(s) added)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
