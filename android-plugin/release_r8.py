"""Install release-only R8 rules and verify the exported APK/AAB.

The Gradle app is generated from the pinned Godot template in CI.
"""
import argparse
import re
import shutil
import struct
import zipfile
from pathlib import Path

MARKER = "// Retro Rental release R8"
CONFIG = """// Retro Rental release R8
android {
    buildTypes {
        release {
            minifyEnabled true
            // Demo media is located by Resources.getIdentifier at runtime.
            shrinkResources false
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'retro-rental-r8.pro'
        }
    }
}
"""


def install(gradle):
    text = gradle.read_text(encoding="utf-8")
    if MARKER not in text:
        # The generated Godot template has exactly one android block.
        anchor = "android {\n"
        if text.count(anchor) != 1:
            raise ValueError("Unexpected Godot Gradle template: android block")
        # Configure release after the template has declared all build types.
        text = text.rstrip() + "\n\n" + CONFIG
        gradle.write_text(text, encoding="utf-8")
    elif CONFIG not in text:
        raise ValueError("Existing R8 configuration does not match")
    shutil.copyfile(Path(__file__).with_name("retro-rental-r8.pro"),
                    gradle.parent / "retro-rental-r8.pro")


def dex_classes(data):
    if not data.startswith(b"dex\n"):
        raise ValueError("Invalid DEX magic")
    _, strings, _, types, _, _, _, _, _, _, class_count, classes = struct.unpack_from("<12I", data, 56)
    def descriptor(type_idx):
        string_idx = struct.unpack_from("<I", data, types + 4 * type_idx)[0]
        pos = struct.unpack_from("<I", data, strings + 4 * string_idx)[0]
        # Skip variable-width UTF-16 length, then read the ASCII descriptor.
        while data[pos] & 0x80:
            pos += 1
        pos += 1
        return data[pos:data.index(b"\0", pos)]
    return {descriptor(struct.unpack_from("<I", data, classes + 32*i)[0])
            for i in range(class_count)}


def verify(package, mapping, report):
    mapping_text = mapping.read_text(encoding="utf-8")
    mappings = re.findall(r"(?m)^([^\s#:]+) -> ([^\s:]+):$", mapping_text)
    renamed = sum(original != new for original, new in mappings)
    if not mappings or not renamed:
        raise ValueError("R8 mapping contains no renamed classes")
    with zipfile.ZipFile(package) as z:
        prefix = "base/dex/" if package.suffix == ".aab" else ""
        dex_paths = [p for p in z.namelist()
                     if re.fullmatch(re.escape(prefix) + r"classes(?:\d+)?\.dex", p)]
        if not dex_paths:
            raise ValueError("No application dex files in package")
        classes = set()
        for dex_path in dex_paths:
            classes.update(dex_classes(z.read(dex_path)))
        for expected in (
            b"Lcom/svenblitz/retrorental/RetroRentalVault;",
            b"Lorg/godotengine/godot/Godot;",
        ):
            if expected not in classes:
                raise ValueError(f"JNI/plugin class missing from DEX: {expected!r}")
        if package.suffix == ".aab":
            embedded = "BUNDLE-METADATA/com.android.tools.build.obfuscation/proguard.map"
            if z.read(embedded) != mapping.read_bytes():
                raise ValueError("AAB embedded mapping differs from release mapping")
        dex_size = sum(z.getinfo(p).file_size for p in dex_paths)
    message = (
        f"RETRO_RENTAL_R8_VERIFIED: {package.name}\n"
        f"Class mappings: {len(mappings)}; renamed: {renamed}\n"
        f"DEX definitions: {len(classes)}; uncompressed DEX bytes: {dex_size}\n"
        "Mapping counts are diagnostic only, not Google Play's optimization coverage metric.\n"
    )
    report.write_text(message, encoding="utf-8")
    print(message, end="")


def main():
    parser = argparse.ArgumentParser()
    subs = parser.add_subparsers(dest="command", required=True)
    ins = subs.add_parser("install")
    ins.add_argument("gradle", type=Path)
    ver = subs.add_parser("verify")
    ver.add_argument("package", type=Path)
    ver.add_argument("mapping", type=Path)
    ver.add_argument("report", type=Path)
    args = parser.parse_args()
    if args.command == "install":
        install(args.gradle)
    else:
        verify(args.package, args.mapping, args.report)


if __name__ == "__main__":
    main()
