"""Inspect the actual flat installer, including identity replacement rules and payload."""
import argparse
import gzip
import struct
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path


def xar_members(blob):
    magic, header, _, compressed, _, _ = struct.unpack_from(">4sHHQQI", blob)
    if magic != b"xar!":
        raise ValueError("Not a flat Apple installer")
    toc = ET.fromstring(zlib.decompress(blob[header:header + compressed]))
    for entry in toc.findall(".//file"):
        data = entry.find("data")
        if data is None:
            continue
        offset, size = int(data.findtext("offset")), int(data.findtext("length"))
        raw = blob[header + compressed + offset:header + compressed + offset + size]
        encoding = data.find("encoding")
        if encoding is not None and encoding.get("style") == "application/x-gzip":
            raw = zlib.decompress(raw)
        yield entry.findtext("name"), raw


def odc_names(raw):
    position = 0
    names = set()
    while position + 76 <= len(raw):
        header = raw[position:position + 76]
        if header[:6] != b"070707":
            raise ValueError("Unsupported CPIO format")
        name_size, file_size = int(header[59:65], 8), int(header[65:76], 8)
        name = raw[position + 76:position + 76 + name_size - 1].decode("utf-8")
        position += 76 + name_size + file_size
        if name == "TRAILER!!!":
            return names
        names.add(name.removeprefix("./"))
    raise ValueError("Incomplete CPIO archive")


def verify(path):
    members = dict(xar_members(Path(path).read_bytes()))
    info = ET.fromstring(members["PackageInfo"])
    identity = "com.beyondbridge.remote.desktop"
    assert info.get("install-location") == "/Applications", "Unexpected install location"
    assert info.find(f"strict-identifier/bundle[@id='{identity}']") is None, "Strict bundle identifier blocks replacement of the old app and creates a .localized copy"
    assert info.find(f"relocate/bundle[@id='{identity}']") is None, "Installer must use the canonical application path"
    names = odc_names(gzip.decompress(members["Payload"]))
    required = {
        "BB远控.app/Contents/MacOS/beyondbridge",
        "BB远控.app/Contents/MacOS/beyondbridge-service",
        "BB远控.app/Contents/Helpers/beyondbridge-streamer",
        "BB远控.app/Contents/Helpers/beyondbridge-viewer",
        "BB远控.app/Contents/Info.plist",
    }
    assert required <= names, "Installer payload misses companion executables"
    print(f"Verified bundle identity replacement and complete payload: {path}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("pkg")
    verify(parser.parse_args().pkg)
