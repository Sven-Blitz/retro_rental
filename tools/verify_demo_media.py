"""Check all exact packaged film and caption bytes in APK/AAB (even with optimized resource names)."""
import hashlib, sys, zipfile
from pathlib import Path
root=Path("android/build/src/main/res/raw")
expected={hashlib.sha256(p.read_bytes()).hexdigest():p.name for p in root.glob("rr_*") if p.suffix in (".mp4",".srt")}
assert len(expected)==7, expected
sizes={p.stat().st_size for p in root.glob("rr_*") if p.suffix in (".mp4",".srt")}
with zipfile.ZipFile(sys.argv[1]) as package:
    for info in package.infolist():
        if info.file_size in sizes and (info.filename.startswith("res/") or info.filename.startswith("base/res/")):
            expected.pop(hashlib.sha256(package.read(info)).hexdigest(), None)
assert not expected, f"Missing packaged demo resources: {expected}"
print("Verified all seven demo media resources in",sys.argv[1])
