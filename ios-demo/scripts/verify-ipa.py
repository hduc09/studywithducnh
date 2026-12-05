"""Check the packaged device binary; this does not verify signing or app behavior."""

import plistlib
import struct
import sys
from zipfile import ZipFile


def verify(path):
    with ZipFile(path) as archive:
        corrupt = archive.testzip()
        if corrupt:
            raise ValueError(f"Corrupt archive entry: {corrupt}")
        prefix = "Payload/StudyNote.app/"
        info = plistlib.loads(archive.read(prefix + "Info.plist"))
        if info["CFBundleIdentifier"] != "com.example.studynote.demo":
            raise ValueError("Unexpected bundle identifier")
        if info.get("CFBundleSupportedPlatforms") != ["iPhoneOS"]:
            raise ValueError("Expected an iPhone device build, not a simulator build")
        binary = archive.read(prefix + info["CFBundleExecutable"])
        magic, cpu = struct.unpack_from("<II", binary)
        if magic != 0xFEEDFACF or cpu != 0x0100000C:
            raise ValueError("Expected a 64-bit arm64 Mach-O device executable")
        print(f"Verified IPA structure and arm64 executable: {path}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 scripts/verify-ipa.py path/to/app.ipa")
    verify(sys.argv[1])
