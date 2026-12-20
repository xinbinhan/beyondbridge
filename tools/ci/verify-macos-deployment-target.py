"""Verify runtime minimums in shipped Mach-O load commands, independently of plist."""
import argparse
import plistlib
import struct
import zipfile
from pathlib import Path

BINARIES = (
    "Contents/MacOS/beyondbridge", "Contents/MacOS/beyondbridge-service",
    "Contents/Helpers/beyondbridge-streamer", "Contents/Helpers/beyondbridge-viewer",
)

def version(raw):
    return (raw >> 16, (raw >> 8) & 255, raw & 255)

def macho_minimum(blob, arch):
    if len(blob) < 32 or blob[:4] != b"\xcf\xfa\xed\xfe":
        raise ValueError("Expected thin 64-bit little-endian Mach-O")
    cpu, = struct.unpack_from("<I", blob, 4)
    if cpu != {"amd64": 0x1000007, "arm64": 0x100000c}[arch]:
        raise ValueError("Unexpected binary architecture")
    count, command_bytes = struct.unpack_from("<II", blob, 16)
    end, position, found = 32 + command_bytes, 32, []
    if end > len(blob):
        raise ValueError("Truncated load commands")
    for _ in range(count):
        if position + 8 > end:
            raise ValueError("Truncated load command")
        command, size = struct.unpack_from("<II", blob, position)
        if size < 8 or position + size > end:
            raise ValueError("Invalid load command size")
        if command == 0x32:
            if size < 24: raise ValueError("Truncated LC_BUILD_VERSION")
            platform, minimum = struct.unpack_from("<II", blob, position + 8)
            if platform != 1: raise ValueError("Not a macOS binary")
            found.append(version(minimum))
        elif command == 0x24:
            if size < 16: raise ValueError("Truncated LC_VERSION_MIN_MACOSX")
            found.append(version(struct.unpack_from("<I", blob, position + 8)[0]))
        position += size
    if position != end or len(found) != 1:
        raise ValueError("Expected one macOS deployment target")
    return found[0]

def verify(read, arch, maximum):
    info = plistlib.loads(read("Contents/Info.plist"))
    minimum = tuple(int(x) for x in info["LSMinimumSystemVersion"].split("."))
    minimum = (minimum + (0, 0, 0))[:3]
    if minimum > maximum: raise ValueError("Application plist requires newer macOS")
    for name in BINARIES:
        actual = macho_minimum(read(name), arch)
        if actual > maximum:
            raise ValueError(f"{name} requires macOS {'.'.join(map(str, actual))}, above {maximum}")
        print(f"Verified {name}: macOS {'.'.join(map(str, actual))}")

def main():
    parser = argparse.ArgumentParser()
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--app", type=Path)
    source.add_argument("--zip", type=Path)
    parser.add_argument("--arch", choices=["amd64", "arm64"], required=True)
    parser.add_argument("--maximum", default="13.0")
    args = parser.parse_args()
    maximum = (tuple(map(int, args.maximum.split("."))) + (0, 0, 0))[:3]
    if args.app:
        verify(lambda name: (args.app / name).read_bytes(), args.arch, maximum)
    else:
        with zipfile.ZipFile(args.zip) as archive:
            candidates = [n for n in archive.namelist() if n.endswith(".app/Contents/Info.plist") and not n.startswith("__MACOSX/")]
            if len(candidates) != 1: raise ValueError("Expected one application")
            prefix = candidates[0][:-len("Contents/Info.plist")]
            verify(lambda name: archive.read(prefix + name), args.arch, maximum)

if __name__ == "__main__":
    main()
