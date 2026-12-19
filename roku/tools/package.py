"""Validate the Roku source layout and create a developer sideload ZIP."""
import argparse
from pathlib import Path
import re
import xml.etree.ElementTree as ET
from zipfile import ZIP_DEFLATED, ZipFile

app = Path(__file__).resolve().parents[1] / "app"
allowed = {"manifest", "components", "source", "images"}


def check_asset(uri: str):
    if uri.startswith("pkg:/") and not (app / uri.removeprefix("pkg:/")).is_file():
        raise ValueError(f"Missing packaged asset: {uri}")


def package(output: Path):
    for path in ("manifest", "source/main.brs", "components/RentalStore.xml"):
        if not (app / path).is_file():
            raise ValueError(f"Missing app entry point: {path}")
    manifest = dict(line.split("=", 1) for line in (app / "manifest").read_text().splitlines() if "=" in line)
    for key in ("title", "major_version", "minor_version", "build_version", "ui_resolutions"):
        if not manifest.get(key):
            raise ValueError(f"Missing manifest field: {key}")
    for value in manifest.values():
        check_asset(value)
    for xml in (app / "components").glob("*.xml"):
        root = ET.parse(xml).getroot()
        script = root.find("script")
        if root.tag != "component" or script is None:
            raise ValueError(f"Invalid SceneGraph component: {xml}")
        for tag in root.iter():
            check_asset(tag.get("uri", ""))
        source = (app / script.attrib["uri"].removeprefix("pkg:/")).read_text()
        ids = {node.get("id") for node in root.iter() if node.get("id") is not None}
        missing_ids = set(re.findall(r'FindNode\("([^"]+)"\)', source)) - ids
        if missing_ids:
            raise ValueError(f"Missing SceneGraph node IDs: {missing_ids}")
    output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(output, "w", compression=ZIP_DEFLATED) as archive:
        for path in sorted(app.rglob("*")):
            rel = path.relative_to(app)
            if path.is_file() and not path.is_symlink() and rel.parts[0] in allowed and all(not p.startswith(".") for p in rel.parts):
                archive.write(path, rel.as_posix())
    with ZipFile(output) as archive:
        if archive.testzip() is not None:
            raise ValueError("ZIP verification failed")
        assert "manifest" in archive.namelist()
        assert not any(name.startswith("app/") for name in archive.namelist())
    print(f"Roku developer ZIP: {output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    package(parser.parse_args().output)
